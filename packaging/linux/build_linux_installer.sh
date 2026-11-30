#!/usr/bin/env bash
# Assemble l'installateur Linux autonome 1-fichier dist/OLBI-v<APP_VERSION>-Linux-Installer.sh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
APP_VERSION="${APP_VERSION:-1.1}"
APP_VERSION="${APP_VERSION#v}"
BIN_PATH="$ROOT_DIR/build/linux/OLBI.x86_64"
ICON_256="$ROOT_DIR/assets/icons/olbi_256.png"
ICON_512="$ROOT_DIR/assets/icons/olbi_512.png"
TEMPLATE="$ROOT_DIR/packaging/linux/installer_template.sh"
OUT_FILE="$ROOT_DIR/dist/OLBI-v${APP_VERSION}-Linux-Installer.sh"

for f in "$BIN_PATH" "$ICON_256" "$ICON_512" "$TEMPLATE"; do
	if [[ ! -f "$f" ]]; then
		echo "[ERREUR] Fichier requis introuvable : $f" >&2
		exit 1
	fi
done

mkdir -p "$ROOT_DIR/dist"
STAGE_DIR="$(mktemp -d)"
trap 'rm -rf "$STAGE_DIR"' EXIT

cp "$BIN_PATH" "$STAGE_DIR/OLBI.x86_64"
chmod 755 "$STAGE_DIR/OLBI.x86_64"
cp "$ICON_256" "$STAGE_DIR/olbi_256.png"
cp "$ICON_512" "$STAGE_DIR/olbi_512.png"

PAYLOAD_TGZ="$STAGE_DIR/payload.tar.gz"
tar -czf "$PAYLOAD_TGZ" -C "$STAGE_DIR" OLBI.x86_64 olbi_256.png olbi_512.png

RENDERED_TEMPLATE="$STAGE_DIR/installer_rendered.sh"
sed "s/__APP_VERSION__/${APP_VERSION}/g" "$TEMPLATE" > "$RENDERED_TEMPLATE"

cat "$RENDERED_TEMPLATE" "$PAYLOAD_TGZ" > "$OUT_FILE"
chmod 755 "$OUT_FILE"

echo "[linux-installer] Généré : $OUT_FILE ($(du -h "$OUT_FILE" | cut -f1))"
