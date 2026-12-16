// SPDX-License-Identifier: GPL-2.0-or-later
// Motion from Telegram Android's thanos_vertex.glsl, rewritten as a function of time
// so no per-particle state has to be kept between frames.

uniform mat4 modelViewProjectionMatrix;
uniform mat4 textureMatrix;
uniform vec2 rectSize; // snapshot size, logical px
uniform float cellSize; // particle size, logical px
uniform int columns;
uniform float time; // 0 .. 1.7
uniform float spread;
uniform vec2 sweep; // the side the dust starts from: -1 left or top, 1 right or bottom, 0 neither

out vec2 texcoord0;
out float alpha;

float random(uint n)
{
    n = n * 747796405u + 2891336453u;
    n = ((n >> ((n >> 28u) + 4u)) ^ n) * 277803737u;
    return float((n >> 22u) ^ n) / 4294967295.0;
}

// Integral of Telegram's 0.2 s start ramp.
float ramp(float r)
{
    return r <= 0.0 ? 0.0 : r < 0.2 ? r * r / 0.4 : r - 0.1;
}

// Where uv (0 .. 1, y down) is in the sweep: 0 starts first, 1 last.
float sweepPosition(vec2 uv)
{
    return dot(abs(sweep) * 0.5 - sweep * (uv - 0.5), vec2(1.0)) / dot(abs(sweep), vec2(1.0));
}

void main()
{
    const vec2 corners[6] = vec2[6](vec2(0.0, 0.0), vec2(1.0, 0.0), vec2(0.0, 1.0),
                                    vec2(0.0, 1.0), vec2(1.0, 0.0), vec2(1.0, 1.0));
    int particle = gl_VertexID / 6;
    vec2 cell = vec2(particle % columns, particle / columns);
    vec2 point = min((cell + corners[gl_VertexID % 6]) * cellSize, rectSize);

    // How long this particle has been moving.
    float start = 0.1 - 0.6 * sweepPosition(cell * cellSize / rectSize);
    float tau = ramp(start + time) - ramp(start);

    uint seed = uint(particle) * 3u;
    float angle = random(seed) * 6.2831853;
    vec2 velocity = vec2(cos(angle), sin(angle)) * mix(26.0, 52.0, random(seed + 1u));
    // Telegram also adds a small sideways push in the first 0.35 s; left out.
    vec2 position = point + spread * (velocity * tau + 0.5 * vec2(0.0, -65.0) * tau * tau);

    float life = mix(0.7, 1.5, random(seed + 2u)) / 1.15 - 1.2 * tau;
    alpha = clamp(life / 0.55, 0.0, 1.0);

    texcoord0 = (textureMatrix * vec4(point / rectSize, 0.0, 1.0)).xy;
    gl_Position = modelViewProjectionMatrix * vec4(position, 0.0, 1.0);
}
