#version 330 compatibility
/* RENDERTARGETS: 0 */
#include "/lib/precipitation.glsl"
uniform sampler2D lightmap;
uniform sampler2D gtexture;
uniform float alphaTestRef;
in vec2 lmcoord;
in vec2 texcoord;
in vec4 glcolor;
in float precipitationDistance;
in vec3 precipitationWorldPos;
layout(location = 0) out vec4 color;
void main() {
    vec4 texel = texture(gtexture, texcoord);
    vec4 lighting = texture(lightmap, lmcoord);
    color = texel * glcolor * lighting;
    if (color.a < alphaTestRef) discard;
    color = atrPrecipitation(texel, glcolor, lighting, texcoord, precipitationDistance, lmcoord, vec3(1.0, 0.02, 0.90));
#if defined(STORM_FRONTS) && RAIN_SHADER_DEBUG == 0
    if (biome_precipitation == 1 && atrRain() > 0.015) {
        float band = atrStormBand(atrStormPhase(precipitationWorldPos.xz));
        if (band < 0.01) discard;
        color.a *= band;
    }
#endif
}
