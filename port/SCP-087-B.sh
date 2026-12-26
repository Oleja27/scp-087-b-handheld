#!/bin/bash
XDG_DATA_HOME=${XDG_DATA_HOME:-$HOME/.local/share}
if [ -d "/opt/system/Tools/PortMaster/" ]; then controlfolder="/opt/system/Tools/PortMaster"
elif [ -d "/opt/tools/PortMaster/" ]; then controlfolder="/opt/tools/PortMaster"
else controlfolder="/roms/ports/PortMaster"
fi
source "$controlfolder/control.txt"
[ -f "${controlfolder}/mod_${CFW_NAME}.txt" ] && source "${controlfolder}/mod_${CFW_NAME}.txt"
get_controls
GAMEDIR="$(cd "$(dirname "$0")/../.." && pwd)/ports/scp087b"
cd "$GAMEDIR" || exit 1
weston_dir=/tmp/weston
$ESUDO mkdir -p "${weston_dir}"
$ESUDO mount "$controlfolder/libs/weston_pkg_0.2.squashfs" "${weston_dir}"
$GPTOKEYB "godot4" &
$ESUDO env CRUSTY_SHOW_CURSOR=0 "$weston_dir/westonwrap.sh" headless noop kiosk crusty_x11egl XDG_DATA_HOME="$GAMEDIR/save" HOME="$GAMEDIR" "$GAMEDIR/godot4" --main-pack "$GAMEDIR/scp087b.pck" --display-driver x11 --rendering-driver opengl3_es --fullscreen > "$GAMEDIR/run.log" 2>&1
$ESUDO umount "${weston_dir}"
pm_finish
