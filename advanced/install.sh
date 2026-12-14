#!/usr/bin/env bash
# Builds Thanos Snap for the KWin on this machine, installs it and turns it on.
# Run it again after KWin updates to a new version. Run as your normal user; it calls sudo itself.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

die() { echo "error: $*" >&2; exit 1; }

[[ $EUID -ne 0 ]] || die "run this as your normal user, not root"
[[ ! -e /run/ostree-booted ]] || die "/usr is read-only on image-based systems (Kinoite, Bazzite), so this can't install there"
command -v kwin_wayland >/dev/null || die "KWin is not installed"
kwin=$(QT_QPA_PLATFORM=offscreen kwin_wayland --version | awk '{print $2}')
[[ $kwin =~ ^[0-9]+(\.[0-9]+)+$ ]] || die "could not read the KWin version"
[[ $(printf '%s\n' 6.8 "$kwin" | sort -V | head -1) == 6.8 ]] || die "KWin 6.8 or newer is needed, this is $kwin"

# The KWin headers are pinned to the installed KWin: unpinned, dnf may downgrade KWin to match them.
stale="could not install the build packages. If the KWin headers were not found, update your system, log out and back in, then run this again"
libs=('cmake(Qt6Gui)' 'cmake(Qt6Quick)' 'cmake(Qt6Widgets)' 'cmake(KF6Config)' 'cmake(KF6CoreAddons)' 'cmake(KF6WindowSystem)'
      'pkgconfig(epoxy)' 'pkgconfig(libdrm)' 'pkgconfig(wayland-server)' 'pkgconfig(vulkan)')
if command -v dnf >/dev/null; then
    sudo dnf install cmake make gcc-c++ extra-cmake-modules vulkan-headers "${libs[@]}" \
        "kwin-devel-$(rpm -q --qf '%{VERSION}-%{RELEASE}.%{ARCH}' kwin)" || die "$stale"
elif command -v zypper >/dev/null; then
    sudo zypper install cmake make gcc-c++ kf6-extra-cmake-modules vulkan-headers "${libs[@]}" \
        "kwin6-devel=$(rpm -q --qf '%{VERSION}-%{RELEASE}' kwin6)" || die "$stale"
elif command -v pacman >/dev/null; then
    sudo pacman -S --needed base-devel cmake extra-cmake-modules vulkan-headers || die "$stale"
elif command -v apt-get >/dev/null; then
    sudo apt-get install cmake make g++ libvulkan-dev qt6-declarative-dev \
        "kwin-dev=$(dpkg-query -W -f '${Version}' kwin-common)" || die "$stale"
else
    echo "Unknown distribution: assuming the build packages are already installed."
fi

cmake -B build -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr
cmake --build build --clean-first  # updated headers can be older than the objects

# KWin silently ignores effects built for any other version.
grep -aqF "org.kde.kwin.EffectPluginFactory$kwin" build/plugins/kwin/effects/plugins/thanossnap.so ||
    die "the KWin headers do not match the installed KWin $kwin; nothing was installed"

sudo cmake --install build

kwriteconfig6 --file kwinrc --group Plugins --key thanossnapEnabled true
effects() { busctl --user call org.kde.KWin /Effects org.kde.kwin.Effects "$1" s thanossnap 2>/dev/null || true; }
if [[ $(effects isEffectLoaded) != "b true" && $(effects loadEffect) == "b true" ]]; then
    echo "Done. Close a window to see it."
else
    echo "Done. Log out and back in to start using this build."
fi
