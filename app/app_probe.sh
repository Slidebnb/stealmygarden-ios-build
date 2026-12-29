#!/usr/bin/env bash
# Baut auf einem Mac von GitHub eine unsignierte Probe-App: Engine + leeres Projekt, ohne Spielinhalt.
# Am eigenen PC wird danach nur die Datei StealMyGarden.pck gegen die echte getauscht (tools/ios/ipa_fuellen.py).
set -euo pipefail
GODOT_TAG="4.7.2-stable"
NAME="StealMyGarden"
ARBEIT="$RUNNER_TEMP/app"
mkdir -p "$ARBEIT"
cd "$ARBEIT"
xcodebuild -version

curl -fsSL -o godot.zip "https://github.com/godotengine/godot/releases/download/$GODOT_TAG/Godot_v${GODOT_TAG}_macos.universal.zip"
unzip -q -o godot.zip
GODOT="$ARBEIT/Godot.app/Contents/MacOS/Godot"

# Die eigene Engine mit Voxel-Baustein, sobald sie gebaut ist. Vorher zum Üben die normale von Godot (damit läuft das Spiel NICHT).
ART="voxel"
if ! gh release download engine --repo "$GITHUB_REPOSITORY" --pattern godot_ios_voxel.zip --dir . 2>/dev/null; then
	ART="OHNE-VOXEL-nur-zum-Ueben"
	curl -fsSL -o vorlagen.tpz "https://github.com/godotengine/godot/releases/download/$GODOT_TAG/Godot_v${GODOT_TAG}_export_templates.tpz"
	unzip -q -o -j vorlagen.tpz templates/ios.zip -d .
	mv ios.zip godot_ios_voxel.zip
fi
echo "Engine: $ART"

rm -rf projekt aus
cp -R "$GITHUB_WORKSPACE/app/projekt" projekt
python3 "$GITHUB_WORKSPACE/app/symbol.py" projekt/symbol.png
sed -i '' "s|VORLAGE_PFAD|$ARBEIT/godot_ios_voxel.zip|g" projekt/export_presets.cfg
mkdir -p aus
"$GODOT" --headless --path projekt --import || true
"$GODOT" --headless --path projekt --export-release "iOS" "$ARBEIT/aus/$NAME.xcodeproj"
ls -la aus
[ -d "aus/$NAME.xcodeproj" ] || { echo "STOPP: kein Xcode-Projekt"; exit 1; }

xcodebuild -list -project "aus/$NAME.xcodeproj"
xcodebuild -project "aus/$NAME.xcodeproj" -scheme "$NAME" -configuration Release -sdk iphoneos \
	-destination "generic/platform=iOS" -derivedDataPath "$ARBEIT/dd" \
	CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" DEVELOPMENT_TEAM="" build | tail -n 120

APP="$(find "$ARBEIT/dd/Build/Products" -maxdepth 2 -name "*.app" | head -1)"
[ -n "$APP" ] || { echo "STOPP: keine App gebaut"; exit 1; }
rm -rf Payload
mkdir Payload
cp -R "$APP" Payload/
{ echo "Engine: $ART"; xcodebuild -version; find Payload -maxdepth 2 | sort; ls -la Payload/*.app; /usr/libexec/PlistBuddy -c Print "Payload/$(basename "$APP")/Info.plist"; } > inhalt.txt
zip -qry "$NAME-probe-$ART.ipa" Payload
ls -la ./*.ipa
echo "FERTIG"
