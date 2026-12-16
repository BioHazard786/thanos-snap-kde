// SPDX-License-Identifier: GPL-2.0-or-later
// Structure and window filter follow KWin's Scale effect.
"use strict";

const ignored = {
    "ksmserver ksmserver": [],
    "ksmserver-logout-greeter ksmserver-logout-greeter": [],
    "ksplashqml ksplashqml": [],
    "spectacle org.kde.spectacle": ["region-editor"],
};

// StartFrom's choices in order (Left, Right, Top, Bottom, Top left, Top right, Bottom left, Bottom right)
// as the shader's sweepX and sweepY.
const sweeps = [[-1, 0], [1, 0], [0, -1], [0, 1], [-1, -1], [1, -1], [-1, 1], [1, 1]];

function shouldSnap(window) {
    // Plasma's panels and popups share one window class with its dialogs; only the dialogs have a title bar.
    if (window.windowClass == "plasmashell plasmashell"
            || window.windowClass == "plasmashell org.kde.plasmashell") {
        return window.hasDecoration;
    }
    const tags = ignored[window.windowClass];
    if (tags && (tags.length === 0 || tags.includes(window.tag))) {
        return false;
    }
    if (window.hasDecoration) {
        return true;
    }
    if (window.popupWindow || window.lockScreen || window.outline || !window.managed) {
        return false;
    }
    return window.normalWindow || window.dialog;
}

class ThanosSnapEffect {
    constructor() {
        this.shader = effect.addFragmentShader(Effect.MapTexture, "snap.frag");
        effects.windowClosed.connect(this.slotWindowClosed.bind(this));
        effects.windowDataChanged.connect(this.slotWindowDataChanged.bind(this));
        effect.configChanged.connect(this.loadConfig.bind(this));
        this.loadConfig();
    }

    loadConfig() {
        this.customDuration = effect.readConfig("Duration", 0);
        this.sweep = sweeps[effect.readConfig("StartFrom", 0)] || sweeps[0];
    }

    duration() {
        const global = animationTime(1470);
        // A custom duration ignores the global speed, but animations switched off stay off.
        return this.customDuration && global > 1 ? this.customDuration : global;
    }

    slotWindowClosed(window) {
        if (effects.hasActiveFullScreenEffect || !window.visible || window.skipsCloseAnimation || !shouldSnap(window)) {
            return;
        }
        // Makes the stock open/close effects cancel their own close animation.
        if (effect.isGrabbed(window, Effect.WindowClosedGrabRole) || !effect.grab(window, Effect.WindowClosedGrabRole)) {
            return;
        }
        // shortcut: one value for all windows, wrong while windows close on screens with different scales
        effect.setUniform(this.shader, "scale", window.screen.devicePixelRatio);
        effect.setUniform(this.shader, "sweepX", this.sweep[0]);
        effect.setUniform(this.shader, "sweepY", this.sweep[1]);
        window.snapAnimation = animate({
            window: window,
            curve: QEasingCurve.Linear,
            duration: this.duration(),
            animations: [{
                type: Effect.Shader,
                fragmentShader: this.shader,
                from: 0,
                to: 1
            }]
        });
    }

    slotWindowDataChanged(window, role) {
        if (role == Effect.WindowClosedGrabRole && window.snapAnimation && effect.isGrabbed(window, role)) {
            cancel(window.snapAnimation);
            delete window.snapAnimation;
        }
    }
}

new ThanosSnapEffect();
