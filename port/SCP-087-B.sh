#!/bin/bash
APPDIR="$(cd "$(dirname "$0")" && pwd)/scp087b"
cd "$APPDIR" || exit 1
export HOME="$APPDIR"
export XDG_DATA_HOME="$APPDIR/save"
mkdir -p "$XDG_DATA_HOME"
export GODOT_SILENCE_ROOT_WARNING=1
./godot4 --main-pack "$APPDIR/scp087b.pck" --rendering-driver opengl3 --fullscreen > "$APPDIR/run.log" 2>&1
