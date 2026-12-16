#version 330 compatibility
#include "/lib/exposure.glsl"
#include "/lib/drips.glsl"
#include "/lib/atmosphere.glsl"
#include "/lib/cloud_lighting.glsl"
#include "/lib/local_lighting.glsl"
#include "/lib/cave_lighting.glsl"
#include "/lib/underwater_lighting.glsl"
/* RENDERTARGETS: 0 */


uniform sampler2D colortex0;
uniform sampler2D depthtex0;
uniform sampler2D colortex2;
#if defined(CAVE_LIGHTING) || defined(UNDERWATER_LIGHTING)
uniform sampler2D colortex6;
#endif
#ifdef UNDERWATER_LIGHTING
uniform sampler2D colortex4;
uniform sampler2D depthtex1;
#endif
uniform mat4 gbufferProjectionInverse;

uniform int biome_precipitation;
uniform ivec2 eyeBrightnessSmooth;

in vec2 uv;
layout(location = 0) out vec4 outColor;

vec3 viewPosition(vec2 tex, float depth) {
	vec4 h = gbufferProjectionInverse * vec4(tex * 2.0 - 1.0,
                                                depth * 2.0 - 1.0, 1.0);
    return h.xyz / max(abs(h.w), 0.00001) * sign(h.w);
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
			vec4 terrain = texture(colortex6, uv);
			vec4 normalAndDepth = texture(colortex2, uv);
			if (terrain.g > 0.5 && matchesTerrainDepth(ground.z, normalAndDepth.a)) {
				float sky = unpackLightLevels(terrain.r).y;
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

float hashRain(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Sparse world-space streaks. The same raindrop stays in place when the camera
// rotates, falls with time and tilts in the wind. This is not a flat screen filter.
float rainStreak(vec3 p, float scale, float seed) {
    vec2 breeze = atrWind();
    vec2 columns = (p.xz - breeze * p.y * 0.48 +
                    atrWindTravel() * 6.0) * scale + seed * vec2(7.13, 13.71);
    vec2 cell = floor(columns);
    vec2 cellRandom = vec2(hashRain(cell + vec2(3.1, 9.7)),
                                hashRain(cell + vec2(17.3, 4.5)));
    vec2 local = fract(columns) - (0.15 + cellRandom * 0.70);

    // A slight footprint allowance keeps thin drops from aliasing in the distance.
    float pixelSize = min(0.11, length(fwidth(columns)) * 0.38);
    float width = 0.014 + cellRandom.x * 0.022;
    float core = 1.0 - smoothstep(width + pixelSize,
                                  width * 2.8 + pixelSize, abs(local.x));
    float fringe = 1.0 - smoothstep(width * 2.6 + pixelSize,
                                    width * 5.0 + pixelSize, abs(local.x));
    float alive = step(0.60 - RAIN_DENSITY * 0.20,
                       hashRain(cell + vec2(29.7, 7.3)));
    float speed = 8.0 + cellRandom.x * 4.0;
    float phase = fract(p.y * (0.53 + cellRandom.y * 0.13) +
                     frameTimeCounter * speed + cellRandom.y);
    float head = smoothstep(0.02, 0.11, phase) *
                 (1.0 - smoothstep(0.22, 0.44, phase));
    float tail = smoothstep(0.00, 0.04, phase) *
                 (1.0 - smoothstep(0.44, 0.72, phase));
    return (core * head + fringe * tail * 0.35) * alive;
}

void main() {
	vec4 source = texture(colortex0, uv);
    outColor = source;
#if WEATHER_DEBUG > 0
    return;
#endif
#ifdef UNDERWATER_LIGHTING
    if (isEyeInWater == 0 || isEyeInWater == 1) outColor.rgb = waterView(source.rgb);
#endif
    if (isEyeInWater != 0) return;
    float cave = 0.0;
#ifdef CAVE_LIGHTING
    vec2 eyeLight = clamp(vec2(eyeBrightnessSmooth) / 240.0, 0.0, 1.0);
    cave = caveShelter(eyeLight.y) * caveEffectStrength();
#endif
    bool weatherActive = max(max(atrRain(), atrWetness()), atrLightning()) >= 0.003;
#if defined(CLOUD_LIGHTING) && defined(IS_IRIS)
    bool cloudsAvailable = cloudLayerAvailable();
    if (!weatherActive && !cloudsAvailable && cave <= 0.0) return;
#else
    if (!weatherActive && cave <= 0.0) return;
#endif

    float day = smoothstep(-0.22, 0.22,
                sin(float(worldTime) * 6.2831853 / 24000.0));
    float depth = texture(depthtex0, uv).r;
    float sceneDistance = 10000.0;
    float surfaceViewDepth = 0.0;
    vec3 origin = weatherWorldPosition(vec3(0.0));
    vec3 worldAtSurface = origin;
    if (depth < 0.99998) {
        vec3 surfaceVS = viewPosition(uv, depth);
        sceneDistance = length(surfaceVS);
        surfaceViewDepth = -surfaceVS.z;
        worldAtSurface = weatherWorldPosition(surfaceVS);
    }

#if defined(CAVE_LIGHTING) || (defined(CLOUD_LIGHTING) && defined(IS_IRIS))
    vec3 ray = normalize(mat3(gbufferModelViewInverse) * viewPosition(uv, 0.70));
#endif
#if defined(CLOUD_LIGHTING) && defined(IS_IRIS)
    if (cloudsAvailable) {
        vec4 cloud = visibleCloudLayer(origin, ray, sceneDistance, atrSunDirection(), weatherDaylight());
        outColor.rgb = mix(outColor.rgb, cloud.rgb, cloud.a);
    }
#endif
#ifdef CAVE_LIGHTING
    if (cave > 0.0 && depth < 0.99998 && sceneDistance > 1.0) {
        vec2 surfaceLight = eyeLight;
        vec4 terrain = texture(colortex6, uv);
        if (terrain.g > 0.5 && matchesTerrainDepth(-surfaceViewDepth, texture(colortex2, uv).a))
            surfaceLight = unpackLightLevels(terrain.r);
        float entrance = weatherDaylight() * smoothstep(0.10, 0.84, surfaceLight.y);
        outColor.rgb = caveAtmosphere(outColor.rgb, origin, ray, sceneDistance, cave,
                                     eyeLight.x, surfaceLight.x, entrance);
    }
#endif
    if (!weatherActive) return;
    float rain = atrRainAt(worldAtSurface.xz);
    float groundWet = atrWetnessAt(worldAtSurface.xz);

#if ROOF_DRIPS > 0 && defined(RAIN_SHELTER)
    vec3 dripRay = normalize(mat3(gbufferModelViewInverse) * viewPosition(uv, 0.70));
    float drips = atrRoofDrips(dripRay, sceneDistance);
    vec3 dripColor = mix(vec3(0.17, 0.19, 0.22), vec3(0.42, 0.44, 0.46), day);
    outColor.rgb = mix(outColor.rgb, dripColor, drips * 0.28);
    if (depth < 0.99998) {
        vec4 groundNormal = texture(colortex2, uv);
        if (abs(surfaceViewDepth - groundNormal.a) < 0.10 + surfaceViewDepth * 0.002) {
            float splash = atrDripSplash(worldAtSurface, normalize(groundNormal.rgb * 2.0 - 1.0));
            outColor.rgb += vec3(0.055, 0.065, 0.075) * splash;
        }
    }
#endif

#ifdef RAIN_COLOR_GRADE
	float greyscale = dot(outColor.rgb, vec3(0.2126, 0.7152, 0.0722));
    outColor.rgb = mix(outColor.rgb, vec3(greyscale), rain * 0.115);
    outColor.rgb *= mix(vec3(1.0), vec3(0.978, 0.983, 0.987), rain);
    // Darken evenly, retaining Minecraft colors and the glow from local lights.
    outColor.rgb *= 1.0 - rain * 0.032;
#endif

#ifdef CLEARING_SKY
    float warmSun = smoothstep(0.0, 0.15, atrSunDirection().y);
    float outdoor = smoothstep(0.25, 0.85, float(eyeBrightnessSmooth.y) / 240.0);
    outColor.rgb *= mix(vec3(1.0), vec3(1.035, 1.009, 0.987),
                        atrClearing() * warmSun * day * outdoor);
#endif

#ifdef RAIN_FOG
	if (depth < 0.99998) {
        // Integrate world-height density along the sight line. Climbing changes
        // the view through the mist, rather than moving the mist with the eye.
        float startHeight = clamp((cameraPosition.y - MIST_HEIGHT) / 24.0, -8.0, 8.0);
        float endHeight = clamp((worldAtSurface.y - MIST_HEIGHT) / 24.0, -8.0, 8.0);
        float heightDelta = endHeight - startHeight;
        float lowLying = abs(heightDelta) < 0.001 ? exp(-startHeight) :
                         (exp(-startHeight) - exp(-endHeight)) / heightDelta;
        float skyAccess = smoothstep(0.10, 0.65, float(eyeBrightnessSmooth.y) / 240.0);
        float density = (0.006 + rain * 0.014) * FOG_AMOUNT *
                        (0.35 + min(lowLying, 2.5) * 0.65) *
                        (1.0 + atrThunder() * 0.45) * skyAccess * atrBiomeMistScale();
        float fog = 1.0 - exp(-max(0.0, sceneDistance - 5.0) * density);
        fog *= clamp(rain + groundWet * atrLingeringMist(), 0.0, 1.0);
        fog = min(fog, 0.76);
        vec3 stormFog = mix(vec3(0.056, 0.068, 0.084),
                            vec3(0.37, 0.405, 0.418), day);
        vec3 mistColor = mix(fogColor, stormFog, rain * 0.79);
        mistColor *= atrBiomeFogTint();
        mistColor += vec3(0.16, 0.19, 0.25) * atrLightning();
        outColor.rgb = mix(outColor.rgb, mistColor, fog);
#ifdef POST_STORM_CLEARING
        float wake = atrPostClearingAt(worldAtSurface.xz);
        float lowMist = 1.0 - smoothstep(1.0, 10.0, worldAtSurface.y - origin.y);
        float distanceFade = 1.0 - exp(-max(0.0, sceneDistance - 6.0) * 0.035);
        vec3 warmMist = mix(fogColor, vec3(0.75, 0.72, 0.64), weatherDaylight() * 0.55);
        outColor.rgb = mix(outColor.rgb, warmMist, 0.34 * wake * lowMist * distanceFade * FOG_AMOUNT * skyAccess);
#endif
    }
#endif

#ifdef DISTANT_RAIN
    vec3 curtainDirection = normalize(mat3(gbufferModelViewInverse) * viewPosition(uv, 0.70));
    vec4 curtain = atrRainCurtain(curtainDirection, sceneDistance,
                                 float(eyeBrightnessSmooth.y) / 240.0);
    outColor.rgb = mix(outColor.rgb, curtain.rgb, curtain.a);
#endif

#if RAIN_DETAIL > 0
    // This is gated by the viewer's skylight: avoid drawing false rain in caves.
    // Snowy biomes keep the vanilla snow shader instead of receiving rain streaks.
    float skyAccess = smoothstep(0.30, 0.78,
                                  float(eyeBrightnessSmooth.y) / 240.0);
    skyAccess = atrExposure(cameraPosition, float(eyeBrightnessSmooth.y) / 240.0);
    float rainVisibility = smoothstep(0.08, 0.85, atrRainAt(cameraPosition.xz)) * skyAccess;
    if (rainVisibility > 0.002 && biome_precipitation == 1) {
        vec3 dirVS = normalize(viewPosition(uv, 0.70));
        vec3 dirWS = normalize(mat3(gbufferModelViewInverse) * dirVS);
        float droplets = 0.0;

        if (sceneDistance > 3.9)
            droplets += rainStreak(cameraPosition + dirWS * 3.8, 2.3, 1.0) * 0.28;
        if (sceneDistance > 8.5)
            droplets += rainStreak(cameraPosition + dirWS * 8.4, 3.0, 2.0) * 0.18;
#if RAIN_DETAIL >= 2
        if (sceneDistance > 16.5)
            droplets += rainStreak(cameraPosition + dirWS * 16.4, 4.0, 3.0) * 0.12;
#endif
#if RAIN_DETAIL >= 3
        if (sceneDistance > 29.5)
            droplets += rainStreak(cameraPosition + dirWS * 29.4, 5.2, 4.0) * 0.08;
#endif
        float opacity = clamp(droplets * rainVisibility *
                             RAIN_STREAK_BRIGHTNESS, 0.0, 0.22);
        vec3 rainTint = mix(vec3(0.30, 0.31, 0.33),
                            vec3(0.54, 0.55, 0.56), day);
        vec3 streakColor = rainTint * (0.92 + droplets * 0.20);
        outColor.rgb = mix(outColor.rgb, streakColor, opacity);
    }
#endif
}
