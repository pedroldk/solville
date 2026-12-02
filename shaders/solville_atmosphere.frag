#version 460 core

#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform float uDayProgress;
uniform float uTime;
uniform float uRain;

out vec4 fragColor;

float hash21(vec2 p) {
  p = fract(p * vec2(127.1, 311.7));
  p += dot(p, p + 34.5);
  return fract(p.x * p.y);
}

void main() {
  vec2 res = max(uResolution, vec2(1.0));
  vec2 fragCoord = FlutterFragCoord().xy;
  vec2 uv = fragCoord / res;
  float aspect = res.x / res.y;

  float p = clamp(uDayProgress, 0.0, 1.0);
  float rain = clamp(uRain, 0.0, 1.0);

  // Sun-tracked volumetric god-rays synced to uDayProgress sun arc
  float sunArc = clamp(p / 0.82, 0.0, 1.0);
  float arcOff = (sunArc - 0.35) * 1.35;
  vec2 sunUV = vec2(
    mix(0.18, 0.82, sunArc),
    0.14 + 0.18 * (arcOff * arcOff)
  );
  vec2 fromSun = uv - sunUV;
  vec2 fromSunAspect = vec2(fromSun.x * aspect, fromSun.y);
  float sunDist = length(fromSunAspect);

  float sunStrength = (1.0 - smoothstep(0.74, 0.90, p)) * (1.0 - rain * 0.90);
  float goldenPeak = smoothstep(0.52, 0.72, p) * (1.0 - smoothstep(0.78, 0.92, p));

  vec3 rayColor = vec3(0.0);
  float rayAlpha = 0.0;
  if (sunStrength > 0.005 && fromSun.y > -0.15) {
    if (sunDist < 1.35 && sunDist > 0.02) {
      float sunAngle = atan(fromSunAspect.y, fromSunAspect.x);
      float s1 = 0.5 + 0.5 * sin(sunAngle * 9.0 + uTime * 0.18);
      float shaft1 = s1 * s1 * s1;
      float s2 = 0.5 + 0.5 * cos(sunAngle * 15.0 - uTime * 0.11 + 1.2);
      float s2sq = s2 * s2;
      float shaft2 = s2sq * s2sq;
      float downMask = smoothstep(-0.15, 0.25, fromSun.y);
      float distFade = exp(-sunDist * 1.15) * smoothstep(0.03, 0.18, sunDist) * (1.0 - smoothstep(1.10, 1.35, sunDist));
      float rayMask = (shaft1 * 0.62 + shaft2 * 0.38) * downMask * distFade;
      rayColor = mix(vec3(1.0, 0.96, 0.82), vec3(1.0, 0.76, 0.42), goldenPeak);
      rayAlpha = rayMask * sunStrength * (0.105 + 0.075 * goldenPeak);
    }
  }

  // Golden hour warm wash, twilight indigo grading, and cozy rainy mist veil
  float twilightFactor = smoothstep(0.72, 0.98, p) * (1.0 - rain * 0.35);
  vec3 tintRgb = vec3(0.0);
  float tintAlpha = 0.0;

  if (goldenPeak > 0.005) {
    float shimmer = 0.90 + 0.10 * sin(uTime * 0.9 + uv.x * 5.0);
    float directionalWarm = 0.75 + 0.25 * (1.0 - clamp(sunDist * 0.7, 0.0, 1.0));
    float gAlpha = goldenPeak * 0.095 * shimmer * directionalWarm * (1.0 - rain * 0.7);
    tintRgb += vec3(1.0, 0.74, 0.38) * gAlpha;
    tintAlpha += gAlpha;
  }

  if (twilightFactor > 0.005) {
    float nAlpha = twilightFactor * 0.18;
    tintRgb += vec3(0.11, 0.16, 0.42) * nAlpha;
    tintAlpha += nAlpha;

    // Subtle warm dusk firefly bokeh motes drifting across the lower meadow
    if (rain < 0.4 && uv.y > 0.32) {
      vec2 grid = vec2(uv.x * aspect, uv.y) * 9.5;
      vec2 cid = floor(grid);
      vec2 cuv = fract(grid) - 0.5;
      float rnd = hash21(cid);
      if (rnd > 0.80) {
        vec2 drift = vec2(
          sin(uTime * (0.8 + rnd) + rnd * 12.0),
          cos(uTime * (0.7 + rnd * 0.5) + rnd * 7.0)
        ) * 0.22;
        float d = length(cuv - drift);
        float pulse = 0.45 + 0.55 * sin(uTime * (2.4 + rnd * 2.0) + rnd * 20.0);
        float t = max(0.0, 1.0 - d * 2.8);
        float glow = (t * t) * pulse * twilightFactor * (1.0 - rain) * 0.11;
        tintRgb += vec3(1.0, 0.88, 0.42) * glow;
        tintAlpha += glow;
      }
    }
  }

  if (rain > 0.005) {
    float mistGrad = mix(0.07, 0.18, smoothstep(0.18, 1.0, uv.y));
    float rAlpha = rain * mistGrad;
    tintRgb += vec3(0.38, 0.50, 0.60) * rAlpha;
    tintAlpha += rAlpha;
  }

  // Ultra-subtle storybook framing vignette (kept very gentle to preserve bright cozy feel)
  vec2 centered = uv - 0.5;
  float edgeDist = dot(centered, centered);
  float vignette = smoothstep(0.24, 0.68, edgeDist) * (0.09 + twilightFactor * 0.09 + rain * 0.05);
  vec3 vignetteColor = mix(vec3(0.26, 0.18, 0.12), vec3(0.08, 0.10, 0.28), twilightFactor);

  vec3 finalRgb = rayColor * rayAlpha + tintRgb + vignetteColor * vignette;
  float finalAlpha = clamp(rayAlpha + tintAlpha + vignette, 0.0, 0.44);

  // Flutter FragmentShader expects premultiplied alpha output
  fragColor = vec4(clamp(finalRgb, 0.0, finalAlpha), finalAlpha);
}
