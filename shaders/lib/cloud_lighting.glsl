#ifndef ATR_CLOUD_LIGHTING
#define ATR_CLOUD_LIGHTING
#include "/lib/weather.glsl"

#ifdef CLOUD_LIGHTING
#ifdef IS_IRIS
#include "/lib/atmosphere.glsl"

const float cloudDrawDistance = 1500.0;

bool cloudLayerAvailable() {
#ifdef STORM_CLOUDS
    return hasSkylight && cloudHeight > -1024.0 && cloudHeight < 4096.0;
#else
    return false;
#endif
}

float directDaylight(vec3 sun) {
	return smoothstep(0.07, 0.26, sun.y);
}

float cloudCell(vec2 position) {
	// Repeat the grid so hourly timer rollover does not change the cloud cover.
	vec2 cell = mod(position, 50.0);
	return fract(cell.x * 0.1031 + cell.y * 0.11369 + cell.x * cell.y * 0.13787);
}

float cloudNoise(vec2 position) {
	vec2 cell = floor(position);
	vec2 offset = fract(position);
	vec2 blend = offset * offset * (3.0 - 2.0 * offset);
	return mix(mix(cloudCell(cell), cloudCell(cell + vec2(1.0, 0.0)), blend.x),
	           mix(cloudCell(cell + vec2(0.0, 1.0)), cloudCell(cell + vec2(1.0)), blend.x), blend.y);
}

float cloudOpacity(vec2 worldXZ, float rain) {
	vec2 grid = vec2(dot(worldXZ, vec2(1.0, 0.5)), dot(worldXZ, vec2(-0.5, 1.0))) / 30.0;
	// Match the speed and direction of the rain band so its clouds travel with it.
	grid.x -= frameTimeCounter / 12.0;
	float density = cloudNoise(grid) * 0.74 + cloudNoise(grid * 2.0 + vec2(7.0, 13.0)) * 0.26;
	float cloudBase = mix(0.63, 0.40, rain);
	return smoothstep(cloudBase - 0.10, cloudBase + 0.13, density);
}

float cloudSunlight(vec3 worldPosition, vec3 sun) {
	vec2 projected = worldPosition.xz + sun.xz * ((cloudHeight - worldPosition.y) / max(sun.y, 0.07));
	return 1.0 - cloudOpacity(projected, atrRainAt(projected)) * 0.94;
}

vec4 visibleCloudLayer(vec3 origin, vec3 ray, float rayLength, vec3 sun, float daylight) {
	if (abs(ray.y) < 0.001) return vec4(0.0);
	float hit = (cloudHeight - origin.y) / ray.y;
	if (hit <= 0.0 || hit >= min(rayLength, cloudDrawDistance)) return vec4(0.0);

	vec2 point = origin.xz + ray.xz * hit;
	float rain = atrRainAt(point);
	float opacity = cloudOpacity(point, rain);
	vec3 cloud = mix(vec3(0.075, 0.089, 0.116), vec3(0.86, 0.89, 0.93), daylight);
	float shade = opacity * 0.36 + rain * 0.64;
	cloud *= mix(vec3(1.0), vec3(0.40, 0.46, 0.53), shade);
	float rim = pow(max(dot(ray, sun), 0.0), 6.0) * daylight * (1.0 - opacity);
	cloud += vec3(0.25, 0.18, 0.10) * rim;
#ifdef POST_STORM_CLEARING
	cloud *= mix(vec3(1.0), vec3(1.08, 1.02, 0.89), daylight * atrPostClearingAt(point) * 0.55);
#endif
	float horizonFade = 1.0 - smoothstep(750.0, cloudDrawDistance, hit);
	return vec4(cloud, opacity * horizonFade * 0.97);
}
#endif
#endif

vec3 atrCloudedSky(vec3 sky, vec3 origin, vec3 direction) {
#if defined(CLOUD_LIGHTING) && defined(IS_IRIS)
    if (cloudLayerAvailable()) {
        vec4 clouds = visibleCloudLayer(origin, direction, cloudDrawDistance,
                                       atrSunDirection(), weatherDaylight());
        return mix(sky, clouds.rgb, clouds.a);
    }
#endif
    return sky;
}
#endif
