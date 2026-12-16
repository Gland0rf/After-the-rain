#version 330 compatibility

#include "/lib/weather.glsl"

uniform int renderStage;
uniform float viewHeight;
uniform float viewWidth;
uniform mat4 gbufferProjectionInverse;
uniform vec3 fogColor;
uniform vec3 skyColor;

in vec4 glcolor;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 color;

void main() {
	// Iris defines MC_RENDER_STAGE_STARS for the star pass.
    if (renderStage == MC_RENDER_STAGE_STARS) {
        color = glcolor;
    } else {
        vec2 screenUV = gl_FragCoord.xy / vec2(viewWidth, viewHeight);
        vec4 ray = gbufferProjectionInverse * vec4(screenUV * 2.0 - 1.0, 1.0, 1.0);
        vec3 direction = normalize(ray.xyz / ray.w);
        float up = dot(direction, normalize(gbufferModelView[1].xyz));
        vec3 sky = weatherSkyGradient(fogColor, skyColor, up);
        Weather localWeather = weatherAt(weatherWorldPosition(vec3(0.0)).xz);
#ifdef STORM_FRONTS
        if (isEyeInWater == 0) {
            // Vanilla dims the entire sky during rain. Bring back some daylight in the gap.
            float opening = (rainStrength - localWeather.rain) * weatherDaylight();
            vec3 clearSky = weatherSkyGradient(vec3(0.74, 0.82, 0.89), vec3(0.38, 0.62, 0.94), up);
            sky = mix(sky, clearSky, opening * 0.68);
        }
#endif
#ifdef POST_STORM_CLEARING
        sky = mix(sky, warmClearingSky(sky, up), postStormStrength(localWeather) * weatherDaylight());
#endif
        color = vec4(sky, 1.0);
    }
}
