#!/bin/zsh
set -eu
cd "${0:A:h}"
[[ -x 'build/Awesome Shell.app/Contents/MacOS/AwesomeShell' ]] || ./build.sh
open -n 'build/Awesome Shell.app'
