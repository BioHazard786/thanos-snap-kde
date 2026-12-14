// SPDX-License-Identifier: GPL-2.0-or-later
#include "colormanagement.glsl"

uniform sampler2D sampler;
uniform float opacity;

in vec2 texcoord0;
in float alpha;

out vec4 fragColor;

void main()
{
    vec4 color = sourceEncodingToNitsInDestinationColorspace(texture(sampler, texcoord0));
    fragColor = nitsToDestinationEncoding(color * (alpha * opacity));
}
