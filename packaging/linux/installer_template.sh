#!/usr/bin/env bash
# =============================================================================
# OLBI — La Nuit de 23h42 (v__APP_VERSION__) — Installateur Linux autonome (sans sudo)
# Interface : KDE Plasma (kdialog) -> GNOME/GTK (zenity) -> Terminal interactif
# =============================================================================
set -euo pipefail

APP_NAME="OLBI"
APP_TITLE="OLBI — La Nuit de 23h42 (v__APP_VERSION__)"
DEFAULT_DIR="$HOME/.local/share/olbi"
DESKTOP_ENTRY="$HOME/.local/share/applications/olbi.desktop"
ICON_256_DIR="$HOME/.local/share/icons/hicolor/256x256/apps"
ICON_512_DIR="$HOME/.local/share/icons/hicolor/512x512/apps"

# Détection de l'interface graphique disponible
UI_MODE="cli"
if [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]]; then
	if command -v kdialog >/dev/null 2>&1; then
		UI_MODE="kdialog"
	elif command -v zenity >/dev/null 2>&1; then
		UI_MODE="zenity"
	fi
fi

# Support optionnel --cli pour forcer le mode terminal
for arg in "$@"; do
	if [[ "$arg" == "--cli" ]]; then
		UI_MODE="cli"
	fi
done

ui_info() {
	local msg="$1"
	case "$UI_MODE" in
		kdialog) kdialog --title "$APP_TITLE" --msgbox "$msg" ;;
		zenity)  zenity --info --title="$APP_TITLE" --text="$msg" --width=420 ;;
		*)       printf "\n[OLBI] %s\n" "$msg" ;;
	esac
}

ui_error() {
	local msg="$1"
	case "$UI_MODE" in
		kdialog) kdialog --title "$APP_TITLE" --error "$msg" ;;
		zenity)  zenity --error --title="$APP_TITLE" --text="$msg" --width=420 ;;
		*)       printf "\n[ERREUR] %s\n" "$msg" >&2 ;;
	esac
}

ui_yesno() {
	local question="$1"
	case "$UI_MODE" in
		kdialog) kdialog --title "$APP_TITLE" --yesno "$question" ;;
		zenity)  zenity --question --title="$APP_TITLE" --text="$question" --width=420 ;;
		*)
			local ans=""
			read -r -p "$question [o/N] : " ans
			[[ "$ans" =~ ^[oOyY]$ ]]
			;;
	esac
}

ui_choose_action() {
	local has_existing="$1"
	case "$UI_MODE" in
		kdialog)
			if [[ "$has_existing" == "1" ]]; then
				kdialog --title "$APP_TITLE" --menu "Une installation d'OLBI a été détectée.\nChoisissez une action :" \
					"install" "Mettre à jour / Réinstaller OLBI" \
					"uninstall" "Désinstaller OLBI" \
					"cancel" "Annuler" 2>/dev/null || echo "cancel"
			else
				kdialog --title "$APP_TITLE" --menu "Bienvenue dans l'installateur d'OLBI (sans droits administrateur).\nChoisissez une action :" \
					"install" "Installer OLBI" \
					"uninstall" "Désinstaller une installation existante" \
					"cancel" "Annuler" 2>/dev/null || echo "cancel"
			fi
			;;
		zenity)
			zenity --list --radiolist --title="$APP_TITLE" \
				--text="Choisissez une action :" \
				--column="" --column="Action" --column="Description" \
				TRUE "install" "Installer ou mettre à jour OLBI" \
				FALSE "uninstall" "Désinstaller OLBI" \
				FALSE "cancel" "Annuler" \
				--hide-column=2 --width=460 --height=240 2>/dev/null || echo "cancel"
			;;
		*)
			printf "\n=== %s ===\n" "$APP_TITLE" >&2
			printf "  1) Installer / Mettre à jour OLBI\n" >&2
			printf "  2) Désinstaller OLBI\n" >&2
			printf "  3) Annuler\n" >&2
			local pick=""
			read -r -p "Votre choix [1-3] : " pick
			case "$pick" in
				1) echo "install" ;;
				2) echo "uninstall" ;;
				*) echo "cancel" ;;
			esac
			;;
	esac
}

ui_pick_dir() {
	local current_dir="$1"
	case "$UI_MODE" in
		kdialog)
			kdialog --title "$APP_TITLE" --inputbox "Dossier d'installation (sans sudo) :" "$current_dir" 2>/dev/null || echo ""
			;;
		zenity)
			zenity --entry --title="$APP_TITLE" --text="Dossier d'installation (sans sudo) :" --entry-text="$current_dir" --width=460 2>/dev/null || echo ""
			;;
		*)
			local input_dir=""
			read -r -p "Dossier d'installation [$current_dir] : " input_dir
			echo "${input_dir:-$current_dir}"
			;;
	esac
}

get_desktop_dir() {
	if command -v xdg-user-dir >/dev/null 2>&1; then
		local d
		d="$(xdg-user-dir DESKTOP 2>/dev/null || true)"
		if [[ -n "$d" && -d "$d" ]]; then
			echo "$d"
			return
		fi
	fi
	if [[ -d "$HOME/Bureau" ]]; then
		echo "$HOME/Bureau"
	elif [[ -d "$HOME/Desktop" ]]; then
		echo "$HOME/Desktop"
	else
		echo ""
	fi
}

