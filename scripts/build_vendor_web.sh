#!/usr/bin/env bash
# Compile l'espace vendeur web pour le dossier public/vendor-web du backend.
#
#   scripts/build_vendor_web.sh [dossier de sortie]
#
# L'adresse visible reste /vendor : Laravel y sert index.html, dont les fichiers
# sont chargés depuis /vendor-web/.
set -euo pipefail

cd "$(dirname "$0")/.."
# Chemin absolu : avec un chemin relatif, Flutter ne dépose pas tous les fichiers.
OUTPUT="$(realpath -m "${1:-build/vendor-web}")"

# Le mode profile permet de tester localhost HTTP sans relacher la protection
# HTTPS du build release destine a la production.
BUILD_MODE="${VENDOR_WEB_BUILD_MODE:-release}"
case "$BUILD_MODE" in
  release|profile) ;;
  *) echo "VENDOR_WEB_BUILD_MODE doit etre release ou profile" >&2; exit 1 ;;
esac
BUILD_ARGS=()
if [[ -n "${API_BASE_URL:-}" ]]; then
  BUILD_ARGS+=("--dart-define=API_BASE_URL=$API_BASE_URL")
fi

flutter build web "--$BUILD_MODE" \
  --target lib/main_vendor_web.dart \
  --base-href /vendor-web/ \
  --dart-define=VENDOR_WEB=true \
  "${BUILD_ARGS[@]}" \
  --output "$OUTPUT"

echo "Espace vendeur web prêt dans : $OUTPUT"
echo "À copier sur le serveur dans : public/vendor-web/"
