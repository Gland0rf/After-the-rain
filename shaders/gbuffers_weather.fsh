#version 330 compatibility

#include "/lib/weather.glsl"

uniform sampler2D lightmap;
uniform sampler2D gtexture;

uniform float alphaTestRef = 0.1;

in vec2 lmcoord;
in vec2 texcoord;
in vec4 glcolor;
in vec3 vViewPosition;

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 color;

void main() {
	color = texture(gtexture, texcoord) * glcolor;
	color *= texture(lightmap, lmcoord);
	if (color.a < alphaTestRef) {
		discard;
	}
#ifdef STORM_FRONTS
	float band = stormRainBand(stormPhase(weatherWorldPosition(vViewPosition).xz));
	if (band < 0.01) discard;
	color.a *= band;
#endif
}