refresh_desktop_env() {
	if command -v update-desktop-database >/dev/null 2>&1; then
		update-desktop-database "$HOME/.local/share/applications" >/dev/null 2>&1 || true
	fi
	if command -v gtk-update-icon-cache >/dev/null 2>&1; then
		gtk-update-icon-cache -f -t "$HOME/.local/share/icons/hicolor" >/dev/null 2>&1 || true
	fi
	if command -v kbuildsycoca6 >/dev/null 2>&1; then
		kbuildsycoca6 --noincremental >/dev/null 2>&1 || true
	elif command -v kbuildsycoca5 >/dev/null 2>&1; then
		kbuildsycoca5 --noincremental >/dev/null 2>&1 || true
	fi
}

do_uninstall() {
	local target_dir="$1"
	local desk_dir
	desk_dir="$(get_desktop_dir)"

	if ! ui_yesno "Supprimer OLBI depuis :\n$target_dir\n\n(Vos sauvegardes dans ~/.local/share/godot/app_userdata/OLBI sont conservées.)"; then
		exit 0
	fi

	rm -rf "$target_dir"
	rm -f "$DESKTOP_ENTRY"
	rm -f "$ICON_256_DIR/olbi.png" "$ICON_512_DIR/olbi.png"
	if [[ -n "$desk_dir" ]]; then
		rm -f "$desk_dir/olbi.desktop"
	fi
	refresh_desktop_env
	ui_info "OLBI a été désinstallé proprement."
}

do_install() {
	local target_dir="$1"
	local create_desktop_shortcut="0"
	local desk_dir
	desk_dir="$(get_desktop_dir)"

	if [[ -n "$desk_dir" ]]; then
		if ui_yesno "Créer également un raccourci OLBI sur le Bureau ($desk_dir) ?"; then
			create_desktop_shortcut="1"
		fi
	fi

	mkdir -p "$target_dir" "$HOME/.local/share/applications" "$ICON_256_DIR" "$ICON_512_DIR"

	local marker_line
	marker_line="$(awk '/^__ARCHIVE_BELOW__$/ { print NR + 1; exit 0; }' "$0")"
	if [[ -z "$marker_line" ]]; then
		ui_error "Archive interne introuvable dans l'installateur."
		exit 1
	fi

	local tmp_dir
	tmp_dir="$(mktemp -d)"
	trap 'rm -rf "${tmp_dir:-}"' EXIT

	tail -n +"$marker_line" "$0" | tar -xz -C "$tmp_dir"

	install -m 755 "$tmp_dir/OLBI.x86_64" "$target_dir/OLBI.x86_64"
	install -m 644 "$tmp_dir/olbi_256.png" "$ICON_256_DIR/olbi.png"
	install -m 644 "$tmp_dir/olbi_512.png" "$ICON_512_DIR/olbi.png"
	install -m 644 "$tmp_dir/olbi_256.png" "$target_dir/olbi.png"

	# Génération du script de désinstallation autonome
	cat > "$target_dir/uninstall.sh" <<EOF_UNINST
#!/usr/bin/env bash
set -euo pipefail
rm -rf "$target_dir"
rm -f "$DESKTOP_ENTRY"
rm -f "$ICON_256_DIR/olbi.png" "$ICON_512_DIR/olbi.png"
if [[ -n "$desk_dir" ]]; then
	rm -f "$desk_dir/olbi.desktop"
fi
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$HOME/.local/share/applications" >/dev/null 2>&1 || true
command -v kbuildsycoca6 >/dev/null 2>&1 && kbuildsycoca6 --noincremental >/dev/null 2>&1 || true
echo "OLBI a été désinstallé."
EOF_UNINST
	chmod 755 "$target_dir/uninstall.sh"

	# Entrée menu d'applications Freedesktop / KDE Plasma
	cat > "$DESKTOP_ENTRY" <<EOF_DESK
[Desktop Entry]
Version=1.0
Type=Application
Name=OLBI
GenericName=Jeu d'exploration Pure-ASCII
Comment=La Nuit de 23h42 — Exploration contemplative et énigmes Pure-ASCII
Exec="$target_dir/OLBI.x86_64"
Path=$target_dir
Icon=olbi
Terminal=false
Categories=Game;AdventureGame;
StartupWMClass=OLBI
EOF_DESK
	chmod 644 "$DESKTOP_ENTRY"

	if [[ "$create_desktop_shortcut" == "1" && -n "$desk_dir" ]]; then
		cp "$DESKTOP_ENTRY" "$desk_dir/olbi.desktop"
		chmod 755 "$desk_dir/olbi.desktop"
	fi

	refresh_desktop_env

	if ui_yesno "Installation terminée dans :\n$target_dir\n\nDésinstalleur créé : $target_dir/uninstall.sh\n\nVoulez-vous lancer OLBI maintenant ?"; then
		nohup "$target_dir/OLBI.x86_64" >/dev/null 2>&1 &
	fi
}

main() {
	local has_existing="0"
	if [[ -x "$DEFAULT_DIR/OLBI.x86_64" || -f "$DESKTOP_ENTRY" ]]; then
		has_existing="1"
	fi

	local action
	action="$(ui_choose_action "$has_existing")"
	case "$action" in
		install)
			local chosen_dir
			chosen_dir="$(ui_pick_dir "$DEFAULT_DIR")"
			if [[ -z "$chosen_dir" ]]; then
				exit 0
			fi
			do_install "$chosen_dir"
			;;
		uninstall)
			local chosen_dir
			chosen_dir="$(ui_pick_dir "$DEFAULT_DIR")"
			if [[ -z "$chosen_dir" ]]; then
				exit 0
			fi
			do_uninstall "$chosen_dir"
			;;
		*)
			exit 0
			;;
	esac
}

main "$@"
exit 0
__ARCHIVE_BELOW__
