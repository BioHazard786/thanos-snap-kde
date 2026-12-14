#!/usr/bin/env bash
# Records docs/basic.gif and docs/advanced.gif from the real effects in a headless KWin.
set -euo pipefail
script=$(readlink -f "$0")
SLOW=50 # leaves time for a screenshot per frame
SIZE=1280x800
LIMIT=400
source "$(dirname "$script")/headless.sh"

fps=25
frames=38 # 1.47 s, plus one

# Not full screen: that would get focus and cover the dust when the window closes.
cat > "$tmp/background.qml" <<'QML'
import QtQuick
import QtQuick.Window
Window { visibility: Window.Maximized; flags: Qt.FramelessWindowHint; color: "#20242c" }
QML
cat > "$tmp/window.qml" <<'QML'
import QtQuick
import QtQuick.Window
Window {
    width: 720; height: 440; visible: true; title: "Thanos Snap"
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "#7b2ff7" }
            GradientStop { position: 0.5; color: "#f107a3" }
            GradientStop { position: 1; color: "#ff9a3c" }
        }
        Text { anchors.centerIn: parent; text: "*snap*"; font.pixelSize: 110; font.bold: true; color: "white" }
    }
}
QML

open_window "$tmp/background.qml"
sleep 2
for name in advanced basic; do
    effect=thanossnap
    [[ $name == advanced ]] || effect=thanossnap-basic
    load "$effect"
    open_window "$tmp/window.qml"
    sleep 15 # the slowed opening animation of the Scale effect
    mkdir "$tmp/$name"
    shot "$tmp/$name/00.png"
    kill "${windows[-1]}"
    start=$(date +%s%N)
    for i in $(seq $((frames - 1))); do
        wait_ns=$((start + i * 1000000000 * SLOW / fps - $(date +%s%N)))
        ((wait_ns > 0)) || fail "screenshots are too slow, raise SLOW"
        sleep "$(printf '%d.%09d' $((wait_ns / 1000000000)) $((wait_ns % 1000000000)))"
        shot "$tmp/$name/$(printf %02d "$i").png"
    done
    sleep 3
    effects unloadEffect "$effect"
    # Holds the intact window for 0.8 s and the empty screen for 0.6 s.
    ffmpeg -loglevel error -y -framerate "$fps" -i "$tmp/$name/%02d.png" -filter_complex \
        "tpad=start_mode=clone:start_duration=0.8:stop_mode=clone:stop_duration=0.6,scale=640:-1:flags=area,split[a][b];[a]palettegen=max_colors=200[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" \
        "docs/$name.gif"
done
ls -l docs/*.gif
