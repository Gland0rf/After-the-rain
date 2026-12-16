#ifndef ATR_LOCAL_LIGHTING
#define ATR_LOCAL_LIGHTING
uniform int isEyeInWater;
uniform int heldBlockLightValue;
uniform int heldBlockLightValue2;
uniform float nightVision;
uniform float blindness;
#ifdef IS_IRIS
uniform float darknessFactor;
uniform vec3 relativeEyePosition;
#endif

vec2 lightLevels(vec2 lightUV) {
	// The texture matrix maps the 16 light levels to the texel centers of the lightmap.
	return clamp((lightUV * 32.0 - 1.0) / 30.0, 0.0, 1.0);
}

float packLightLevels(vec2 levels) {
	vec2 light = round(levels * 15.0);
	return (light.x + light.y * 16.0) / 255.0;
}

vec2 unpackLightLevels(float data) {
	float light = round(data * 255.0);
	return vec2(mod(light, 16.0), floor(light / 16.0)) / 15.0;
}

bool matchesTerrainDepth(float viewZ, float encodedDepth) {
	return abs(-viewZ - encodedDepth) < 0.20 + abs(viewZ) * 0.018;
}

float localLightingStrength() {
	float impairment = max(nightVision, blindness);
#ifdef IS_IRIS
	impairment = max(impairment, darknessFactor);
#endif
	return 1.0 - clamp(impairment, 0.0, 1.0);
}

float heldLightStrength() {
	return clamp(float(max(heldBlockLightValue, heldBlockLightValue2)) / 15.0, 0.0, 1.0);
}

vec3 heldLightOrigin(vec3 origin) {
#ifdef IS_IRIS
	origin -= relativeEyePosition;
#endif
	return origin - vec3(0.0, 0.42, 0.0);
}

float heldLightFalloff(float distanceToLight, float light) {
	float reach = 2.5 + light * 7.5;
	return light * (1.0 - smoothstep(0.75, reach, distanceToLight)) /
	       (1.0 + distanceToLight * distanceToLight * 0.12);
}

vec3 weatherWorldPosition(vec3 viewPosition) {
    return cameraPosition + (gbufferModelViewInverse * vec4(viewPosition, 1.0)).xyz;
}
#endif
