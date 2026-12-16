#ifndef ATR_WEATHER
#define ATR_WEATHER
#include "/lib/settings.glsl"

uniform float rainStrength;
uniform float wetness;
uniform float thunderStrength;
uniform float frameTimeCounter;
uniform float atrRainClimate;
uniform float atrLightningFlash;
uniform float atrBiomeHumidity;
uniform float atrBiomeTemperature;
uniform int worldTime;
uniform bool hasSkylight;
uniform vec3 cameraPosition;
uniform ivec3 cameraPositionInt;
uniform vec3 cameraPositionFract;
uniform vec3 fogColor;
uniform vec3 skyColor;
uniform vec3 sunPosition;
uniform mat4 gbufferModelViewInverse;

float atrHash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float atrNoise(vec2 p) {
    vec2 c = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(atrHash(c), atrHash(c + vec2(1.0, 0.0)), f.x),
               mix(atrHash(c + vec2(0.0, 1.0)), atrHash(c + 1.0), f.x), f.y);
}

float atrClimate() {
    // Iris exposes the camera biome, not a per-fragment biome. The CPU uniform
    // blends transitions over four seconds so crossing a border does not pop.
    return hasSkylight ? clamp(atrRainClimate, 0.0, 1.0) : 0.0;
}

float atrRain() { return clamp(rainStrength, 0.0, 1.0) * atrClimate(); }
float atrWetness() { return clamp(wetness, 0.0, 1.0) * atrClimate(); }

float atrHumidity() {
    return clamp(atrBiomeHumidity, 0.0, 1.0);
}

float atrColdAir() {
    return 1.0 - smoothstep(0.15, 0.85, atrBiomeTemperature);
}

float atrBiomeMistScale() {
#ifdef BIOME_WEATHER
    return mix(0.75, 1.45, atrHumidity());
#else
    return 1.0;
#endif
}

float atrBiomeDryPower() {
#ifdef BIOME_WEATHER
    // Remap the existing weather history; no per-block water state is stored.
    return mix(1.20, 0.72, atrHumidity()) * mix(1.05, 0.90, atrColdAir());
#else
    return 1.0;
#endif
}

float atrLingeringMist() {
#ifdef BIOME_WEATHER
    return mix(0.08, 0.23, atrHumidity());
#else
    return 0.11;
#endif
}

vec3 atrBiomeFogTint() {
#ifdef BIOME_WEATHER
    vec3 humid = mix(vec3(1.0), vec3(0.975, 1.012, 1.006), atrHumidity());
    return humid * mix(vec3(1.0), vec3(0.965, 0.992, 1.035), atrColdAir());
#else
    return vec3(1.0);
#endif
}

float atrClearing() {
    return clamp((wetness - rainStrength) * 2.0, 0.0, 1.0) * atrClimate();
}
float atrLightning() {
    return clamp(atrLightningFlash, 0.0, 1.0) * LIGHTNING_RESPONSE * atrClimate();
}
vec3 atrSunDirection() {
    vec3 direction = mat3(gbufferModelViewInverse) * sunPosition;
    return direction / max(length(direction), 0.0001);
}
float atrThunder() {
#ifdef THUNDER_ATMOSPHERE
    return clamp(thunderStrength, 0.0, 1.0) * atrClimate();
#else
    return 0.0;
#endif
}
float atrDaylight() {
    return smoothstep(-0.22, 0.22, sin(float(worldTime) * 6.2831853 / 24000.0));
}

float atrGust() {
#ifdef WIND_GUSTS
    return 1.0 + 0.24 * cos(frameTimeCounter * 0.17)
               + 0.12 * cos(frameTimeCounter * 0.43);
#else
    return 1.0;
#endif
}

vec2 atrWind() { return vec2(0.19, -0.09) * RAIN_WIND * atrGust(); }

vec2 atrWindTravel() {
    // Integrate the gust speed; multiplying time by a changing speed would jump.
    float t = frameTimeCounter;
#ifdef WIND_GUSTS
    t += (0.24 / 0.17) * sin(t * 0.17) + (0.12 / 0.43) * sin(t * 0.43);
#endif
    return vec2(0.19, -0.09) * RAIN_WIND * t;
}

vec3 atrFoliageOffset(vec3 worldPos, int material, float topVertex) {
#ifdef FOLIAGE_WIND
    if (material == 107 || material == 108 || material == 110 || material == 111) {
        float anchor = material == 108 ? topVertex : 0.45;
        // Shared displacement at the seam between two-block plant halves.
        if (material == 110) anchor = topVertex * 0.5;
        if (material == 111) anchor = 0.5 + topVertex * 0.5;
        float wave = sin(dot(worldPos.xz, vec2(0.63, 0.41)) + frameTimeCounter * 1.9);
        return vec3(atrWind().x, 0.0, atrWind().y) * wave * anchor * atrRain() * 0.42;
    }
#endif
    return vec3(0.0);
}
#ifdef STORM_FRONTS
float atrStormPhase(vec2 worldXZ) {
	float along = dot(worldXZ, vec2(1.0, 0.5));
	float across = dot(worldXZ, vec2(-0.5, 1.0));
	float bend = 0.075 * sin(6.2831853 * fract(across / 600.0));
	bend += 0.027 * sin(6.2831853 * fract(across / 200.0 + 0.19));
	// An integer number of passes fits in Iris's one-hour timer cycle.
	return fract(along / 300.0 - fract(frameTimeCounter / 120.0) + bend + 0.28);
}

float atrStormBand(float phase) {
	return smoothstep(0.13, 0.29, phase) * (1.0 - smoothstep(0.52, 0.66, phase));
}
#endif


float atrRainAt(vec2 worldXZ) {
#ifdef STORM_FRONTS
    return atrRain() * atrStormBand(atrStormPhase(worldXZ));
#else
    return atrRain();
#endif
}

float atrWetnessAt(vec2 worldXZ) {
#ifdef STORM_FRONTS
    float phase = atrStormPhase(worldXZ);
    float wake = 1.0 - smoothstep(0.12, 0.46, fract(0.31 - phase));
    return atrWetness() * max(atrStormBand(phase), wake);
#else
    return atrWetness();
#endif
}

float weatherDaylight() {
    return smoothstep(-0.04, 0.25, atrSunDirection().y);
}

#ifdef POST_STORM_CLEARING
float atrPostClearingAt(vec2 worldXZ) {
    float wet = atrWetnessAt(worldXZ);
    float clearing = 1.0 - smoothstep(0.02, 0.40, atrRainAt(worldXZ));
    return clearing * wet * smoothstep(0.08, 0.80, wet);
}

vec3 warmClearingSky(vec3 sky, float up) {
    float horizon = 1.0 - smoothstep(0.02, 0.65, abs(up));
    return mix(sky, vec3(1.0, 0.87, 0.67), mix(0.10, 0.32, horizon));
}
#endif

#endif
