#ifndef ATR_UNDERWATER_LIGHTING
#define ATR_UNDERWATER_LIGHTING
#ifdef UNDERWATER_LIGHTING
const int waterSurfaceMaterial = 109;

vec3 underwaterHeldLight(vec3 albedo, vec3 normal, vec3 worldPos, vec2 levels) {
	float held = heldLightStrength();
	if (isEyeInWater != 1 || held <= 0.0) return vec3(0.0);
	vec3 toLight = heldLightOrigin(weatherWorldPosition(vec3(0.0))) - worldPos;
	float distanceToLight = length(toLight);
	float facing = max(dot(normal, toLight / max(distanceToLight, 0.05)), 0.0);
	float reach = heldLightFalloff(distanceToLight * 1.35, held) * (0.20 + 0.80 * facing);
	vec3 warmLight = vec3(0.87, 0.59, 0.32);
	return albedo * warmLight * reach * (1.0 - max(levels.x, levels.y) * 0.72) * localLightingStrength();
}

float waterCaustics(vec3 position, vec3 normal, float sky, float waterColumn) {
	vec3 sun = atrSunDirection();
	float daylight = smoothstep(0.07, 0.30, sun.y) * smoothstep(0.32, 0.92, sky);
	if (daylight <= 0.0 || waterColumn >= 25.0) return 0.0;

	vec3 refracted = refract(-sun, vec3(0.0, 1.0, 0.0), 0.75);
	float facing = max(dot(normal, -refracted), 0.0);
	if (facing <= 0.0) return 0.0;
	// Project onto a fixed world plane so the pattern stays in place when the eye crosses the surface.
	vec2 point = (position.xz + refracted.xz * (position.y / max(-refracted.y, 0.27))) * 2.35;
	float phase = fract(frameTimeCounter / 12.0) * 6.2831853;
	point.x += 0.62 * sin(point.y * 1.18 + phase * 2.0);
	point.y += 0.71 * cos(point.x * 0.94 - phase);
	float waveA = sin(point.x + point.y * 0.41 + phase * 3.0);
	float waveB = sin(point.y - point.x * 0.58 - phase * 2.0);
	float waveC = sin(point.x * 0.73 + point.y * 1.38 + phase);
	float focus = 1.0 - smoothstep(0.04, 0.37, abs(waveA + waveB * 0.68 + waveC * 0.42));
	float clarity = exp(-0.15 * waterColumn) * (1.0 - smoothstep(13.0, 25.0, waterColumn));
	float clouds = 1.0 - atrRainAt(position.xz) * 0.75;
#if defined(CLOUD_LIGHTING) && defined(IS_IRIS)
	if (cloudLayerAvailable() && position.y < cloudHeight) {
		clouds *= mix(0.28, 1.0, cloudSunlight(position, sun));
	}
#endif
	return focus * daylight * facing * clarity * clouds * CAUSTIC_AMOUNT;
}

vec3 waterAtmosphere(vec3 scene, float distance, vec2 eyeLight, float daylight) {
	// Red light is absorbed sooner than green and blue along the underwater segment.
	float path = min(max(distance - 0.30, 0.0), 80.0);
	vec3 transmission = exp(-path * vec3(0.100, 0.045, 0.026));
	float skylight = eyeLight.y * mix(0.25, 1.0, daylight);
	vec3 waterColor = mix(vec3(0.017, 0.029, 0.033), vec3(0.055, 0.26, 0.30), skylight);
	waterColor += vec3(0.034, 0.020, 0.009) * eyeLight.x;
	vec3 submerged = scene * transmission + waterColor * (1.0 - transmission);
	return mix(scene, submerged, localLightingStrength());
}
#endif
#endif
