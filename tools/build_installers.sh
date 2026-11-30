#!/usr/bin/env bash
# =============================================================================
# Script unifié de construction des installateurs OLBI (Linux & Windows)
# Usage :
#   ./tools/build_installers.sh --linux [--version 1.1]
#   ./tools/build_installers.sh --windows [--version 1.1]
#   ./tools/build_installers.sh --all [--version 1.1]
#   ./tools/build_installers.sh          (menu interactif)
# =============================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-godot}"
APP_VERSION="${APP_VERSION:-1.1}"

log() {
	printf "\n==> %s\n" "$1"
}

check_templates() {
	local ver_raw ver_dir tpl_path
	ver_raw="$("$GODOT_BIN" --version | tr -d '\r')"
	ver_dir="$(printf "%s" "$ver_raw" | awk -F'.' '{print $1"."$2"."$3"."$4}')"
	tpl_path="$HOME/.local/share/godot/export_templates/$ver_dir"
	if [[ ! -d "$tpl_path" ]]; then
		echo "[ERREUR] Export Templates Godot introuvables dans : $tpl_path" >&2
		echo "Installez les templates correspondant à Godot $ver_raw puis relancez." >&2
		exit 1
	fi
	echo "Godot : $ver_raw  |  Templates : $tpl_path"
}

prepare_assets_and_import() {
	log "Préparation des icônes (assets/icons/)"
	python3 "$ROOT_DIR/tools/prepare_icons.py"

	log "Réindexation headless du projet Godot"
	"$GODOT_BIN" --headless --import --quit --path "$ROOT_DIR"
}

build_linux() {
	log "Export Godot 4 Release -> build/linux/OLBI.x86_64"
	mkdir -p "$ROOT_DIR/build/linux" "$ROOT_DIR/dist"
	"$GODOT_BIN" --headless --path "$ROOT_DIR" --export-release "Linux" "$ROOT_DIR/build/linux/OLBI.x86_64"
	chmod 755 "$ROOT_DIR/build/linux/OLBI.x86_64"

	log "Construction de l'installateur Linux autonome (v${APP_VERSION})"
	APP_VERSION="$APP_VERSION" bash "$ROOT_DIR/packaging/linux/build_linux_installer.sh"
}

build_windows() {
	if ! command -v makensis >/dev/null 2>&1; then
		echo "[ERREUR] makensis (NSIS) est requis pour compiler l'installateur Windows." >&2
		exit 1
	fi

	log "Export Godot 4 Release -> build/windows/OLBI.exe"
	mkdir -p "$ROOT_DIR/build/windows" "$ROOT_DIR/dist"
	"$GODOT_BIN" --headless --path "$ROOT_DIR" --export-release "Windows Desktop" "$ROOT_DIR/build/windows/OLBI.exe"

	local nsis_ver_full="${APP_VERSION}"
	if [[ "$nsis_ver_full" != *.*.* ]]; then
		nsis_ver_full="${nsis_ver_full}.0"
	fi

	log "Compilation de l'installateur Windows NSIS (makensis 64-bit, v${APP_VERSION})"
	if [[ -f "/usr/share/nsis/Stubs/zlib-x86-unicode" ]]; then
		(cd "$ROOT_DIR/packaging/windows" && makensis -V2 "-DAPP_VERSION_SHORT=${APP_VERSION}" "-DAPP_VERSION=${nsis_ver_full}" olbi.nsi)
	elif [[ -f "/usr/share/nsis/Stubs/zlib-amd64-unicode" ]]; then
		# Sur Fedora (mingw64-nsis sans mingw32-nsis), makensis vérifie zlib-x86-unicode à l'init
		# avant de basculer sur `Target amd64-unicode` dans olbi.nsi.
		local tmp_nsis
		tmp_nsis="$(mktemp -d)"
		for sub in Bin Contrib Include Plugins; do
			ln -s "/usr/share/nsis/$sub" "$tmp_nsis/$sub"
		done
		mkdir -p "$tmp_nsis/Stubs"
		for stub in /usr/share/nsis/Stubs/*; do
			ln -s "$stub" "$tmp_nsis/Stubs/$(basename "$stub")"
		done
		ln -s "/usr/share/nsis/Stubs/zlib-amd64-unicode" "$tmp_nsis/Stubs/zlib-x86-unicode"
		local rc=0
		(cd "$ROOT_DIR/packaging/windows" && NSISDIR="$tmp_nsis" makensis -V2 "-DAPP_VERSION_SHORT=${APP_VERSION}" "-DAPP_VERSION=${nsis_ver_full}" olbi.nsi) || rc=$?
		rm -rf "$tmp_nsis"
		if [[ "$rc" -ne 0 ]]; then
			exit "$rc"
		fi
	else
		echo "[ERREUR] Stubs NSIS introuvables dans /usr/share/nsis/Stubs/." >&2
		exit 1
	fi
}

print_summary() {
	log "Résumé des installateurs générés dans dist/ (v${APP_VERSION})"
	for f in "$ROOT_DIR/dist/OLBI-v${APP_VERSION}-Linux-Installer.sh" "$ROOT_DIR/dist/OLBI-v${APP_VERSION}-Windows-Setup.exe"; do
		if [[ -f "$f" ]]; then
			ls -lh "$f"
			sha256sum "$f"
		fi
	done
}

usage() {
	cat <<EOF
Usage : $0 [--linux | --windows | --all] [--version <ver>]
  --linux           Exporte Linux x86_64 et génère dist/OLBI-v<ver>-Linux-Installer.sh
  --windows         Exporte Windows x86_64 et génère dist/OLBI-v<ver>-Windows-Setup.exe
  --all             Génère les deux installateurs (Linux + Windows)
  --version <ver>   Numéro de version (défaut : ${APP_VERSION}, ex. 1.1)
EOF
}

main() {
	local mode=""
	while [[ $# -gt 0 ]]; do
		case "$1" in
			--linux|--windows|--all)
				mode="$1"
				shift
				;;
			--version)
				if [[ $# -lt 2 ]]; then
					echo "[ERREUR] --version attend un argument (ex. --version 1.1)" >&2
					exit 1
				fi
				APP_VERSION="${2#v}"
				shift 2
				;;
			--version=*)
				APP_VERSION="${1#--version=}"
				APP_VERSION="${APP_VERSION#v}"
				shift
				;;
			-h|--help)
				usage
				exit 0
				;;
			*)
				usage >&2
				exit 1
				;;
		esac
	done

	if [[ -z "$mode" ]]; then
		echo "=== OLBI v${APP_VERSION} — Construction des installateurs ==="
		echo "  1) Linux uniquement (.sh)"
		echo "  2) Windows uniquement (.exe)"
		echo "  3) Tous (Linux + Windows)"
		echo "  4) Quitter"
		local choice=""
		read -r -p "Votre choix [1-4] : " choice
		case "$choice" in
			1) mode="--linux" ;;
			2) mode="--windows" ;;
			3) mode="--all" ;;
			*) exit 0 ;;
		esac
	fi

	check_templates
	prepare_assets_and_import

	case "$mode" in
		--linux)
			build_linux
			;;
		--windows)
			build_windows
			;;
		--all)
			build_linux
			build_windows
			;;
	esac

	print_summary
}

main "$@"
