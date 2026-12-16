#ifndef ATR_CAVE_LIGHTING
#define ATR_CAVE_LIGHTING
#ifdef CAVE_LIGHTING
const int caveLavaMaterial = 113;

float caveShelter(float sky) {
	return 1.0 - smoothstep(0.09, 0.62, sky);
}

float caveEffectStrength() {
	if (isEyeInWater != 0) return 0.0;
#ifdef IS_IRIS
	if (!hasSkylight) return 0.0;
#endif
	return localLightingStrength();
}

vec3 caveTerrainLight(vec3 shaded, vec3 albedo, vec3 normal, vec3 worldPos, vec2 levels) {
	float sheltered = caveShelter(levels.y) * caveEffectStrength();
	if (sheltered <= 0.0) return shaded;

	// Placed lights and lava already propagate through the block lightmap.
	float lit = smoothstep(0.05, 0.78, levels.x);
	vec3 tint = mix(vec3(0.86, 0.94, 1.02), vec3(1.13, 1.01, 0.81), lit);
	shaded *= mix(vec3(1.0), tint, sheltered);
	float bounce = lit * levels.x * (1.0 - max(normal.y, 0.0));
	shaded += albedo * vec3(0.10, 0.046, 0.016) * bounce * sheltered;

	float held = heldLightStrength();
	if (held > 0.0) {
		vec3 toLight = heldLightOrigin(weatherWorldPosition(vec3(0.0))) - worldPos;
		float distanceToLight = length(toLight);
		float facing = max(dot(normal, toLight / max(distanceToLight, 0.05)), 0.0);
		float spill = heldLightFalloff(distanceToLight, held) * (0.25 + 0.75 * facing);
		shaded += albedo * vec3(0.68, 0.45, 0.23) * spill * sheltered * (1.0 - lit * 0.72);
	}
	return shaded;
}

vec3 caveLavaGlow(vec3 shaded, vec3 albedo, float sky) {
	float sheltered = caveShelter(sky) * caveEffectStrength();
	vec3 emissive = albedo * vec3(1.16, 0.98, 0.82);
	return mix(shaded, max(shaded, emissive), sheltered * 0.65);
}

vec3 dustCellRandom(vec3 cell) {
	vec3 value = fract(mod(cell, 100.0) * vec3(0.1031, 0.1030, 0.0973));
	value += dot(value, value.yxz + 33.33);
	return fract((value.xxy + value.yxx) * value.zyx);
}

float caveDust(vec3 origin, vec3 ray, float rayLength, vec3 lightOrigin, float held, float ambient) {
	const float cellSize = 1.5;
	const float nearDistance = 1.0;
	float farDistance = min(rayLength, 9.0);
	vec3 drift = 0.22 * sin(frameTimeCounter * vec3(0.31415927, 0.20943951, 0.17453293));
	vec3 start = (origin - drift) / cellSize;
	vec3 entry = start + ray * (nearDistance / cellSize);
	vec3 cell = floor(entry);
	vec3 forward = step(vec3(0.0), ray);
	vec3 cellStep = forward * 2.0 - 1.0;
	vec3 stepLength = cellSize / max(abs(ray), vec3(0.0001));
	vec3 next = mix(fract(entry), 1.0 - fract(entry), forward) * stepLength + nearDistance;
	next = mix(vec3(10000.0), next, greaterThan(abs(ray), vec3(0.0001)));
	float dust = 0.0;

	// Walk the cells intersected by the visible ray. Each cell contains one drifting mote.
	for (int i = 0; i < 13; ++i) {
		vec3 random = dustCellRandom(cell);
		vec3 offset = (cell + 0.16 + random * 0.68 - start) * cellSize;
		float along = dot(offset, ray);
		if (along > nearDistance && along < farDistance) {
			float radius = 0.016 + random.z * 0.015 + along * 0.001;
			float radial = length(offset - ray * along);
			if (radial < radius) {
				float light = max(ambient, heldLightFalloff(length(origin + offset - lightOrigin), held));
				float edge = 1.0 - smoothstep(radius * 0.28, radius, radial);
				float fade = smoothstep(nearDistance, 1.8, along) * (1.0 - smoothstep(6.0, 9.0, along));
				dust = max(dust, edge * fade * light);
			}
		}
		float nextBoundary = min(next.x, min(next.y, next.z));
		if (nextBoundary >= farDistance) break;
		vec3 axis = step(next, vec3(nextBoundary));
		cell += cellStep * axis;
		next += stepLength * axis;
	}
	return dust;
}

vec3 caveAtmosphere(vec3 scene, vec3 origin, vec3 ray, float rayLength, float cave,
                    float blockLight, float surfaceLight, float entranceLight) {
	float held = heldLightStrength();
	float lamplight = blockLight * blockLight;
	float distantLight = surfaceLight * surfaceLight * 0.75;
	float localHaze = max(max(lamplight, distantLight), held * 0.45);
	float distantHaze = 1.0 - exp(-max(rayLength - 2.0, 0.0) * 0.035);
	float haze = distantHaze * cave * (localHaze * 0.20 + entranceLight * 0.25);
	vec3 mistColor = mix(vec3(0.45, 0.30, 0.17), vec3(0.58, 0.66, 0.71), entranceLight);
	scene = mix(scene, mistColor, haze);

	float nearbySurface = 1.0 - smoothstep(4.0, 14.0, rayLength);
	float ambient = max(lamplight * 0.45, max(distantLight * 0.4, entranceLight * 0.36) * nearbySurface);
	if (CAVE_DUST_AMOUNT > 0.0 && rayLength > 1.0 && max(held, ambient) > 0.05) {
		float dust = caveDust(origin, ray, rayLength, heldLightOrigin(origin), held, ambient);
		vec3 dustColor = mix(vec3(1.0, 0.74, 0.46), vec3(0.82, 0.90, 1.0), entranceLight);
		scene += dustColor * (dust * cave * CAVE_DUST_AMOUNT);
	}
	return scene;
}
#endif
#endif
