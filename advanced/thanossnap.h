// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#include "effect/effect.h"
#include "effect/effectwindow.h"
#include "effect/timeline.h"
#include "scene/item.h"

#include <QVector2D>

#include <map>
#include <memory>

namespace KWin
{

class GLFramebuffer;
class GLShader;
class GLTexture;

class ThanosSnapEffect : public Effect
{
    Q_OBJECT

public:
    ThanosSnapEffect();
    ~ThanosSnapEffect() override;

    static bool supported();

    void reconfigure(ReconfigureFlags flags) override;
    void prePaintScreen(ScreenPrePaintData &data) override;
    void prePaintWindow(RenderView *view, EffectWindow *w, WindowPrePaintData &data) override;
    bool drawWindow(const RenderTarget &renderTarget, const RenderViewport &viewport, EffectWindow *w, int mask, const Region &deviceRegion, WindowPaintData &data) override;
    void postPaintScreen() override;
    bool isActive() const override;

    int requestedEffectChainPosition() const override
    {
        return 70;
    }

private:
    struct Animation
    {
        EffectWindowDeletedRef deletedRef;
        ItemEffect itemEffect;
        TimeLine timeLine;
        // Snapshot of the window and its shadow, taken on the first frame.
        std::unique_ptr<GLTexture> texture;
        double textureScale = 1;
    };

    void slotWindowClosed(EffectWindow *w);
    void slotWindowDataChanged(EffectWindow *w, int role);
    bool snapshot(EffectWindow *w, Animation &animation);

    std::unique_ptr<GLShader> m_shader;
    std::map<EffectWindow *, Animation> m_animations;
    int m_customDuration = 0; // ms, 0 = default
    QVector2D m_sweep{-1, 0}; // the side the dust starts from, see snap.vert
};

} // namespace KWin
