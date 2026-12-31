#!/bin/zsh
# Pictures of Edwell for the site and the App Store: builds a scratch copy of the app with CaptureHook.swift in it,
# makes the synthetic media, and shoots a loop and stills of the real window. See docs/screenshots.md.
#   scripts/capture/capture.sh [out dir]      (default build/capture)
# Passed on to the hook when set: EDDIE_W, EDDIE_H, EDDIE_APPEARANCE=light, EDDIE_SKIP_HERO=1.
# CAPTURE_LANGUAGE=da shoots in Danish.
# The scratch app isn't sandboxed and has its own bundle id, so it can read the media and never touches the
# settings of the Edwell you use. The sources in this checkout aren't changed.
set -euo pipefail
HERE=${0:A:h}
ROOT=${HERE:h:h}
# Not in the checkout: if that is in Downloads, Documents or on the Desktop, macOS asks whether the scratch app
# may read there, for every new build, and the app waits until somebody answers.
WORK=$HOME/Library/Caches/edwell-capture
OUT=${1:-$ROOT/build/capture}
rm -rf $WORK/out
mkdir -p $WORK/out $OUT
OUT=${OUT:A}

echo "Copying the sources"
rsync -a --delete --exclude .git --exclude .build --exclude build --exclude website --exclude review --exclude .claude $ROOT/ $WORK/src/
cp $HERE/CaptureHook.swift $WORK/src/Sources/EddieKit/
python3 -I - $WORK/src/Sources/EddieKit/EddieApp.swift <<'PY'
import sys
path = sys.argv[1]
source = open(path).read()
def patch(old, new):
    global source
    if source.count(old) != 1:
        sys.exit(f"EddieApp.swift has changed: capture.sh can't place its hook at {old.strip()!r}")
    source = source.replace(old, new)
env = 'ProcessInfo.processInfo.environment["EDDIE_CAPTURE"]'
patch('        BundledFonts.register()\n', f'''        BundledFonts.register()
        if #available(macOS 15, *), {env} != nil {{ CaptureHook.installActive() }}
''')
patch('Editor(persist: ProcessInfo.processInfo.environment["EDDIE_SNAPSHOT"] == nil)', 'Editor(persist: false)')
patch('    func applicationDidFinishLaunching(_ notification: Notification) {\n', f'''    func applicationDidFinishLaunching(_ notification: Notification) {{
        if #available(macOS 15, *), let dir = {env} {{
            let capture = CaptureHook(dir: dir, delegate: self)
            CaptureHook.shared = capture
            Task {{ @MainActor in await capture.run() }}
            return
        }}
''')
open(path, 'w').write(source)
PY

echo "Building the scratch app"
cd $WORK/src
xcodebuild -project App/Edwell.xcodeproj -scheme Edwell -configuration Release -destination 'generic/platform=macOS' \
    -derivedDataPath $WORK/DerivedData -quiet CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= \
    PRODUCT_BUNDLE_IDENTIFIER=com.iamjarl.edwell.capture build
rm -rf $WORK/Capture.app
ditto $WORK/DerivedData/Build/Products/Release/Edwell.app $WORK/Capture.app
# Signed again without the sandbox. PlistBuddy, not plutil: plutil reads the dots in the key as a path.
cp App/Edwell/Edwell.entitlements $WORK/capture.entitlements
/usr/libexec/PlistBuddy -c "Set :com.apple.security.app-sandbox false" $WORK/capture.entitlements
codesign -f -s - --entitlements $WORK/capture.entitlements $WORK/Capture.app

if [[ ! -f "$WORK/media/Slow Pad.m4a" ]]; then
    echo "Making the media"
    swiftc -O $HERE/media.swift -o $WORK/media-tool
    $WORK/media-tool $WORK/media
fi

echo "Shooting"
extra=()
for name in EDDIE_W EDDIE_H EDDIE_APPEARANCE EDDIE_SKIP_HERO; do
    [[ -n "${(P)name:-}" ]] && extra+=(--env "$name=${(P)name}")
done
language="-AppleLanguages (en) -AppleLocale en_US"
[[ ${CAPTURE_LANGUAGE:-en} == da ]] && language="-AppleLanguages (da) -AppleLocale da_DK"
# -g keeps the focus where it is, -n starts a copy of its own, -W waits until it's done.
# Both language and locale: with a Danish region the UI would show 1,9 sec in an English window.
open -g -n -W --env EDDIE_CAPTURE=$WORK/out --env EDDIE_MEDIA=$WORK/media $extra $WORK/Capture.app \
    --args -firstRunHintDismissed YES $=language
cp -R $WORK/out/ $OUT/
cat $OUT/log.txt
echo "Pictures in $OUT"
