#version 140
// SPDX-License-Identifier: GPL-2.0-or-later
// The motion of advanced/snap.vert without a vertex shader: particles share a few velocities,
// and every pixel checks, for each velocity, whether a particle moving that way is on it now.
#include "colormanagement.glsl"

uniform sampler2D sampler;
uniform int textureWidth;
uniform int textureHeight;
uniform float animationProgress;
uniform float scale;
// The side the dust starts from: -1 left or top, 1 right or bottom, 0 neither. Two floats because a script can only set numbers.
uniform float sweepX;
uniform float sweepY;

in vec2 texcoord0;
out vec4 fragColor;

const int velocities = 16;
const float cellSize = 2.0; // device pixels
const float spread = 2.0;
const float duration = 1.7;

uint hash(uint n)
{
    n = n * 747796405u + 2891336453u;
    n = ((n >> ((n >> 28u) + 4u)) ^ n) * 277803737u;
    return (n >> 22u) ^ n;
}

float random(uint n)
{
    return float(hash(n)) / 4294967295.0;
}

// Integral of Telegram's 0.2 s start ramp.
float ramp(float r)
{
    return r <= 0.0 ? 0.0 : r < 0.2 ? r * r / 0.4 : r - 0.1;
}

// Where uv (0 .. 1, y down) is in the sweep: 0 starts first, 1 last.
float sweepPosition(vec2 uv)
{
    vec2 sweep = vec2(sweepX, sweepY);
    return dot(abs(sweep) * 0.5 - sweep * (uv - 0.5), vec2(1.0)) / dot(abs(sweep), vec2(1.0));
}

// How long the particle at uv (0 .. 1) has been moving.
float movingTime(vec2 uv)
{
    float start = 0.1 - 0.6 * sweepPosition(uv);
    return ramp(start + animationProgress * duration) - ramp(start);
}

void main()
{
    vec2 size = vec2(textureWidth, textureHeight);
    // The texture is upside down.
    vec2 pixel = vec2(texcoord0.x, 1.0 - texcoord0.y) * size;

    vec4 color = vec4(0.0);
    for (int i = 0; i < velocities; ++i) {
        float angle = (float(i) + random(uint(i))) / float(velocities) * 6.2831853;
        vec2 velocity = vec2(cos(angle), sin(angle)) * mix(26.0, 52.0, random(uint(i + velocities)));

        // Where a particle with this velocity came from. Its start time depends on that too, so iterate.
        vec2 source = pixel;
        for (int j = 0; j < 3; ++j) {
            float tau = movingTime(source / size);
            source = pixel - scale * spread * (velocity * tau + 0.5 * vec2(0.0, -65.0) * tau * tau);
        }
        if (any(lessThan(source, vec2(0.0))) || any(greaterThanEqual(source, size))) {
            continue;
        }

        uvec2 cell = uvec2(source / cellSize);
        uint seed = hash(cell.x + cell.y * 16384u);
        if (int(seed % uint(velocities)) != i) {
            continue;
        }
        float life = mix(0.7, 1.5, random(seed)) / 1.15 - 1.2 * movingTime(source / size);
        float alpha = clamp(life / 0.55, 0.0, 1.0);
        color += (1.0 - color.a) * alpha * texture(sampler, vec2(source.x, size.y - source.y) / size);
    }

    // Dust can't leave the window, so let it fade out towards the edge once things are moving.
    vec2 edge = min(pixel, size - pixel) / (40.0 * scale);
    color *= mix(1.0, smoothstep(0.0, 1.0, min(edge.x, edge.y)), min(animationProgress * 4.0, 1.0));

    fragColor = nitsToDestinationEncoding(sourceEncodingToNitsInDestinationColorspace(color));
}
