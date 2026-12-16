#version 330 compatibility
/* RENDERTARGETS: 0 */

#define RAIN_FOG // Mist in rain and after the storm
#define FOG_AMOUNT 0.78 // [0.00 0.25 0.50 0.78 1.00] More fog at higher values
#define RAIN_COLOR_GRADE // Light cool tint and desaturation only in rain
#define SUNBEAM_SAMPLES 8 // [0 4 8 12] Samples used to light the mist

#include "/lib/weather.glsl"
#include "/lib/cloud_lighting.glsl"
#include "/lib/local_lighting.glsl"
#include "/lib/cave_lighting.glsl"
#include "/lib/underwater_lighting.glsl"

uniform sampler2D colortex0;
uniform sampler2D depthtex0;
uniform mat4 gbufferProjectionInverse;
uniform vec3 fogColor;
uniform ivec2 eyeBrightnessSmooth;
#if defined(CAVE_LIGHTING) || defined(UNDERWATER_LIGHTING)
uniform sampler2D colortex2;
uniform sampler2D colortex3;
#endif
#ifdef UNDERWATER_LIGHTING
uniform sampler2D colortex4;
uniform sampler2D depthtex1;
#endif

in vec2 uv;
layout(location = 0) out vec4 outColor;

vec3 viewPosition(vec2 tex, float depth) {
	vec4 h = gbufferProjectionInverse * vec4(tex * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
	return h.xyz / h.w;
}

#ifdef UNDERWATER_LIGHTING
vec3 waterView(vec3 scene) {
	bool submerged = isEyeInWater == 1;
	float surfaceDepth = texture(colortex4, uv).r;
	if (!submerged && surfaceDepth <= 0.0) return scene;
	float sceneDepth = texture(depthtex0, uv).r;
	vec2 eyeLight = clamp(vec2(eyeBrightnessSmooth) / 240.0, 0.0, 1.0);

	if (CAUSTIC_AMOUNT > 0.0 && weatherDaylight() > 0.0) {
		float groundDepth = submerged ? sceneDepth : texture(depthtex1, uv).r;
		bool underwaterGround = submerged ? surfaceDepth <= 0.0 || groundDepth < surfaceDepth
		                                  : groundDepth > surfaceDepth && sceneDepth >= surfaceDepth - 0.000002;
		if (underwaterGround && groundDepth < 1.0) {
			vec3 ground = viewPosition(uv, groundDepth);
			vec4 terrain = texture(colortex3, uv);
			vec4 normalAndDepth = texture(colortex2, uv);
			if (terrain.a > 0.5 && matchesTerrainDepth(ground.z, normalAndDepth.a)) {
				float sky = unpackLightLevels(terrain.g).y;
				vec3 worldPos = weatherWorldPosition(ground);
				float waterColumn;
				if (submerged) {
					// With the surface out of view, use skylight loss and depth below the eye.
					float belowEye = weatherWorldPosition(vec3(0.0)).y - worldPos.y;
					waterColumn = max(belowEye, (1.0 - min(sky, eyeLight.y)) * 16.0);
				} else {
					vec3 waterSurface = weatherWorldPosition(viewPosition(uv, surfaceDepth));
					waterColumn = max(waterSurface.y - worldPos.y, length(waterSurface - worldPos) * 0.30);
				}
				vec3 normal = normalize(normalAndDepth.rgb * 2.0 - 1.0);
				float caustic = waterCaustics(worldPos, normal, sky, waterColumn) * localLightingStrength();
				scene *= vec3(1.0) + vec3(0.66, 0.74, 0.65) * caustic;
			}
		}
	}

	if (submerged) {
		float exitDepth = surfaceDepth > 0.0 ? min(sceneDepth, surfaceDepth) : sceneDepth;
		float waterPath = length(viewPosition(uv, min(exitDepth, 0.999999)));
		scene = waterAtmosphere(scene, waterPath, eyeLight, weatherDaylight());
	}
	return scene;
}
#endif

#if defined(STORM_FRONTS) && defined(RAIN_FOG)
float stormCurtain(vec3 origin, vec3 ray, float distanceToPixel) {
	const int steps = 8;
	float top = 192.0;
#if defined(CLOUD_LIGHTING) && defined(IS_IRIS)
	if (cloudLayerAvailable()) top = cloudHeight;
#endif
	float stepLength = max(0.0, min(distanceToPixel, 360.0) - 8.0) / float(steps);
	vec3 samplePoint = origin + ray * (8.0 + stepLength * 0.5);
	vec3 stepVector = ray * stepLength;
	float rainAlongRay = 0.0;
	for (int i = 0; i < steps; ++i) {
		float belowClouds = 1.0 - smoothstep(top - 26.0, top + 4.0, samplePoint.y);
		rainAlongRay += stormRainBand(stormPhase(samplePoint.xz)) * belowClouds;
		samplePoint += stepVector;
	}
	return 1.0 - exp(-rainAlongRay * stepLength * rainStrength * FOG_AMOUNT * 0.016);
}
#endif

#if defined(CLOUD_LIGHTING) && defined(IS_IRIS) && defined(RAIN_FOG) && SUNBEAM_SAMPLES > 0
float sunlightInMist(vec3 origin, vec3 ray, float distanceToPixel, vec3 sun) {
	float stepLength = max(0.0, min(distanceToPixel, 210.0) - 6.0) / float(SUNBEAM_SAMPLES);
	vec3 samplePoint = origin + ray * (6.0 + stepLength * 0.5);
	vec3 stepVector = ray * stepLength;
	float litMist = 0.0;
	for (int i = 0; i < SUNBEAM_SAMPLES; ++i) {
		float belowClouds = 1.0 - smoothstep(cloudHeight - 22.0, cloudHeight, samplePoint.y);
		float lowMist = 1.0 - smoothstep(8.0, 52.0, samplePoint.y - origin.y);
		if (belowClouds * lowMist > 0.0) {
			float transmission = cloudSunlight(samplePoint, sun);
			litMist += smoothstep(0.22, 0.92, transmission) * belowClouds * lowMist;
		}
		samplePoint += stepVector;
	}
	float towardSun = pow(max(dot(ray, sun), 0.0), 4.0);
	return (1.0 - exp(-litMist * stepLength * 0.009)) * mix(0.23, 1.0, towardSun);
}
#endif

void main() {
	vec4 source = texture(colortex0, uv);
	outColor = source;
#ifdef UNDERWATER_LIGHTING
	if (isEyeInWater == 0 || isEyeInWater == 1) outColor.rgb = waterView(source.rgb);
#endif
	if (isEyeInWater != 0) return;
	bool weatherActive = max(rainStrength, wetness) >= 0.002;
	float cave = 0.0;
#ifdef CAVE_LIGHTING
	vec2 eyeLight = clamp(vec2(eyeBrightnessSmooth) / 240.0, 0.0, 1.0);
	cave = caveShelter(eyeLight.y) * caveEffectStrength();
#endif
#if defined(CLOUD_LIGHTING) && defined(IS_IRIS)
	bool cloudsAvailable = cloudLayerAvailable();
	if (!weatherActive && !cloudsAvailable && cave <= 0.0) return;
#else
	if (!weatherActive && cave <= 0.0) return;
#endif

	float depth = texture(depthtex0, uv).r;
	vec3 position = viewPosition(uv, depth);
	float distanceToPixel = length(position);
	vec3 origin = weatherWorldPosition(vec3(0.0));
	vec3 ray = mat3(gbufferModelViewInverse) * (position / max(distanceToPixel, 0.0001));
	float daylight = weatherDaylight();
#if defined(CLOUD_LIGHTING) && defined(IS_IRIS)
	vec3 sun = worldSunDirection();
	if (cloudsAvailable) {
		float rayLength = depth < 1.0 ? distanceToPixel : cloudDrawDistance;
		vec4 cloud = visibleCloudLayer(origin, ray, rayLength, sun, daylight);
		outColor.rgb = mix(outColor.rgb, cloud.rgb, cloud.a);
	}
#endif

#ifdef CAVE_LIGHTING
	if (cave > 0.0 && depth < 1.0 && distanceToPixel > 1.0) {
		vec2 surfaceLight = eyeLight;
		vec4 terrain = texture(colortex3, uv);
		float terrainDepth = texture(colortex2, uv).a;
		// Light data belongs to opaque terrain and can be behind a mob or water.
		if (terrain.a > 0.5 && matchesTerrainDepth(position.z, terrainDepth)) {
			surfaceLight = unpackLightLevels(terrain.g);
		}
		float entranceLight = daylight * smoothstep(0.10, 0.84, surfaceLight.y);
		outColor.rgb = caveAtmosphere(outColor.rgb, origin, ray, distanceToPixel, cave,
		                            eyeLight.x, surfaceLight.x, entranceLight);
	}
#endif
	if (!weatherActive) return;

	vec3 weatherPosition = weatherWorldPosition(depth < 1.0 ? position : vec3(0.0));
	Weather localWeather = weatherAt(weatherPosition.xz);
	float rain = localWeather.rain;
	float openSky = smoothstep(80.0, 224.0, float(eyeBrightnessSmooth.y));

#ifdef RAIN_COLOR_GRADE
	float luminosity = dot(outColor.rgb, vec3(0.2126, 0.7152, 0.0722));
	outColor.rgb = mix(outColor.rgb, vec3(luminosity), rain * 0.12);
	outColor.rgb *= mix(vec3(1.0), vec3(0.98, 0.99, 1.01), rain * 0.55);
#ifdef STORM_FRONTS
	if (depth < 1.0) {
		float opening = (rainStrength - rain) * daylight * openSky;
		outColor.rgb *= mix(vec3(1.0), vec3(1.12, 1.09, 1.03), opening);
	}
#endif
#endif

#ifdef RAIN_FOG
	vec3 greyMist = mix(vec3(0.060, 0.073, 0.091), vec3(0.38, 0.42, 0.45), daylight);
#ifdef STORM_FRONTS
	if (rainStrength > 0.002 && FOG_AMOUNT > 0.0 && openSky > 0.0 && distanceToPixel > 8.0) {
		float curtain = stormCurtain(origin, ray, distanceToPixel);
		vec3 curtainColor = mix(fogColor, greyMist, 0.78);
		outColor.rgb = mix(outColor.rgb, curtainColor, curtain * openSky * 0.84);
	}
#else
	if (depth < 0.99998) {
		float intensity = clamp(rain * 0.95 + localWeather.wet * 0.14, 0.0, 1.0);
		// Exponential mist, mainly in the middle and far distance.
		float density = (0.009 + rain * 0.012) * FOG_AMOUNT;
		float fog = 1.0 - exp(-max(0.0, distanceToPixel - 8.0) * density);
		fog *= intensity;
		fog = clamp(fog, 0.0, 0.74);
		vec3 mistColor = mix(fogColor, greyMist, rain * 0.75);
#ifdef POST_STORM_CLEARING
		fog *= smoothstep(0.0, 0.30, rain);
#endif
		outColor.rgb = mix(outColor.rgb, mistColor, fog);
	}
#endif

#ifdef POST_STORM_CLEARING
	float clearing = postStormStrength(localWeather);
	if (depth < 0.99998 && clearing > 0.0) {
		// Use a low layer relative to the camera so the effect works at any terrain altitude.
		float height = dot(position, normalize(gbufferModelView[1].xyz));
		float lowLayer = 1.0 - smoothstep(1.0, 10.0, height);
		float distanceFade = 1.0 - exp(-max(0.0, distanceToPixel - 6.0) * 0.035);
		float opacity = 0.34 * clearing * FOG_AMOUNT * openSky * lowLayer * distanceFade;
		vec3 clearingMist = mix(fogColor, vec3(0.75, 0.72, 0.64), daylight * 0.55);
		outColor.rgb = mix(outColor.rgb, clearingMist, opacity);
	}
#endif

#if defined(CLOUD_LIGHTING) && defined(IS_IRIS) && SUNBEAM_SAMPLES > 0
	float sunlight = directDaylight(sun);
	if (cloudsAvailable && sunlight > 0.0 && FOG_AMOUNT > 0.0 && openSky > 0.0 && distanceToPixel > 6.0) {
		float haze = max(wetness, rainStrength * 0.55);
		float beamDistance = depth < 1.0 ? distanceToPixel : max(distanceToPixel, 210.0);
		float beams = sunlightInMist(origin, ray, beamDistance, sun) * sunlight * haze * openSky * FOG_AMOUNT;
		outColor.rgb += vec3(1.0, 0.75, 0.43) * (1.0 - clamp(outColor.rgb, 0.0, 1.0)) * (0.65 * beams);
	}
#endif
#endif
}
