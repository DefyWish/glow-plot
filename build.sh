#!/bin/zsh -f
set -eu
cd "${0:A:h}"
b="$PWD/build.noindex"
app="$b/GlowPlot.app"
dest="$app/Contents"
mkdir -p "$dest/MacOS" "$dest/Resources" "$b/modules"
export CLANG_MODULE_CACHE_PATH="$b/modules"
export MACOSX_DEPLOYMENT_TARGET=14.0
for name in Panel Nixie Trace; do
  clang -fobjc-arc -O2 -fmodules -Wall -c Sources/$name.m -o "$b/$name.o"
done
for name in xdrfile xdrfile_xtc; do
  clang -O2 -Wno-implicit-const-int-float-conversion -fwrapv -c Vendor/xdrfile/$name.c -o "$b/$name.o"
done
swiftc -swift-version 5 -Xcc -DACCELERATE_NEW_LAPACK -target "$(uname -m)-apple-macos14.0" -module-cache-path "$b/modules" -import-objc-header Sources/Glow.h Sources/*.swift "$b"/{Panel,Nixie,Trace,xdrfile,xdrfile_xtc}.o -framework AppKit -framework Accelerate -framework MetalKit "${@}" -o "$dest/MacOS/GlowPlot"
cp Info.plist "$dest/"
rsync -r --delete --exclude='.DS_Store' Resources/ "$dest/Resources/"
cp NOTICE LICENSE "$dest/Resources/"
codesign --force -s - "$app"
codesign --verify --strict "$app"
