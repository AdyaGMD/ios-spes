#!/bin/bash
# Builds SpesVideo.app into OUT with a clip made here (ffmpeg's test picture and a quiet tone, nobody's material).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=$1; a=$out/SpesVideo.app; rm -rf "$a"; mkdir -p "$a"
ffmpeg -loglevel error -y -f lavfi -i testsrc2=size=1280x720:rate=30:duration=12 -f lavfi -i "sine=frequency=330:duration=12,volume=0.15" \
  -c:v libx264 -profile:v high -level 3.1 -pix_fmt yuv420p -b:v 3M -g 30 -c:a aac -b:a 96k -movflags +faststart "$a/clip.mp4"
# a fragmented copy for Media Source Extensions, and the page
ffmpeg -loglevel error -y -i "$a/clip.mp4" -t 8 -vf scale=640:360 -c:v libx264 -profile:v main -level 3.0 -pix_fmt yuv420p -b:v 700k -g 30 -an \
  -movflags +frag_keyframe+empty_moov+default_base_moof "$a/web.mp4"
cp "$here/web.html" "$a/"
xcrun -sdk iphoneos clang -fobjc-arc -O2 -Wall -target arm64-apple-ios15.0 "$here/spesvideo.m" -o "$a/SpesVideo" \
  -framework UIKit -framework WebKit -framework AVFoundation -framework CoreMedia -framework CoreVideo -framework QuartzCore -framework Foundation
cat > "$a/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>dev.spes.video</string><key>CFBundleName</key><string>SpesVideo</string><key>CFBundleDisplayName</key><string>Video test</string>
<key>CFBundleExecutable</key><string>SpesVideo</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string><key>MinimumOSVersion</key><string>15.0</string><key>UIDeviceFamily</key><array><integer>1</integer></array>
<key>CFBundleSupportedPlatforms</key><array><string>iPhoneOS</string></array><key>UILaunchScreen</key><dict/>
<key>UISupportedInterfaceOrientations</key><array><string>UIInterfaceOrientationPortrait</string></array>
</dict></plist>
P
plutil -convert binary1 "$a/Info.plist"
