#!/bin/zsh
set -eu
cd "${0:A:h}"
mkdir -p build
stage=$(mktemp -d build/stage.XXXXXX)
trap 'rm -rf "$stage"' EXIT
bundle="$stage/Awesome Shell.app"
app="$bundle/Contents"
res="$app/Resources"
mkdir -p "$app/MacOS" "$res"
clang -c src/pty.c -o build/pty.o
swiftc -import-objc-header src/pty.h src/main.swift src/OutputRows.swift build/pty.o -o "$app/MacOS/AwesomeShell"
[[ -f node_modules/@xterm/xterm/lib/xterm.js ]] || npm ci
cp src/*.{html,js,py} node_modules/@xterm/xterm/{lib/xterm.js,css/xterm.css} node_modules/@xterm/addon-fit/lib/addon-fit.js "$res/"
for lib in xterm addon-fit; do cp "node_modules/@xterm/$lib/LICENSE" "$res/LICENSE-$lib"; done
mkdir "$res/zsh"
cp src/zsh/{.zshenv,.zprofile,.zshrc,calc.py,folders.zsh} "$res/zsh/"
swiftc -O src/recent.swift -o "$res/recent-tool"
codesign --force --sign - "$res/recent-tool"
cp -R src/bin src/scripts vendor "$res/"
cp examples/capture.sgf "$res/"
cp src/Info.plist "$app/"
mkdir "$stage/AppIcon.iconset"
swift tools/icon.swift "$stage/AppIcon.iconset"
iconutil -c icns "$stage/AppIcon.iconset" -o "$res/AppIcon.icns"
cp "$stage/AppIcon.iconset/icon_512x512@2x.png" assets/AppIcon.png
codesign --force --sign - "$bundle"
codesign --verify --deep --strict "$bundle"
# Swap whole bundles without overwriting a running executable.
swift tools/install.swift "$bundle" "build/Awesome Shell.app"
