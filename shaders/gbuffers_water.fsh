#version 330 compatibility
#include "/lib/exposure.glsl"
#include "/lib/sky.glsl"
#include "/lib/ripples.glsl"
#include "/lib/materials.glsl"
#include "/lib/shore.glsl"
#include "/lib/local_lighting.glsl"
#include "/lib/cave_lighting.glsl"
#include "/lib/underwater_lighting.glsl"

uniform sampler2D lightmap;
uniform sampler2D gtexture;
#ifdef SHORE_DETAIL
uniform sampler2D depthtex1;
uniform mat4 gbufferProjectionInverse;
#endif

uniform float alphaTestRef = 0.1;

in vec2 lmcoord;
in vec2 texcoord;
in vec4 glcolor;
in vec3 waterWorldPos;
in vec3 waterCameraRelative;
in vec3 waterWorldNormal;
flat in int waterMaterial;

#ifdef UNDERWATER_LIGHTING
/* RENDERTARGETS: 0,4 */
/*
const int colortex4Format = R32F;
*/
const bool colortex4Clear = true;
const vec4 colortex4ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
layout(location = 1) out vec4 outWaterDepth;
#else
/* RENDERTARGETS: 0 */
#endif
layout(location = 0) out vec4 color;

void main() {
	color = texture(gtexture, texcoord) * glcolor;
#ifdef CAVE_LIGHTING
    vec3 albedo = color.rgb;
#endif
    vec4 localLighting = texture(lightmap, lmcoord);
    color *= localLighting;
    float glassRunoff = 0.0;
    if (waterMaterial == 112 && atrRainAt(waterWorldPos.xz) > 0.002) {
        float exposed = atrExposureRelative(waterCameraRelative + waterWorldNormal * 0.06, lmcoord.y);
        glassRunoff = atrRunoff(waterWorldPos, waterWorldNormal) * exposed * atrRainAt(waterWorldPos.xz);
        color.rgb = mix(color.rgb, color.rgb * 0.82 + vec3(0.12, 0.14, 0.17), glassRunoff * 0.55);
        color.a = clamp(color.a + glassRunoff * 0.06, 0.0, 1.0);
    }
    // Clear glass has zero-alpha texels. Allow a faint water film there while
    // retaining the usual alpha test everywhere outside an active trail.
    if (color.a < alphaTestRef && glassRunoff < 0.01) discard;
#ifdef UNDERWATER_LIGHTING
    // The alpha-based blend leaves this target alone for glass and other translucent blocks.
    outWaterDepth = waterMaterial == waterSurfaceMaterial ? vec4(gl_FragCoord.z, 0.0, 0.0, 1.0) : vec4(0.0);
#endif
#ifdef CAVE_LIGHTING
    if (waterMaterial == caveLavaMaterial)
        color.rgb = caveLavaGlow(color.rgb, albedo, lightLevels(lmcoord).y);
#endif
    if (waterMaterial == 109 || waterMaterial == 112)
        color.rgb += vec3(0.075, 0.085, 0.11) * atrLightning() *
                     atrExposureRelative(waterCameraRelative, lmcoord.y);
#ifdef WATER_RIPPLES
    // Only mapped water top faces: glass, ice and lava keep vanilla shading.
    float rain = atrRainAt(waterWorldPos.xz);
    if (waterMaterial == 109 && waterWorldNormal.y > 0.8 && rain > 0.002) {
        float exposed = atrExposureRelative(waterCameraRelative, lmcoord.y);
        float amount = rain * exposed;
        if (amount > 0.002) {
            vec3 ripple = atrRipple(waterWorldPos.xz);
            vec2 breeze = atrWind();
            float wave = cos(dot(waterWorldPos.xz, vec2(1.7, 0.9)) - frameTimeCounter * 2.3);
            vec3 n = normalize(waterWorldNormal + vec3(ripple.x, 0.0, ripple.y) * 0.045 * amount +
                               vec3(breeze.x, 0.0, breeze.y) * wave * 0.13 * amount);
            vec3 viewDirection = normalize(waterWorldPos - cameraPosition);
            float fresnel = pow(1.0 - clamp(dot(n, -viewDirection), 0.0, 1.0), 5.0);
            vec3 direction = reflect(viewDirection, n);
            vec3 reflected = atrCloudedSky(atrSky(direction, waterWorldPos), waterWorldPos, direction);
            color.rgb = mix(color.rgb, reflected, amount * (0.06 + fresnel * 0.30) * REFLECTION_INTENSITY);
            color.rgb += ripple.z * amount * vec3(0.018, 0.022, 0.024);
        }
    }
#endif
#ifdef SHORE_DETAIL
    if (waterMaterial == 109 && waterWorldNormal.y > 0.8 && atrWetnessAt(waterWorldPos.xz) > 0.003) {
        vec2 screenUV = gl_FragCoord.xy / vec2(textureSize(depthtex1, 0));
        float opaqueDepth = texture(depthtex1, screenUV).r;
        // The opaque depth copy precedes this water pass. Reject foreground
        // geometry; sky behind the water represents deep water with no foam.
        if (opaqueDepth > gl_FragCoord.z) {
            float thickness = 32.0;
            if (opaqueDepth < 0.999999) {
                vec4 opaqueVS = gbufferProjectionInverse * vec4(screenUV * 2.0 - 1.0, opaqueDepth * 2.0 - 1.0, 1.0);
                vec3 opaqueRelative = mat3(gbufferModelViewInverse) *
                                      (opaqueVS.xyz / max(abs(opaqueVS.w), 0.00001));
                thickness = max(0.0, waterCameraRelative.y - opaqueRelative.y);
            }
            float exposed = atrExposureRelative(waterCameraRelative, lmcoord.y);
            color = atrShoreWater(color, thickness, waterWorldPos.xz, exposed, localLighting.rgb);
        }
    }
#endif
}
