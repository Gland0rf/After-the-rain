#version 330 compatibility

/* RENDERTARGETS: 0 */

#define RAIN_CLOUD_TINT // Cooler, darker clouds in the rain

#include "/lib/weather.glsl"

uniform sampler2D gtexture;
uniform float alphaTestRef = 0.1;

in vec3 vViewPosition;
in vec2 texcoord;
in vec4 glcolor;
layout(location = 0) out vec4 color;

void main() {
	color = texture(gtexture, texcoord) * glcolor;
	if (color.a < alphaTestRef) discard;
	Weather localWeather = weatherAt(weatherWorldPosition(vViewPosition).xz);
#ifdef RAIN_CLOUD_TINT
	float rain = smoothstep(0.02, 0.85, localWeather.rain);
	float luminance = dot(color.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 stormColor = luminance * vec3(0.68, 0.73, 0.81);
	color.rgb = mix(color.rgb, stormColor, rain * 0.58);
#endif
#ifdef POST_STORM_CLEARING
	float clearing = postStormStrength(localWeather) * weatherDaylight();
	color.rgb = mix(color.rgb, color.rgb * vec3(1.08, 1.02, 0.89), clearing * 0.55);
#endif
}
