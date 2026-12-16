#version 330 compatibility

#include "/lib/weather.glsl"
#include "/lib/local_lighting.glsl"
#include "/lib/cave_lighting.glsl"
#include "/lib/underwater_lighting.glsl"

uniform sampler2D lightmap;
uniform sampler2D gtexture;

uniform float alphaTestRef = 0.1;

in vec2 lmcoord;
in vec2 texcoord;
in vec4 glcolor;
flat in int vMaterial;

#ifdef UNDERWATER_LIGHTING
/* RENDERTARGETS: 0,4 */
/*
const int colortex4Format = R32F;
*/
const bool colortex4Clear = true;
const vec4 colortex4ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
layout(location = 1) out vec4 waterSurface;
#else
/* RENDERTARGETS: 0 */
#endif
layout(location = 0) out vec4 color;

void main() {
	color = texture(gtexture, texcoord) * glcolor;
#ifdef CAVE_LIGHTING
	vec3 albedo = color.rgb;
#endif
	color *= texture(lightmap, lmcoord);
	if (color.a < alphaTestRef) {
		discard;
	}
#ifdef CAVE_LIGHTING
	if (vMaterial == caveLavaMaterial) {
		color.rgb = caveLavaGlow(color.rgb, albedo, lightLevels(lmcoord).y);
	}
#endif
#ifdef UNDERWATER_LIGHTING
	// Non-water fragments preserve the surface depth through the per-target blend rule.
	waterSurface = vMaterial == waterSurfaceMaterial ? vec4(gl_FragCoord.z, 0.0, 0.0, 1.0) : vec4(0.0);
#endif
}
