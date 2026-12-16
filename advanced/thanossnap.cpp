// SPDX-License-Identifier: GPL-2.0-or-later
// Window lifecycle follows KWin's Fall Apart effect, the window filter its Scale effect.
#include "thanossnap.h"

#include "core/output.h"
#include "core/pixelgrid.h"
#include "core/rendertarget.h"
#include "core/renderviewport.h"
#include "effect/effecthandler.h"
#include "opengl/glframebuffer.h"
#include "opengl/glshader.h"
#include "opengl/glshadermanager.h"
#include "opengl/gltexture.h"
#include "scene/windowitem.h"

#include <KConfigGroup>
#include <KSharedConfig>

#include <algorithm>
#include <cmath>

using namespace std::chrono_literals;

namespace KWin
{

// Telegram's run is 1.7 shader seconds played at 1.15x.
static constexpr auto s_duration = 1470ms;
static constexpr float s_shaderDuration = 1.7;
// Telegram's speeds are tuned for chat bubbles; windows are much bigger.
static constexpr float s_spread = 2.0;
static constexpr double s_maxParticles = 250'000;
static constexpr double s_minParticleSize = 2.0; // device pixels
// StartFrom's choices in order: Left, Right, Top, Bottom, Top left, Top right, Bottom left, Bottom right.
// 8 is the close button's corner, top left or top right.
static const QVector2D s_sweeps[] = {{-1, 0}, {1, 0}, {0, -1}, {0, 1}, {-1, -1}, {1, -1}, {-1, 1}, {1, 1}};
static constexpr int s_closeButton = 8;

static bool shouldSnap(EffectWindow *w)
{
    const QString windowClass = w->windowClass();
    if (windowClass == QLatin1String("plasmashell plasmashell") || windowClass == QLatin1String("plasmashell org.kde.plasmashell")) {
        return w->hasDecoration();
    }
    if (windowClass == QLatin1String("ksmserver ksmserver")
        || windowClass == QLatin1String("ksmserver-logout-greeter ksmserver-logout-greeter")
        || windowClass == QLatin1String("ksplashqml ksplashqml")
        || (windowClass == QLatin1String("spectacle org.kde.spectacle") && w->tag() == QLatin1String("region-editor"))) {
        return false;
    }
    if (w->hasDecoration()) {
        return true;
    }
    if (w->isPopupWindow() || w->isLockScreen() || w->isOutline() || !w->isManaged()) {
        return false;
    }
    return w->isNormalWindow() || w->isDialog();
}

bool ThanosSnapEffect::supported()
{
    return effects->isOpenGLCompositing() && effects->animationsSupported();
}

ThanosSnapEffect::ThanosSnapEffect()
{
    effects->makeOpenGLContextCurrent();
    m_shader = ShaderManager::instance()->generateShaderFromFile(ShaderTrait::MapTexture,
                                                                 QStringLiteral(":/thanossnap/snap.vert"),
                                                                 QStringLiteral(":/thanossnap/snap.frag"));
    if (!m_shader) {
        qWarning("thanossnap: failed to load shaders, windows will close without the effect");
        return;
    }
    reconfigure(ReconfigureAll);
    connect(effects, &EffectsHandler::windowClosed, this, &ThanosSnapEffect::slotWindowClosed);
    connect(effects, &EffectsHandler::windowDataChanged, this, &ThanosSnapEffect::slotWindowDataChanged);
}

ThanosSnapEffect::~ThanosSnapEffect()
{
    effects->makeOpenGLContextCurrent();
}

void ThanosSnapEffect::reconfigure(ReconfigureFlags)
{
    auto config = KSharedConfig::openConfig(QStringLiteral("kwinrc"));
    config->reparseConfiguration();
    const KConfigGroup group = config->group(QStringLiteral("Effect-thanossnap"));
    m_customDuration = group.readEntry("Duration", 0);
    const int startFrom = group.readEntry("StartFrom", 0);
    if (startFrom == s_closeButton) {
        // The title bar's button layout; X is the close button, the default layout has it on the right.
        const bool left = config->group(QStringLiteral("org.kde.kdecoration2")).readEntry("ButtonsOnLeft", QStringLiteral("MS")).contains(QLatin1Char('X'));
        m_sweep = s_sweeps[left ? 4 : 5];
    } else {
        m_sweep = s_sweeps[startFrom >= 0 && startFrom < int(std::size(s_sweeps)) ? startFrom : 0];
    }
}

void ThanosSnapEffect::slotWindowClosed(EffectWindow *w)
{
    if (effects->hasActiveFullScreenEffect() || !w->isVisible() || w->skipsCloseAnimation() || !shouldSnap(w)) {
        return;
    }
    const void *grab = w->data(WindowClosedGrabRole).value<void *>();
    if (grab && grab != this) {
        return;
    }
    // Makes the stock open/close effects cancel their own close animation.
    w->setData(WindowClosedGrabRole, QVariant::fromValue(static_cast<void *>(this)));

    Animation &animation = m_animations[w];
    animation.deletedRef = EffectWindowDeletedRef(w);
    animation.itemEffect = ItemEffect(w->windowItem());
    const std::chrono::milliseconds global(animationTime(s_duration));
    // A custom duration ignores the global speed, but animations switched off stay off.
    animation.timeLine.setDuration(m_customDuration > 0 && global > 1ms ? std::chrono::milliseconds(m_customDuration) : global);
    effects->addRepaintFull();
}

void ThanosSnapEffect::slotWindowDataChanged(EffectWindow *w, int role)
{
    if (role != WindowClosedGrabRole || w->data(role).value<void *>() == this) {
        return;
    }
    effects->makeOpenGLContextCurrent();
    m_animations.erase(w);
}

void ThanosSnapEffect::prePaintScreen(ScreenPrePaintData &data)
{
    if (!m_animations.empty()) {
        data.mask |= PAINT_SCREEN_WITH_TRANSFORMED_WINDOWS;
    }
    effects->prePaintScreen(data);
}

void ThanosSnapEffect::prePaintWindow(RenderView *view, EffectWindow *w, WindowPrePaintData &data)
{
    if (auto it = m_animations.find(w); it != m_animations.end()) {
        it->second.timeLine.advance(view);
        data.setTransformed();
    }
    effects->prePaintWindow(view, w, data);
}

bool ThanosSnapEffect::snapshot(EffectWindow *w, Animation &animation)
{
    const double scale = w->screen()->scale();
    const RectF geometry = snapToPixels(w->expandedGeometry(), scale);
    const QSize size = (geometry.size() * scale).toSize();
    if (size.isEmpty()) {
        return false;
    }
    auto texture = GLTexture::allocate(GL_RGBA8, size);
    if (!texture) {
        return false;
    }
    texture->setContentTransform(OutputTransform::FlipY);
    texture->setFilter(GL_LINEAR);
    texture->setWrapMode(GL_CLAMP_TO_EDGE);

    GLFramebuffer framebuffer(texture.get());
    if (!framebuffer.valid()) {
        return false;
    }
    RenderTarget renderTarget(&framebuffer);
    RenderViewport viewport(geometry, scale, renderTarget, QPoint());

    GLFramebuffer::pushFramebuffer(&framebuffer);
    glClearColor(0, 0, 0, 0);
    glClear(GL_COLOR_BUFFER_BIT);
    WindowPaintData data;
    const bool ok = effects->drawWindow(renderTarget, viewport, w, PAINT_WINDOW_TRANSFORMED | PAINT_WINDOW_TRANSLUCENT, Region::infinite(), data);
    GLFramebuffer::popFramebuffer();
    if (!ok) {
        return false;
    }

    animation.texture = std::move(texture);
    animation.textureScale = scale;
    return true;
}

bool ThanosSnapEffect::drawWindow(const RenderTarget &renderTarget, const RenderViewport &viewport, EffectWindow *w, int mask, const Region &deviceRegion, WindowPaintData &data)
{
    const auto it = m_animations.find(w);
    if (it == m_animations.end() || (!it->second.texture && !snapshot(w, it->second))) {
        return effects->drawWindow(renderTarget, viewport, w, mask, deviceRegion, data);
    }
    const Animation &animation = it->second;

    const double scale = viewport.scale();
    const RectF expanded = snapToPixels(w->expandedGeometry(), animation.textureScale);
    const QPointF offset = expanded.topLeft() - snapToPixels(w->frameGeometry(), animation.textureScale).topLeft();

    const QSize pixels = animation.texture->size();
    const double cell = std::max(s_minParticleSize, std::sqrt(double(pixels.width()) * pixels.height() / s_maxParticles));
    const int columns = std::ceil(pixels.width() / cell);
    const int rows = std::ceil(pixels.height() / cell);

    // The shader works in logical pixels relative to the snapshot's top left corner.
    QMatrix4x4 mvp = viewport.projectionMatrix();
    mvp.translate(std::round(w->x() * scale), std::round(w->y() * scale));
    mvp *= data.toMatrix(scale);
    mvp.scale(scale, scale);
    mvp.translate(offset.x(), offset.y());

    ShaderBinder binder(m_shader.get());
    m_shader->setUniform(GLShader::Mat4Uniform::ModelViewProjectionMatrix, mvp);
    m_shader->setUniform(GLShader::Mat4Uniform::TextureMatrix, animation.texture->matrix(NormalizedCoordinates));
    m_shader->setUniform("rectSize", QVector2D(pixels.width(), pixels.height()) / animation.textureScale);
    m_shader->setUniform("cellSize", float(cell / animation.textureScale));
    m_shader->setUniform("columns", columns);
    m_shader->setUniform("time", float(animation.timeLine.value()) * s_shaderDuration);
    m_shader->setUniform("spread", s_spread);
    m_shader->setUniform("sweep", m_sweep);
    m_shader->setUniform("opacity", float(data.opacity()));
    m_shader->setColorspaceUniforms(ColorDescription::sRGB, renderTarget.colorDescription(), RenderingIntent::Perceptual);

    // Not clipped to deviceRegion: the whole screen is repainted and the dust leaves the window.
    glEnable(GL_BLEND);
    glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
    animation.texture->bind();
    glDrawArrays(GL_TRIANGLES, 0, columns * rows * 6);
    animation.texture->unbind();
    glDisable(GL_BLEND);
    return true;
}

void ThanosSnapEffect::postPaintScreen()
{
    if (!m_animations.empty()) {
        std::erase_if(m_animations, [](const auto &entry) {
            return entry.second.timeLine.done();
        });
        effects->addRepaintFull();
    }
    effects->postPaintScreen();
}

bool ThanosSnapEffect::isActive() const
{
    return !m_animations.empty();
}

KWIN_EFFECT_FACTORY_SUPPORTED_ENABLED(ThanosSnapEffect,
                                      "metadata.json",
                                      return ThanosSnapEffect::supported();,
                                      return false;)

} // namespace KWin

#include "thanossnap.moc"
