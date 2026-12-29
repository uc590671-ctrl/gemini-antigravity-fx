#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
mkdir -p Build
swiftc -O -target "$(uname -m)-apple-macosx14.0" -suppress-warnings Sources/{Knot,Prism,Shaders,CalligraphyPath,FXRenderer,Settings}.swift Tools/Preview/main.swift -o Build/Preview
