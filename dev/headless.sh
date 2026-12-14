# Sourced by test.sh and record.sh: builds both effects and starts a headless KWin with its own
# D-Bus session, config and data; your desktop is not touched.
# Set before sourcing: SLOW (animation slowdown), SIZE (screen size), LIMIT (seconds).
cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.."

if [[ "${1:-}" != --inside ]]; then
    cmake -S advanced -B advanced/build -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr >/dev/null
    cmake --build advanced/build --clean-first >/dev/null  # restored or updated headers can be older than the objects
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    mkdir -p "$tmp/config" "$tmp/cache" "$tmp/run" "$tmp/data"
    chmod 700 "$tmp/run"
    printf '[KDE]\nAnimationDurationFactor=%s\n' "$SLOW" > "$tmp/config/kdeglobals"
    # A bus with no service files, so nothing (portals, wallet) gets started and left behind.
    cat > "$tmp/bus.conf" <<'XML'
<busconfig>
  <type>session</type>
  <listen>unix:tmpdir=/tmp</listen>
  <policy context="default">
    <allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/>
  </policy>
</busconfig>
XML
    XDG_DATA_HOME="$tmp/data" kpackagetool6 --type KWin/Effect --install basic >/dev/null
    XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache" XDG_DATA_HOME="$tmp/data" XDG_RUNTIME_DIR="$tmp/run" TMPDIR_TEST="$tmp" \
        timeout "$LIMIT" dbus-run-session --config-file="$tmp/bus.conf" -- "$script" --inside
    exit
fi

tmp=$TMPDIR_TEST
log=$tmp/kwin.log
pids=()
fail() {
    echo "FAIL: $*"
    grep -iE 'thanos|shader|error' "$log" | head -40 || true
    exit 1
}
trap 'kill "${pids[@]}" 2>/dev/null || true; wait 2>/dev/null || true' EXIT

unset WAYLAND_DISPLAY DISPLAY
QT_PLUGIN_PATH="$PWD/advanced/build/plugins" KWIN_SCREENSHOT_NO_PERMISSION_CHECKS=1 \
    kwin_wayland --virtual --width "${SIZE%x*}" --height "${SIZE#*x}" --scale "${SCALE:-1}" --socket wayland-thanos --no-lockscreen --no-global-shortcuts >"$log" 2>&1 &
kwin=$!
pids+=("$kwin")

effects() { qdbus-qt6 org.kde.KWin /Effects "org.kde.kwin.Effects.$1" "${@:2}" 2>/dev/null; }
active() { qdbus-qt6 org.kde.KWin /Effects org.freedesktop.DBus.Properties.Get org.kde.kwin.Effects activeEffects; }
load() {
    [[ $(effects loadEffect "$1") == true ]] || fail "$1 did not load"
    grep -qE 'thanossnap: failed|Shader failed to load|thanossnap-basic.*error' "$log" && fail "$1: shaders did not compile"
    return 0
}
for _ in $(seq 50); do effects isEffectLoaded scale >/dev/null && break; sleep 0.2; done

shot() { # file
    WAYLAND_DISPLAY=wayland-thanos QT_QPA_PLATFORM=wayland spectacle -b -n -f -o "$1" >/dev/null 2>&1 || echo "screenshot $1 failed"
}

windows=()
open_window() { # qml file
    WAYLAND_DISPLAY=wayland-thanos QT_QPA_PLATFORM=wayland qml-qt6 "$1" >>"$tmp/window.log" 2>&1 &
    windows+=("$!")
    pids+=("$!")
}
