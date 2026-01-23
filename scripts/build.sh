#!/usr/bin/env bash
set -e

CONFIG="${1:-debug}"

if [ "$CONFIG" = "release" ]; then
    swift build -c release
    BIN=.build/release/mofi
else
    swift build
    BIN=.build/debug/mofi
fi

APP=dist/mofi.app

mkdir -p $APP/Contents/MacOS
mkdir -p $APP/Contents/Resources

cp $BIN $APP/Contents/MacOS/mofi
cp Info.plist $APP/Contents/Info.plist

codesign --force --deep --sign - $APP
