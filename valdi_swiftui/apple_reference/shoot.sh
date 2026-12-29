#!/bin/bash
# Draws every specimen with Apple's SwiftUI in an iPhone simulator, light and dark, and packs the pictures and the places of the marks.
# Runs on a Mac with Xcode 26 or later. Compiles the sources directly: there is no project to open, and nothing is signed.
#
#   shoot.sh [id …]          only these specimens, else all
#   DEVICE="iPhone 17 Pro"   another simulator; its window should have 402 × 874 points
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=${WORK:-$here/build}
app=$work/Reference.app
shots=$work/shots
bundle=dev.neovaldi.reference

[ "$(uname)" = Darwin ] || { echo "This runs on a Mac."; exit 1; }
xcrun --sdk iphonesimulator --show-sdk-path > /dev/null || { echo "Xcode is missing, or not chosen: sudo xcode-select -s /Applications/Xcode.app"; exit 1; }
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
version=$(xcrun --sdk iphonesimulator --show-sdk-version)
echo "== Compiling for iOS $version"
rm -rf "${app:?}" "${shots:?}"
mkdir -p "$app" "$shots"
compile() {
  local flags=() files=() file area
  for file in "$here"/../Sources/Specimens/*.swift; do
    area=$(basename "$file" .swift)
    case " $left_out " in *" $area "*) flags+=(-D "WITHOUT_$(echo "$area" | tr '[:lower:]' '[:upper:]')") ;; *) files+=("$file") ;; esac
  done
  xcrun -sdk iphonesimulator swiftc -swift-version 5 -parse-as-library -Onone -module-name Reference -sdk "$sdk" \
    -target "$(uname -m)-apple-ios26.0-simulator" ${flags[@]+"${flags[@]}"} "$here/ReferenceApp.swift" "${files[@]}" -o "$app/Reference" > "$work/compile.txt" 2>&1
}
left_out=
: > "$work/compile.log"
until compile; do
  cat "$work/compile.txt" >> "$work/compile.log"
  grep -E 'error:' "$work/compile.txt" | sort -u | head -20 || true
  broken=$(grep -E 'error:' "$work/compile.txt" | sed -n 's#.*/Specimens/\([A-Za-z]*\)\.swift:.*#\1#p' | sort -u | grep -v '^Specimen$' || true)
  [ -n "$broken" ] || { echo "It did not compile. Please send $work/compile.log"; exit 1; }
  echo "== Without $(echo $broken): please send the archive all the same, its compile.log says why"
  left_out="$left_out $(echo $broken)"
done
cat > "$app/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$bundle</string>
<key>CFBundleExecutable</key><string>Reference</string>
<key>CFBundleName</key><string>Reference</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
<key>CFBundleLocalizations</key><array><string>zh-Hans</string><string>en</string></array>
<key>LSRequiresIPhoneOS</key><true/>
<key>MinimumOSVersion</key><string>26.0</string>
<key>UIDeviceFamily</key><array><integer>1</integer></array>
<key>UILaunchScreen</key><dict/>
<key>UISupportedInterfaceOrientations</key><array><string>UIInterfaceOrientationPortrait</string></array>
</dict></plist>
P

echo "== Finding a simulator"
device=$(xcrun simctl list devices available -j | DEVICE="${DEVICE:-}" python3 -c '
import json, os, sys
wanted = [os.environ["DEVICE"]] if os.environ["DEVICE"] else ["iPhone 17 Pro", "iPhone 17", "iPhone 16 Pro", "iPhone 18 Pro", "iPhone 18"]
found = []
for runtime, devices in json.load(sys.stdin)["devices"].items():
    if ".iOS-" not in runtime: continue
    release = [int(part) for part in runtime.split(".iOS-")[1].split("-")]
    if release[0] < 26: continue
    found += [(-wanted.index(d["name"]), release, d["udid"], d["name"]) for d in devices if d["name"] in wanted]
if found:
    best = max(found, key=lambda one: (one[1], one[0]))
    print(best[2], ".".join(map(str, best[1])), best[3])')
[ -n "$device" ] || { echo "No simulator of a fitting iPhone with iOS 26 or later. Xcode, Settings, Components has them."; exit 1; }
read -r udid release name <<< "$device"
echo "   $name, iOS $release"
xcrun simctl boot "$udid" 2> /dev/null || true
xcrun simctl bootstatus "$udid" > /dev/null
xcrun simctl status_bar "$udid" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
xcrun simctl uninstall "$udid" "$bundle" 2> /dev/null || true
xcrun simctl install "$udid" "$app"
data=$(xcrun simctl get_app_container "$udid" "$bundle" data)/Documents

launch() { xcrun simctl launch --terminate-running-process "$udid" "$bundle" --specimen "$1" -AppleLanguages "(zh-Hans)" -AppleLocale zh_CN > /dev/null; }
wait_for() { for _ in $(seq 100); do [ -s "$1" ] && return; sleep 0.1; done; return 1; }

launch list
wait_for "$data/list.txt" || { echo "The app did not start."; exit 1; }
cp "$data/fonts.json" "$shots/"
all=$(cat "$data/list.txt")
[ $# -eq 0 ] || all=$(printf '%s\n' "$@")
printf '{"device":"%s","ios":"%s","sdk":"%s","commit":"%s"}\n' "$name" "$release" "$version" "$(git -C "$here" rev-parse --short HEAD 2> /dev/null || echo unknown)" > "$shots/about.json"

count=$(($(echo "$all" | wc -l) * 2)) shown=0 missing=0
for scheme in light dark; do
  xcrun simctl ui "$udid" appearance "$scheme"
  sleep 1
  mkdir -p "$shots/$scheme"
  while read -r id; do
    shown=$((shown + 1))
    printf '\r== %d of %d  %-40s' "$shown" "$count" "$id"
    rm -f "$data/places.json"
    launch "$id" < /dev/null
    if wait_for "$data/places.json"; then cp "$data/places.json" "$shots/$scheme/$id.json"; else missing=$((missing + 1)); echo "$scheme $id" >> "$shots/missing.txt"; fi
    # Until two pictures in a row are the same.
    before=
    for _ in 1 2 3 4 5 6; do
      xcrun simctl io "$udid" screenshot --type=png "$shots/$scheme/$id.png" > /dev/null 2>&1 < /dev/null || true
      now=$(md5 -q "$shots/$scheme/$id.png" 2> /dev/null || echo none)
      [ "$now" != "$before" ] || break
      before=$now
      sleep 0.2
    done
  done <<< "$all"
done
echo
xcrun simctl ui "$udid" appearance light
xcrun simctl terminate "$udid" "$bundle" 2> /dev/null || true
# In parts that a chat takes.
rm -f "$work"/apple_reference_*.zip
WORK=$work python3 - <<'P'
import os, zipfile
work, limit = os.environ["WORK"], 24 << 20
files = [os.path.join(folder, name) for folder, _, names in sorted(os.walk(os.path.join(work, "shots"))) for name in sorted(names)] + [os.path.join(work, "compile.log")]
part, size, archive = 0, limit, None
for file in files:
    if size + os.path.getsize(file) > limit:
        if archive: archive.close()
        part, size = part + 1, 0
        archive = zipfile.ZipFile(os.path.join(work, f"apple_reference_{part}.zip"), "w", zipfile.ZIP_DEFLATED)
    archive.write(file, os.path.relpath(file, work))
    size += os.path.getsize(file)
archive.close()
print(f"{part} archive{'s' if part > 1 else ''}")
P
[ "$missing" = 0 ] || echo "$missing pages did not open; they are listed in shots/missing.txt."
echo "Done: $work/apple_reference_*.zip"
open "$work" 2> /dev/null || true
