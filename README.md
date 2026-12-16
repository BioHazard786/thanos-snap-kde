# Thanos Snap

A KWin effect for KDE Plasma: closed windows crumble into dust, like deleting a message in Telegram.
The motion is ported from Telegram Android's `ThanosEffect`.

There are two versions. Pick one; if both are on, only one of them animates each window.

| Basic | Advanced |
|---|---|
| ![Basic: the dust stays inside the window](docs/basic.gif) | ![Advanced: the dust flies out of the window](docs/advanced.gif) |
| Dust stays inside the window's area | Dust flies past the window's edges |
| Installs in your home folder, nothing to compile | Compiled on your machine, needs `sudo` |
| Keeps working after KWin updates | Has to be reinstalled after each new KWin version |

**Not sure? Take Basic.** Both are made for Plasma 6.8 on Wayland. Basic also works on 6.6 and 6.7; Advanced is built for the KWin you have installed.

## Basic

1. Open System Settings → Window Management → Desktop Effects.
2. Click **Get New…**, search for **Thanos Snap** and install it.
3. Tick **Thanos Snap (Basic)** in the list and click Apply.

It is also [on the KDE Store](https://www.opendesktop.org/p/2384339/). To remove it, turn it off, then
uninstall it from the same **Get New…** window.

<details>
<summary>Install from the terminal instead</summary>

    git clone https://github.com/BioHazard786/thanos-snap-kde
    cd thanos-snap-kde
    kpackagetool6 --type KWin/Effect --install basic

Then turn it on in Desktop Effects, as in step 3.

- Update: `git pull`, then `kpackagetool6 --type KWin/Effect --upgrade basic`, then log out and back in.
- Remove: turn it off, then `kpackagetool6 --type KWin/Effect --remove thanossnap-basic`.

</details>

## Advanced

    git clone https://github.com/BioHazard786/thanos-snap-kde
    cd thanos-snap-kde
    ./advanced/install.sh

The script installs the build packages (your package manager asks first), builds the effect for your
KWin, installs it and turns it on. It never changes your KWin version: if the matching KWin headers are
not available, it stops and tells you to update your system first.

The script is tested on Arch, openSUSE Tumbleweed and KDE neon. It also supports Fedora, where the effect
is developed. It can't install on image-based systems such as Kinoite or Bazzite; use Basic there.

**After a KWin update** to a new version, the effect stops loading and windows close normally again.
Log out and back in, then run `./advanced/install.sh` again.

**Remove:** turn off **Thanos Snap** in Desktop Effects, then run this in the folder you installed from:

    sudo xargs rm -f < advanced/build/install_manifest.txt

### Build by hand

You need CMake, a C++23 compiler, Extra CMake Modules, and the development packages for Qt 6, KF6,
epoxy, libdrm, Wayland, Vulkan and KWin. The KWin one has to match your installed KWin exactly: **read
the transaction before accepting it**, because dnf may offer to downgrade KWin to get there.

    cd advanced
    cmake -B build -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr
    cmake --build build --clean-first
    sudo cmake --install build

## Speed

By default the snap follows System Settings' global animation speed. To set its own length instead:

- **Basic:** Desktop Effects, then the settings button next to **Thanos Snap (Basic)**, then **Duration**.
- **Advanced** has no settings page. Run `kwriteconfig6 --file kwinrc --group Effect-thanossnap --key Duration 2000`, then `qdbus-qt6 org.kde.KWin /KWin reconfigure`.

The value is in milliseconds (the default is 1470); 0 goes back to following the global speed.

The dust starts from the left side by default. To start it elsewhere, for example from the close button's corner:

- **Basic:** the same settings page, **Start from**.
- **Advanced:** `kwriteconfig6 --file kwinrc --group Effect-thanossnap --key StartFrom 5`, then `qdbus-qt6 org.kde.KWin /KWin reconfigure`.
  The values are 0 left, 1 right, 2 top, 3 bottom, 4 top left, 5 top right, 6 bottom left, 7 bottom right,
  and 8 the close button's corner, which follows the title bar button layout in System Settings.

## Development

    dev/test.sh          # tests both effects in a headless KWin, does not touch your desktop
    SCALE=1.3 SHOTS=/some/dir dev/test.sh
    dev/record.sh        # records the GIFs above again
    dev/package.sh       # builds dist/thanossnap-basic-<version>.tar.gz to upload to the KDE Store

These need the Advanced build packages, `spectacle` and `qml-qt6`; recording also needs `ffmpeg`.

To release: set `Version` in `basic/metadata.json` and `advanced/metadata.json`, commit, then
`git tag -a v<version> -m "<release notes>"` and `git push origin v<version>`. GitHub Actions builds
the tarball and publishes the release with the tag message as notes. The KDE Store upload stays manual.

Tuning: for Advanced, `s_duration`, `s_spread` and `s_maxParticles` are at the top of
`advanced/thanossnap.cpp`.
For Basic, the duration is in `basic/contents/code/main.js`, and `spread` and `cellSize` are in
`basic/contents/shaders/snap.frag` (`dev/package.sh` regenerates `snap_core.frag` from it: the same file with `#version 140` on top, for Plasma 6.6).

## License

GPL-2.0-or-later, see [LICENSE](LICENSE).
