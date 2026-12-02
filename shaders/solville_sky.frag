#version 460 core

#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform float uDayProgress;
uniform float uTime;
uniform float uRain;

out vec4 fragColor;

float hash21(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

void main() {
  vec2 res = max(uResolution, vec2(1.0));
  vec2 fragCoord = FlutterFragCoord().xy;
  vec2 uv = fragCoord / res;
  float minDim = min(res.x, res.y);

  float p = clamp(uDayProgress, 0.0, 1.0);
  float rain = clamp(uRain, 0.0, 1.0);

  // 4-phase sky palette: Dawn -> Mediterranean Midday -> Golden Sunset -> Indigo Twilight
  vec3 topMorning = vec3(0.18, 0.67, 0.96);
  vec3 midMorning = vec3(0.47, 0.84, 0.98);
  vec3 horMorning = vec3(1.00, 0.89, 0.72);

  vec3 topNoon = vec3(0.12, 0.57, 0.92);
  vec3 midNoon = vec3(0.40, 0.80, 0.98);
  vec3 horNoon = vec3(0.89, 0.97, 1.00);

  vec3 topSunset = vec3(0.24, 0.31, 0.68);
  vec3 midSunset = vec3(0.98, 0.56, 0.41);
  vec3 horSunset = vec3(1.00, 0.84, 0.52);

  vec3 topNight = vec3(0.07, 0.11, 0.31);
  vec3 midNight = vec3(0.17, 0.25, 0.55);
  vec3 horNight = vec3(0.42, 0.46, 0.74);

  vec3 cTop;
  vec3 cMid;
  vec3 cHor;

  if (p < 0.25) {
    float t = smoothstep(0.0, 0.25, p);
    cTop = mix(topMorning, topNoon, t);
    cMid = mix(midMorning, midNoon, t);
    cHor = mix(horMorning, horNoon, t);
  } else if (p < 0.60) {
    float t = smoothstep(0.25, 0.60, p);
    cTop = mix(topNoon, topSunset, t * 0.18);
    cMid = mix(midNoon, midSunset, t * 0.15);
    cHor = mix(horNoon, vec3(1.0, 0.95, 0.85), t);
  } else if (p < 0.82) {
    float t = smoothstep(0.60, 0.82, p);
    vec3 noonTailTop = mix(topNoon, topSunset, 0.18);
    vec3 noonTailMid = mix(midNoon, midSunset, 0.15);
    vec3 noonTailHor = vec3(1.0, 0.95, 0.85);
    cTop = mix(noonTailTop, topSunset, t);
    cMid = mix(noonTailMid, midSunset, t);
    cHor = mix(noonTailHor, horSunset, t);
  } else {
    float t = smoothstep(0.82, 1.0, p);
    cTop = mix(topSunset, topNight, t);
    cMid = mix(midSunset, midNight, t);
    cHor = mix(horSunset, horNight, t);
  }

  // Softly blend toward cozy misty slate during gentle rain
  vec3 rainTop = vec3(0.30, 0.41, 0.48);
  vec3 rainMid = vec3(0.46, 0.56, 0.62);
  vec3 rainHor = vec3(0.72, 0.79, 0.83);
  cTop = mix(cTop, rainTop, rain * 0.84);
  cMid = mix(cMid, rainMid, rain * 0.84);
  cHor = mix(cHor, rainHor, rain * 0.84);

  // Smooth vertical Rayleigh sky gradient
  float yMid = smoothstep(0.0, 0.56, uv.y);
  float yLow = smoothstep(0.50, 1.0, uv.y);
  vec3 sky = mix(cTop, cMid, yMid);
  sky = mix(sky, cHor, yLow);

  // Sun arc coordinates shared with AtmospherePainter & solville_atmosphere.frag
  float sunArc = clamp(p / 0.82, 0.0, 1.0);
  float sunArcOff = (sunArc - 0.35) * 1.35;
  vec2 sunPx = vec2(
    res.x * mix(0.18, 0.82, sunArc),
    res.y * (0.14 + 0.18 * (sunArcOff * sunArcOff))
  );

  // Horizon aerial perspective & directional solar warmth around sun azimuth
  float sunVis = (1.0 - smoothstep(0.70, 0.81, p)) * (1.0 - rain * 0.85);
  float goldenPeak = smoothstep(0.50, 0.70, p) * (1.0 - smoothstep(0.76, 0.90, p));
  float dawnPeak = (1.0 - smoothstep(0.0, 0.22, p));
  float azDx = (uv.x - sunPx.x / res.x) * 2.2;
  float azimuth = exp(-(azDx * azDx));
  float horizonBand = smoothstep(0.38, 0.95, uv.y) * (1.0 - smoothstep(0.95, 1.08, uv.y));
  vec3 scatterCol = mix(vec3(1.0, 0.93, 0.78), vec3(1.0, 0.68, 0.42), max(goldenPeak, dawnPeak * 0.7));
  sky += scatterCol * azimuth * horizonBand * (0.12 + 0.22 * max(goldenPeak, dawnPeak * 0.6)) * sunVis;

  // High-altitude procedural cirrus wisps (fast 3-term analytic sin/cos)
  if (uv.y > 0.03 && uv.y < 0.72) {
    float cx = uv.x * (res.x / res.y) * 2.4 + uTime * 0.014;
    float cy = uv.y * 7.2;
    float w1 = sin(cx * 2.3 + sin(cy * 1.6 + cx * 0.6) * 0.85);
    float w2 = cos(cx * 4.1 - cy * 2.2 + 1.1);
    float w3 = sin(cx * 6.7 + cy * 3.1 - uTime * 0.03);
    float wispRaw = 0.5 + 0.28 * w1 + 0.14 * w2 + 0.08 * w3;
    float wispMask = smoothstep(0.56, 0.86, wispRaw) * (1.0 - smoothstep(0.42, 0.72, uv.y)) * smoothstep(0.03, 0.16, uv.y);
    vec3 cirrusCol = mix(vec3(0.96, 0.99, 1.0), vec3(1.0, 0.82, 0.64), goldenPeak);
    cirrusCol = mix(cirrusCol, vec3(0.54, 0.62, 0.82), smoothstep(0.75, 0.95, p) * 0.75);
    cirrusCol = mix(cirrusCol, vec3(0.76, 0.82, 0.86), rain * 0.75);
    float cirrusStrength = mix(0.22, 0.30, goldenPeak) * (1.0 - smoothstep(0.78, 0.95, p) * 0.55);
    sky = mix(sky, cirrusCol, wispMask * cirrusStrength);
  }

  // Arcing sunlit Mediterranean Sun with subtle atmospheric god-rays
  if (sunVis > 0.005) {
    vec2 dSun = (fragCoord - sunPx) / minDim;
    float dist = length(dSun);

    // Wide warm Mie corona glow + compact glowing solar disc
    float coronaWide = exp(-dist * 3.0) * 0.30;
    float coronaInner = exp(-dist * 11.5) * 0.54;
    float disc = 1.0 - smoothstep(0.030, 0.038, dist);

    // Sun-tracked subtle rays around disc (gated within dist < 0.50)
    float rayGlow = 0.0;
    if (dist < 0.50) {
      float angle = atan(dSun.y, dSun.x);
      float rays = 0.5 + 0.5 * sin(angle * 8.0 + uTime * 0.22);
      float rays2 = 0.5 + 0.5 * cos(angle * 5.0 - uTime * 0.16);
      rayGlow = (rays * 0.6 + rays2 * 0.4) * exp(-dist * 4.2) * 0.17 * (1.0 - smoothstep(0.38, 0.50, dist));
    }

    vec3 sunColor = mix(vec3(1.0, 0.97, 0.80), vec3(1.0, 0.72, 0.38), smoothstep(0.55, 0.80, p));
    sky += sunColor * (coronaWide + rayGlow) * sunVis;
    sky = mix(sky, vec3(1.0, 0.98, 0.90), clamp((coronaInner + disc) * sunVis, 0.0, 1.0));
  }

  // Soft twinkling dusk stars (single crisp 20.0 grid) & crescent moon
  float starVis = smoothstep(0.70, 0.92, p) * (1.0 - rain * 0.95);
  if (starVis > 0.01 && uv.y < 0.70) {
    vec2 starGrid = (fragCoord / minDim) * 20.0;
    vec2 cellId = floor(starGrid);
    vec2 cellUv = fract(starGrid) - 0.5;
    float rnd = hash21(cellId);
    if (rnd > 0.82) {
      vec2 offset = vec2(hash21(cellId + 1.3), hash21(cellId + 7.1)) - 0.5;
      float dStar = length(cellUv - offset * 0.55);
      float twinkle = 0.55 + 0.45 * sin(uTime * (1.8 + rnd * 2.5) + rnd * 20.0);
      float starMask = smoothstep(0.10, 0.015, dStar) * (1.0 - smoothstep(0.42, 0.68, uv.y));
      vec3 starCol = mix(vec3(0.88, 0.93, 1.0), vec3(1.0, 0.96, 0.84), step(0.88, rnd));
      sky += starCol * starMask * twinkle * starVis * (0.65 + 0.25 * step(0.90, rnd));
    }
  }

  float moonVis = smoothstep(0.80, 0.94, p) * (1.0 - rain * 0.95);
  if (moonVis > 0.01) {
    vec2 moonPx = vec2(res.x * 0.78, res.y * 0.18);
    vec2 dMoon = (fragCoord - moonPx) / minDim;
    float mDist = length(dMoon);
    float mDisc = 1.0 - smoothstep(0.028, 0.034, mDist);
    float mCut = 1.0 - smoothstep(0.025, 0.032, length(dMoon - vec2(0.014, -0.008)));
    float crescent = clamp(mDisc - mCut, 0.0, 1.0);
    float mHalo = exp(-mDist * 8.0) * 0.30;
    sky += vec3(0.88, 0.93, 1.0) * (mHalo + crescent * 0.94) * moonVis;
  }

  // Soft distant atmospheric cloud-bank haze & aerial depth near horizon
  float waveA = sin(uv.x * 7.0 + uTime * 0.05) * 0.024;
  float waveB = cos(uv.x * 13.0 - uTime * 0.035) * 0.014;
  float hazeBand = smoothstep(0.60, 0.98, uv.y + waveA + waveB);
  vec3 hazeColor = mix(cHor, vec3(1.0, 0.98, 0.94), 0.38 * (1.0 - rain));
  hazeColor = mix(hazeColor, vec3(0.55, 0.62, 0.78), smoothstep(0.75, 0.96, p) * 0.55);
  sky = mix(sky, hazeColor, hazeBand * (0.44 + rain * 0.14));

  fragColor = vec4(clamp(sky, 0.0, 1.0), 1.0);
}
