#!/usr/bin/env bash
# Baut die iPhone-Fassung der Spiel-Engine (Godot + Voxel-Baustein) als Export-Vorlage.
# Läuft NUR auf einem Mac (Apple-Chip). Einmal bauen reicht, bis sich die Engine ändert.
#
#   ./engine_bauen.sh [Arbeitsordner]
#   NUR_PRUEFEN=1 ./engine_bauen.sh    -> prüft nur die Werkzeuge, baut nichts
#
# Ergebnis: <Arbeitsordner>/godot_ios_voxel.zip
# Genau diese Datei kommt im Export unter "Custom Template" hinein (Debug und Release).
set -euo pipefail

# Muss zur Engine passen, mit der Wladi spielt. ios_build_plan_test.gd passt darauf auf.
GODOT_TAG="4.7.2-stable"
GODOT_COMMIT="ed1daf0bf001b61586d9930840f2f1394092c079"
VOXEL_TAG="v1.7"
# Swift 6.4 (Xcode 27) baut die Startdatei der Engine so, dass die App im Simulator abstürzt
# (godotengine/godot#124919). Darum die ENGINE mit Xcode 26 bauen, die APP danach mit Xcode 27.
XCODE_HOECHSTENS=26

HIER="$(cd "$(dirname "$0")" && pwd)"
ARBEIT="${1:-$HOME/stealmygarden_engine}"

fehler() { echo "STOPP: $*" >&2; exit 1; }

[ "$(uname -s)" = "Darwin" ] || fehler "Das geht nur auf einem Mac."
[ "$(uname -m)" = "arm64" ] || fehler "Bitte einen Mac mit Apple-Chip (M1 oder neuer) nehmen."
for werkzeug in git python3 scons xcodebuild curl unzip; do
	command -v "$werkzeug" >/dev/null || fehler "'$werkzeug' fehlt (scons: brew install scons)."
done
XCODE_NR="$(xcodebuild -version | awk 'NR==1 {print $2}')"
echo "Xcode $XCODE_NR"
if [ "${XCODE_NR%%.*}" -gt "$XCODE_HOECHSTENS" ] && [ "${XCODE_EGAL:-0}" != "1" ]; then
	fehler "Engine bitte mit Xcode $XCODE_HOECHSTENS bauen: sudo xcode-select -s /Applications/Xcode_26.6.app (trotzdem: XCODE_EGAL=1)"
fi
xcrun --sdk iphoneos --show-sdk-version >/dev/null || fehler "iOS-Baustein in Xcode fehlt (Settings > Components > iOS)."
[ "${NUR_PRUEFEN:-0}" = "1" ] && { echo "Alles da."; exit 0; }

mkdir -p "$ARBEIT"
cd "$ARBEIT"

if [ ! -d godot ]; then
	git clone --depth 1 --branch "$GODOT_TAG" https://github.com/godotengine/godot.git
fi
[ "$(git -C godot rev-parse HEAD)" = "$GODOT_COMMIT" ] || fehler "Das ist nicht der erwartete Godot-Stand $GODOT_COMMIT."
if [ ! -d godot/modules/voxel ]; then
	git clone --depth 1 --branch "$VOXEL_TAG" https://github.com/Zylann/godot_voxel.git godot/modules/voxel
fi
if git -C godot apply --ignore-whitespace --check "$HIER/bewegung_reduzieren.patch" 2>/dev/null; then
	git -C godot apply --ignore-whitespace "$HIER/bewegung_reduzieren.patch"
fi
grep -q "UIAccessibilityIsReduceMotionEnabled" godot/drivers/apple_embedded/display_server_apple_embedded.mm \
	|| fehler "Die kleine Ergänzung für Bewegung-reduzieren ist nicht drin."

# MoltenVK gehört zum Xcode-Projekt dazu. Am einfachsten aus der offiziellen Godot-Vorlage nehmen.
if [ ! -f MoltenVK.xcframework/ios-arm64/libMoltenVK.a ]; then
	curl -fL -o vorlagen.tpz "https://github.com/godotengine/godot/releases/download/$GODOT_TAG/Godot_v${GODOT_TAG}_export_templates.tpz"
	unzip -o -j vorlagen.tpz templates/ios.zip -d .
	unzip -o -q ios.zip 'MoltenVK.xcframework/*'
fi

cd godot
KERNE="$(sysctl -n hw.ncpu)"
scons platform=ios target=template_debug arch=arm64 production=yes -j"$KERNE"
scons platform=ios target=template_release arch=arm64 production=yes -j"$KERNE" \
	generate_bundle=yes vulkan_sdk_path="$ARBEIT/MoltenVK.xcframework"
cp bin/godot_ios.zip "$ARBEIT/godot_ios_voxel.zip"

# Kontrolle: beide Fassungen drin, Voxel wirklich eingebaut
INHALT="$(unzip -l "$ARBEIT/godot_ios_voxel.zip")"
for teil in libgodot.ios.debug.xcframework/ios-arm64/libgodot.a libgodot.ios.release.xcframework/ios-arm64/libgodot.a \
	MoltenVK.xcframework/ios-arm64/libMoltenVK.a; do
	case "$INHALT" in *"$teil"*) ;; *) fehler "In der Vorlage fehlt $teil." ;; esac
done
VOXEL="$(nm bin/libgodot.ios.template_release.arm64.a 2>/dev/null | grep -c "VoxelTerrain" || true)"
[ "$VOXEL" -gt 0 ] || fehler "Der Voxel-Baustein ist nicht eingebaut."
echo "FERTIG: $ARBEIT/godot_ios_voxel.zip"
