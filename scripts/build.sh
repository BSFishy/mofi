#!/usr/bin/env bash
set -e

swift build -c release

APP=dist/mofi.app
BIN=.build/release/mofi

mkdir -p $APP/Contents/MacOS
mkdir -p $APP/Contents/Resources

cp $BIN $APP/Contents/MacOS/mofi
cp Info.plist $APP/Contents/Info.plist

codesign --force --deep --sign - $APP
