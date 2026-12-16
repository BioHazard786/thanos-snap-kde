#!/usr/bin/env bash
# Smoke test for both effects in a headless KWin; your desktop is not touched.
# SHOTS=/some/dir dev/test.sh also saves screenshots from partway through the animation.
# SCALE=1.3 dev/test.sh runs it on a scaled screen.
set -euo pipefail
script=$(readlink -f "$0")
SLOW=4 # so there is time to look (the animation then lasts 5.9 s)
SIZE=1600x1000
LIMIT=200
source "$(dirname "$script")/headless.sh"

# KWin 6.6 loads snap_core.frag, which needs its own #version line; 6.7 and later load snap.frag.
cmp <(tail -n +2 basic/contents/shaders/snap_core.frag) basic/contents/shaders/snap.frag || fail "snap_core.frag must be snap.frag with #version 140 on top"

cat > "$tmp/window.qml" <<'QML'
import QtQuick
import QtQuick.Window
Window {
    width: 640; height: 420; visible: true; title: "snap test"; color: "transparent"
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "#e53935" }
            GradientStop { position: 0.5; color: "#43a047" }
            GradientStop { position: 1; color: "#1e88e5" }
        }
        Text { x: 40; y: 30; text: "TOP LEFT"; font.pixelSize: 48; color: "white" }
        Rectangle { x: 320; y: 210; width: 280; height: 170; color: "#80000000" }
    }
}
QML
sed 's/visible: true;/visibility: Window.Maximized;/' "$tmp/window.qml" >"$tmp/maximized.qml"
cp "$tmp/window.qml" "$tmp/closebutton.qml" # same window, its own screenshot names

save() { [[ -z "${SHOTS:-}" ]] || shot "$SHOTS/$1.png"; }

run() { # effect, window count, window kind
    local name=$1-$2-$3 running
    windows=()
    for _ in $(seq "$2"); do open_window "$tmp/$3.qml"; done
    sleep 2
    save "$name-before"
    kill "${windows[@]}"
    sleep 0.8
    running=$(active)
    grep -qx "$1" <<<"$running" || fail "effect did not start ($name); active: $running"
    grep -qx scale <<<"$running" && fail "Scale is animating the window too ($name)"
    save "$name-middle"
    sleep 7
    grep -qx "$1" <<<"$(active)" && fail "effect never finished ($name)"
    save "$name-after"
}

for effect in thanossnap thanossnap-basic; do
    load "$effect"
    run "$effect" 1 window
    run "$effect" 3 window
    run "$effect" 1 maximized
    effects unloadEffect "$effect"
done

# A custom Duration ignores the 4x slowdown: 1 s instead of 5.9 s.
for effect in thanossnap thanossnap-basic; do
    kwriteconfig6 --file kwinrc --group "Effect-$effect" --key Duration 1000
    load "$effect"
    open_window "$tmp/window.qml"
    sleep 2
    kill "${windows[-1]}"
    sleep 0.5
    grep -qx "$effect" <<<"$(active)" || fail "effect did not start with a custom duration ($effect)"
    sleep 2.5
    grep -qx "$effect" <<<"$(active)" && fail "custom duration ignored ($effect)"
    effects unloadEffect "$effect"
    kwriteconfig6 --file kwinrc --group "Effect-$effect" --key Duration --delete
done

# Starting from the top right corner.
for effect in thanossnap thanossnap-basic; do
    kwriteconfig6 --file kwinrc --group "Effect-$effect" --key StartFrom 5
    load "$effect"
    run "$effect" 1 window
    effects unloadEffect "$effect"
    kwriteconfig6 --file kwinrc --group "Effect-$effect" --key StartFrom --delete
done

# Advanced following the close button, moved to the left.
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key ButtonsOnLeft XS
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key ButtonsOnRight HIA
kwriteconfig6 --file kwinrc --group Effect-thanossnap --key StartFrom 8
load thanossnap
run thanossnap 1 closebutton
effects unloadEffect thanossnap
kwriteconfig6 --file kwinrc --group Effect-thanossnap --key StartFrom --delete
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key ButtonsOnLeft --delete
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key ButtonsOnRight --delete

# With both turned on, only one may animate a window.
load thanossnap
load thanossnap-basic
open_window "$tmp/window.qml"
sleep 2
kill "${windows[-1]}"
sleep 0.8
[[ $(active | grep -c '^thanossnap') == 1 ]] || fail "both effects animate the same window; active: $(active)"

kill -0 "$kwin" 2>/dev/null || fail "KWin died"
grep -qiE 'failed to (compile|link)' "$log" && fail "shader errors in log"
echo PASS
