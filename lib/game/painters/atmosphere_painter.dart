import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart' show Color, Offset, Rect, Size;

import '../../domain/iso/iso_projection.dart';
import '../../domain/models/game_state.dart';
import '../../domain/models/grid_pos.dart';
import '../../domain/models/tile_state.dart';

/// Renders Solville's custom GLSL sky dome, arcing sun/moon, multi-layer
/// parallax clouds, additive evening lantern/window light pools, volumetric
/// sunbeams, and subtle day/twilight color grading.
class AtmospherePainter {
  ui.FragmentProgram? _skyProgram;
  ui.FragmentShader? _skyShader;
  ui.FragmentProgram? _atmoProgram;
  ui.FragmentShader? _atmoShader;
  bool _shadersAttempted = false;

  final ui.Paint _shaderPaint = ui.Paint();
  final ui.Paint _fallbackSkyPaint = ui.Paint();
  final ui.Paint _cloudLitPaint = ui.Paint();
  final ui.Paint _cloudMidPaint = ui.Paint();
  final ui.Paint _cloudShadePaint = ui.Paint();
  final ui.Paint _cloudRimPaint = ui.Paint();
  final ui.Paint _cloudShadowPaint = ui.Paint()
    ..color = const Color(0x0E1A3B5C);
  final ui.Paint _archipelagoPaint = ui.Paint();
  final ui.Paint _birdStrokePaint = ui.Paint()
    ..style = ui.PaintingStyle.stroke
    ..strokeCap = ui.StrokeCap.round;
  final ui.Paint _lightPoolPaint = ui.Paint()..blendMode = ui.BlendMode.plus;
  final ui.Paint _beamPaint = ui.Paint();
  final ui.Paint _fxPaint = ui.Paint();
  final ui.Paint _cirrusPaint = ui.Paint();
  final ui.Paint _rainMistPaint = ui.Paint();
  final ui.Paint _rainbowPaint = ui.Paint()
    ..style = ui.PaintingStyle.stroke
    ..strokeCap = ui.StrokeCap.round;
  final ui.Paint _breezePetalPaint = ui.Paint();
  final ui.Paint _breezeSeedPaint = ui.Paint()..strokeCap = ui.StrokeCap.round;
  final ui.Paint _fireflyPaint = ui.Paint()..blendMode = ui.BlendMode.plus;
  final ui.Path _beamPath = ui.Path();
  final ui.Path _moonPath = ui.Path();
  final ui.Path _isletPath = ui.Path();
  final ui.Path _birdPath = ui.Path();

  double _cachedSkyW = -1;
  double _cachedSkyH = -1;
  int _cachedSkyStep = -1;
  WeatherType? _cachedSkyWeather;
  double _cachedMistH = -1;
  double _cachedRainbowW = -1;
  double _cachedRainbowH = -1;

  ui.Shader? _warmPoolShader;
  ui.Shader? _firePoolShader;
  ui.Shader? _sunCoronaShader;
  ui.Shader? _horizonWarmShader;
  ui.Shader? _goldenHorizonShader;
  ui.Shader? _rainMistShader;
  ui.Shader? _rainbowShader;

  Future<void> loadShaders() async {
    if (_shadersAttempted) return;
    _shadersAttempted = true;
    try {
      _skyProgram = await ui.FragmentProgram.fromAsset(
        'shaders/solville_sky.frag',
      );
      _skyShader = _skyProgram!.fragmentShader();
    } catch (_) {
      _skyProgram = null;
      _skyShader = null;
    }
    try {
      _atmoProgram = await ui.FragmentProgram.fromAsset(
        'shaders/solville_atmosphere.frag',
      );
      _atmoShader = _atmoProgram!.fragmentShader();
    } catch (_) {
      _atmoProgram = null;
      _atmoShader = null;
    }
  }

  void _ensureCachedOriginShaders() {
    _warmPoolShader ??= ui.Gradient.radial(
      Offset.zero,
      72.0,
      const <Color>[
        Color(0x58FFE082),
        Color(0x28FFB300),
        Color(0x00FF8F00),
      ],
      const <double>[0.0, 0.45, 1.0],
    );
    _firePoolShader ??= ui.Gradient.radial(
      Offset.zero,
      58.0,
      const <Color>[
        Color(0x55FF8A65),
        Color(0x24FF7043),
        Color(0x00D84315),
      ],
      const <double>[0.0, 0.48, 1.0],
    );
    _sunCoronaShader ??= ui.Gradient.radial(
      Offset.zero,
      110.0,
      const <Color>[
        Color(0xEEFFFDE7),
        Color(0x66FFE082),
        Color(0x18FFCA28),
        Color(0x00FFCA28),
      ],
      const <double>[0.0, 0.22, 0.56, 1.0],
    );
    _horizonWarmShader ??= ui.Gradient.radial(
      Offset.zero,
      240.0,
      const <Color>[
        Color(0x40FFECA8),
        Color(0x1CFFCC80),
        Color(0x00FFCC80),
      ],
      const <double>[0.0, 0.52, 1.0],
    );
    _goldenHorizonShader ??= ui.Gradient.radial(
      Offset.zero,
      280.0,
      const <Color>[
        Color(0x58FFB74D),
        Color(0x28FF8A65),
        Color(0x00FF8A65),
      ],
      const <double>[0.0, 0.48, 1.0],
    );
  }

  void drawSkyDome(
    ui.Canvas canvas,
    Size size,
    double dayProgress,
    WeatherType weather,
    double animTime,
  ) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;

    final shader = _skyShader;
    if (shader != null) {
      shader.setFloat(0, w);
      shader.setFloat(1, h);
      shader.setFloat(2, dayProgress.clamp(0.0, 1.0));
      shader.setFloat(3, animTime);
      shader.setFloat(4, weather == WeatherType.gentleRain ? 1.0 : 0.0);
      _shaderPaint.shader = shader;
      canvas.drawRect(Rect.fromLTWH(0, 0, w, h), _shaderPaint);
    } else {
      _drawFallbackSkyDome(canvas, w, h, dayProgress, weather, animTime);
    }

    if (weather == WeatherType.gentleRain && dayProgress < 0.84) {
      _drawSunlitRainbowArc(canvas, w, h, dayProgress, animTime);
    }
  }

  void _drawSunlitRainbowArc(
    ui.Canvas canvas,
    double w,
    double h,
    double dayProgress,
    double animTime,
  ) {
    final minDim = math.min(w, h);
    final cx = w * 0.50;
    final cy = h * 0.64;
    final arcRadius = math.max(w * 0.34, minDim * 0.50);
    final bandWidth = (minDim * 0.085).clamp(24.0, 62.0);
    final outerRadius = arcRadius + bandWidth * 0.5;
    final innerStop = ((arcRadius - bandWidth * 0.5) / outerRadius).clamp(
      0.5,
      0.98,
    );

    if (_rainbowShader == null ||
        _cachedRainbowW != w ||
        _cachedRainbowH != h) {
      _cachedRainbowW = w;
      _cachedRainbowH = h;
      double stopAt(double frac) => innerStop + (1.0 - innerStop) * frac;
      _rainbowShader = ui.Gradient.radial(
        Offset(cx, cy),
        outerRadius,
        const <Color>[
          Color(0x00B39DDB),
          Color(0x28B39DDB),
          Color(0x3281D4FA),
          Color(0x36A5D6A7),
          Color(0x3CFFF59D),
          Color(0x38FFCC80),
          Color(0x2EFFAB91),
          Color(0x00FFAB91),
        ],
        <double>[
          stopAt(0.0),
          stopAt(0.14),
          stopAt(0.30),
          stopAt(0.46),
          stopAt(0.62),
          stopAt(0.78),
          stopAt(0.90),
          1.0,
        ],
      );
    }

    final daylightFade = 1.0 - ((dayProgress - 0.70) / 0.14).clamp(0.0, 1.0);
    final shimmer = 0.86 + 0.14 * math.sin(animTime * 0.55);
    _rainbowPaint
      ..shader = _rainbowShader
      ..strokeWidth = bandWidth
      ..color = Color.fromRGBO(255, 255, 255, daylightFade * shimmer * 0.88);
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: arcRadius),
      math.pi * 1.08,
      math.pi * 0.84,
      false,
      _rainbowPaint,
    );
    _rainbowPaint.shader = null;
  }

  void _drawFallbackSkyDome(
    ui.Canvas canvas,
    double w,
    double h,
    double p,
    WeatherType weather,
    double animTime,
  ) {
    final skyStep = (p * 60.0).round();
    if (_fallbackSkyPaint.shader == null ||
        _cachedSkyW != w ||
        _cachedSkyH != h ||
        _cachedSkyStep != skyStep ||
        _cachedSkyWeather != weather) {
      _cachedSkyW = w;
      _cachedSkyH = h;
      _cachedSkyStep = skyStep;
      _cachedSkyWeather = weather;

      final colors = _resolveSkyPalette(p, weather);
      _fallbackSkyPaint.shader = ui.Gradient.linear(
        Offset.zero,
        Offset(0, h),
        <Color>[colors.top, colors.mid, colors.horizon],
        const <double>[0.0, 0.56, 1.0],
      );
    }
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), _fallbackSkyPaint);

    _ensureCachedOriginShaders();
    final isRain = weather == WeatherType.gentleRain;
    final minDim = math.min(w, h);
    final sunArc = (p / 0.82).clamp(0.0, 1.0);
    final sx = w * (0.18 + sunArc * 0.64);
    final sy = h * (0.14 + 0.18 * math.pow((sunArc - 0.35) * 1.35, 2));

    // Horizon aerial perspective & warm Mie azimuth glow under the sun
    if (p < 0.84 && !isRain) {
      final goldenPeak =
          ((p - 0.50) / 0.20).clamp(0.0, 1.0) *
          (1.0 - ((p - 0.74) / 0.12).clamp(0.0, 1.0));
      final sunFade = 1.0 - ((p - 0.70) / 0.14).clamp(0.0, 1.0);
      canvas.save();
      canvas.translate(sx, h * 0.72);
      canvas.scale(1.6, 0.65);
      _fxPaint
        ..shader = goldenPeak > 0.25
            ? _goldenHorizonShader
            : _horizonWarmShader
        ..color = Color.fromRGBO(
          255,
          255,
          255,
          (0.45 + goldenPeak * 0.55) * sunFade,
        );
      canvas.drawCircle(Offset.zero, 260.0, _fxPaint);
      _fxPaint.shader = null;
      canvas.restore();
    }

    // Subtle high-altitude cirrus cloud wisps for depth
    final cirrusAlpha = isRain
        ? 0.14
        : (p >= 0.80 ? 0.08 : 0.18);
    _cirrusPaint.color = isRain
        ? Color.fromRGBO(207, 216, 220, cirrusAlpha)
        : (p >= 0.56 && p < 0.84
            ? Color.fromRGBO(255, 224, 178, cirrusAlpha)
            : Color.fromRGBO(255, 255, 255, cirrusAlpha));
    for (var i = 0; i < 4; i++) {
      final cx =
          ((w * (0.12 + i * 0.26) + animTime * (2.6 + i * 0.5)) % (w + 180.0)) -
          90.0;
      final cy = h * (0.11 + (i % 3) * 0.075);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx, cy),
          width: 150.0 + i * 24.0,
          height: 11.0 + (i % 2) * 4.0,
        ),
        _cirrusPaint,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx + 38.0, cy + 3.0),
          width: 110.0,
          height: 8.0,
        ),
        _cirrusPaint,
      );
    }

    // Fallback Sun corona + disc (sets cleanly before crescent moon rises)
    if (p < 0.81 && !isRain) {
      final sunFade = (1.0 - ((p - 0.70) / 0.11).clamp(0.0, 1.0));

      canvas.save();
      canvas.translate(sx, sy);
      final coronaScale = (minDim / 720.0).clamp(0.55, 1.15);
      canvas.scale(coronaScale, coronaScale);
      _fxPaint
        ..shader = _sunCoronaShader
        ..color = Color.fromRGBO(255, 255, 255, sunFade);
      canvas.drawCircle(Offset.zero, 96.0, _fxPaint);
      _fxPaint.shader = null;
      _fxPaint.color = Color.fromRGBO(255, 250, 224, sunFade);
      canvas.drawCircle(Offset.zero, 20.0, _fxPaint);
      canvas.restore();
    }

    // Fallback twilight stars & crescent moon rising after sunset
    if (p > 0.70 && !isRain) {
      final starAlpha = ((p - 0.70) / 0.22).clamp(0.0, 1.0);
      for (var i = 0; i < 24; i++) {
        final stx = w * (((i * 73 + 19) % 97) / 97.0);
        final sty = h * (0.05 + ((i * 41 + 7) % 54) / 100.0);
        final twinkle = 0.55 + 0.45 * math.sin(animTime * 2.1 + i * 1.3);
        _fxPaint.color = Color.fromRGBO(
          255,
          248,
          225,
          (i % 4 == 0 ? 0.80 : 0.55) * twinkle * starAlpha,
        );
        canvas.drawCircle(
          Offset(stx, sty),
          (i % 3 == 0) ? 1.8 : 1.1,
          _fxPaint,
        );
      }

      if (p > 0.80) {
        final moonAlpha = ((p - 0.80) / 0.14).clamp(0.0, 1.0);
        final mx = w * 0.78;
        final my = h * 0.18;
        _fxPaint.color = Color.fromRGBO(220, 232, 255, 0.24 * moonAlpha);
        canvas.drawCircle(Offset(mx, my), 30.0, _fxPaint);
        _moonPath
          ..reset()
          ..addOval(Rect.fromCircle(center: Offset(mx, my), radius: 13.0));
        _fxPaint.color = Color.fromRGBO(240, 246, 255, 0.92 * moonAlpha);
        canvas.drawPath(_moonPath, _fxPaint);
      }
    }
  }

  ({Color top, Color mid, Color horizon}) _resolveSkyPalette(
    double p,
    WeatherType weather,
  ) {
    if (weather == WeatherType.gentleRain) {
      return (
        top: const Color(0xFF526D7A),
        mid: const Color(0xFF78909C),
        horizon: const Color(0xFFB5C5CD),
      );
    }
    if (p < 0.25) {
      final t = (p / 0.25).clamp(0.0, 1.0);
      return (
        top: Color.lerp(const Color(0xFF2FA8F6), const Color(0xFF1F92EC), t)!,
        mid: Color.lerp(const Color(0xFF7AD6FC), const Color(0xFF66CEFA), t)!,
        horizon: Color.lerp(
          const Color(0xFFFFE3B8),
          const Color(0xFFE3F7FF),
          t,
        )!,
      );
    }
    if (p < 0.60) {
      final t = ((p - 0.25) / 0.35).clamp(0.0, 1.0);
      return (
        top: Color.lerp(const Color(0xFF1F92EC), const Color(0xFF3A7BE0), t)!,
        mid: Color.lerp(const Color(0xFF66CEFA), const Color(0xFF8CC5FA), t)!,
        horizon: Color.lerp(
          const Color(0xFFE3F7FF),
          const Color(0xFFFFF3DD),
          t,
        )!,
      );
    }
    if (p < 0.82) {
      final t = ((p - 0.60) / 0.22).clamp(0.0, 1.0);
      return (
        top: Color.lerp(const Color(0xFF3A7BE0), const Color(0xFF3B4DAE), t)!,
        mid: Color.lerp(const Color(0xFF8CC5FA), const Color(0xFFFA8E68), t)!,
        horizon: Color.lerp(
          const Color(0xFFFFF3DD),
          const Color(0xFFFFD685),
          t,
        )!,
      );
    }
    final t = ((p - 0.82) / 0.18).clamp(0.0, 1.0);
    return (
      top: Color.lerp(const Color(0xFF3B4DAE), const Color(0xFF141E57), t)!,
      mid: Color.lerp(const Color(0xFFFA8E68), const Color(0xFF304494), t)!,
      horizon: Color.lerp(const Color(0xFFFFD685), const Color(0xFF737BC2), t)!,
    );
  }

  /// Renders distant hazy floating sky-islets and soaring Mediterranean swallow
  /// silhouettes in screen space with subtle camera parallax so the main island
  /// feels part of a sunlit sky archipelago.
  void drawSkyArchipelago(
    ui.Canvas canvas,
    Size size,
    double cameraX,
    double cameraY,
    double dayProgress,
    WeatherType weather,
    double animTime,
  ) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;

    final isRain = weather == WeatherType.gentleRain;
    final isSunset = dayProgress >= 0.58 && dayProgress < 0.84;
    final isNight = dayProgress >= 0.84;

    final Color turfCol;
    final Color rockCol;
    final Color mistCol;
    final Color accentCol;
    if (isRain) {
      turfCol = const Color(0x44607D8B);
      rockCol = const Color(0x44455A64);
      mistCol = const Color(0x38CFD8DC);
      accentCol = const Color(0x4478909C);
    } else if (isNight) {
      turfCol = const Color(0x3D3949AB);
      rockCol = const Color(0x3D283593);
      mistCol = const Color(0x285C6BC0);
      accentCol = const Color(0x66FFD54F);
    } else if (isSunset) {
      turfCol = const Color(0x588E6C88);
      rockCol = const Color(0x526D4C6D);
      mistCol = const Color(0x44FFE0B2);
      accentCol = const Color(0x66FFB74D);
    } else {
      turfCol = const Color(0x5265A894);
      rockCol = const Color(0x48587C8C);
      mistCol = const Color(0x4DFFFFFF);
      accentCol = const Color(0x55D86C4A);
    }

    final islets = <({double fx, double fy, double scale, bool hasCottage})>[
      (fx: 0.11, fy: 0.30, scale: 0.88, hasCottage: true),
      (fx: 0.89, fy: 0.36, scale: 1.02, hasCottage: true),
      (fx: 0.15, fy: 0.72, scale: 0.65, hasCottage: false),
    ];

    for (var i = 0; i < islets.length; i++) {
      final d = islets[i];
      final px =
          w * d.fx -
          cameraX * (0.04 + i * 0.015) +
          math.sin(animTime * 0.3 + i) * 3.0;
      final py =
          h * d.fy -
          cameraY * (0.04 + i * 0.015) +
          math.cos(animTime * 0.55 + i * 1.4) * 3.5;
      final s = d.scale * (math.min(w, h) / 720.0).clamp(0.65, 1.15);

      // Soft misty collar beneath distant islet
      _archipelagoPaint.color = mistCol;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(px, py + 15 * s),
          width: 78 * s,
          height: 16 * s,
        ),
        _archipelagoPaint,
      );

      // Tapered floating rock underside
      _isletPath
        ..reset()
        ..moveTo(px - 28 * s, py + 2 * s)
        ..lineTo(px + 28 * s, py + 2 * s)
        ..lineTo(px + 12 * s, py + 18 * s)
        ..lineTo(px - 2 * s, py + 23 * s)
        ..lineTo(px - 18 * s, py + 14 * s)
        ..close();
      _archipelagoPaint.color = rockCol;
      canvas.drawPath(_isletPath, _archipelagoPaint);

      // Rolling sunlit turf cap
      _archipelagoPaint.color = turfCol;
      canvas.drawOval(
        Rect.fromCenter(center: Offset(px, py), width: 60 * s, height: 15 * s),
        _archipelagoPaint,
      );

      // Miniature distant cypress silhouettes & cottage speck
      _isletPath
        ..reset()
        ..moveTo(px - 18 * s, py - 2 * s)
        ..lineTo(px - 14 * s, py - 15 * s)
        ..lineTo(px - 10 * s, py - 2 * s)
        ..close();
      canvas.drawPath(_isletPath, _archipelagoPaint);
      _isletPath
        ..reset()
        ..moveTo(px + 11 * s, py - 2 * s)
        ..lineTo(px + 15 * s, py - 13 * s)
        ..lineTo(px + 19 * s, py - 2 * s)
        ..close();
      canvas.drawPath(_isletPath, _archipelagoPaint);

      if (d.hasCottage) {
        _archipelagoPaint.color = accentCol;
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(px, py - 6 * s),
            width: 8 * s,
            height: 6 * s,
          ),
          _archipelagoPaint,
        );
      }
    }

    // Soaring distant swallow silhouettes during sunny / golden-breeze daylight
    if (!isRain && dayProgress < 0.80) {
      final birdAlpha = (1.0 - ((dayProgress - 0.65) / 0.15).clamp(0.0, 1.0));
      _birdStrokePaint
        ..color = Color.fromRGBO(55, 71, 79, 0.42 * birdAlpha)
        ..strokeWidth = 1.6;
      for (var flock = 0; flock < 2; flock++) {
        final fx =
            ((w * (0.22 + flock * 0.42) + animTime * (12.0 + flock * 4.0)) %
                (w + 120.0)) -
            60.0;
        final fy =
            h * (0.20 + flock * 0.10) +
            math.sin(animTime * 0.7 + flock * 2.0) * 10.0;
        for (var b = 0; b < 3; b++) {
          final bx = fx - b * 14.0;
          final by = fy + (b == 1 ? -5.0 : b * 4.5);
          final flap = math.sin(animTime * 5.8 + b * 1.1 + flock) * 3.0;
          _birdPath
            ..reset()
            ..moveTo(bx - 5.5, by - flap)
            ..quadraticBezierTo(bx - 2.2, by - 2.5, bx, by)
            ..quadraticBezierTo(bx + 2.2, by - 2.5, bx + 5.5, by - flap);
          canvas.drawPath(_birdPath, _birdStrokePaint);
        }
      }
    }
  }

  /// Renders multi-depth 3-tone sculptural cumulus clouds (plus soft lower
  /// cloud banks below the island) with sunlit ivory tops and shaded undersides.
  void drawParallaxClouds(
    ui.Canvas canvas,
    IsoProjection iso,
    int gridSize,
    double dayProgress,
    WeatherType weather,
    double animTime,
  ) {
    final isRain = weather == WeatherType.gentleRain;
    final isSunset = dayProgress >= 0.58 && dayProgress < 0.84;
    final isNight = dayProgress >= 0.84;

    final Color litColor;
    final Color midColor;
    final Color shadeColor;
    if (isRain) {
      litColor = const Color(0x70CFD8DC);
      midColor = const Color(0x66B0BEC5);
      shadeColor = const Color(0x5278909C);
    } else if (isNight) {
      litColor = const Color(0x42B0BEC5);
      midColor = const Color(0x3890A4AE);
      shadeColor = const Color(0x365C6BC0);
    } else if (isSunset) {
      litColor = const Color(0x7CFFE0B2);
      midColor = const Color(0x6CFFCCBC);
      shadeColor = const Color(0x56D9889B);
    } else {
      litColor = const Color(0x88FFFFFF);
      midColor = const Color(0x6EEAF6FF);
      shadeColor = const Color(0x4DAACFEB);
    }

    final halfSpanX = gridSize * iso.tileWidth * 0.68;
    final spanX = halfSpanX * 2.0;
    final cloudCount = (gridSize ~/ 3).clamp(5, 11) + 2;

    for (var c = 0; c < cloudCount; c++) {
      final isLowHorizon = c >= cloudCount - 2;
      final isFar = c.isEven;
      final speed = isLowHorizon
          ? (4.2 + c * 0.3)
          : (isFar ? (3.2 + c * 0.45) : (6.8 + c * 0.75));
      final scale = isLowHorizon ? 1.25 : (isFar ? 0.82 : 1.06);
      final baseX = -halfSpanX + ((animTime * speed + c * 280.0) % spanX);
      final baseY = isLowHorizon
          ? (gridSize * iso.tileHeight * 0.86 + (c % 2) * 34.0)
          : (-150.0 + c * (gridSize * iso.tileHeight * 0.115));

      _cloudShadePaint.color = shadeColor;
      _cloudMidPaint.color = midColor;
      _cloudLitPaint.color = litColor;
      _cloudRimPaint.color = litColor.withValues(
        alpha: (litColor.a * 0.62).clamp(0.0, 1.0),
      );

      // Soft shaded cloud underside
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(baseX + 3 * scale, baseY + 7 * scale),
          width: 150 * scale,
          height: 31 * scale,
        ),
        _cloudShadePaint,
      );

      // Warm mid-tone body puff
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(baseX, baseY + 2 * scale),
          width: 140 * scale,
          height: 30 * scale,
        ),
        _cloudMidPaint,
      );

      // Sculpted sunlit multi-puff cumulus crown
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(baseX - 30 * scale, baseY - 9 * scale),
          width: 74 * scale,
          height: 31 * scale,
        ),
        _cloudLitPaint,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(baseX + 26 * scale, baseY - 7 * scale),
          width: 70 * scale,
          height: 28 * scale,
        ),
        _cloudLitPaint,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(baseX - 4 * scale, baseY - 15 * scale),
          width: 62 * scale,
          height: 28 * scale,
        ),
        _cloudRimPaint,
      );
    }
  }

  /// Renders soft drifting cloud shadows moving slowly across the sunlit
  /// inner island diamond during sunny / golden-breeze daylight with smooth
  /// entry/exit edge fade and zero GPU stencil clipping overhead.
  void drawCloudShadows(
    ui.Canvas canvas,
    IsoProjection iso,
    int gridSize,
    double dayProgress,
    WeatherType weather,
    double animTime,
  ) {
    if (weather == WeatherType.gentleRain || dayProgress >= 0.80) return;

    final hw = iso.tileWidth * 0.5;
    final hh = iso.tileHeight * 0.5;
    final topY = -hh;
    final bottomY = (2 * gridSize - 1) * hh;
    final centerY = (topY + bottomY) * 0.5;
    final halfH = (bottomY - topY) * 0.5;
    final halfW = gridSize * hw;
    if (halfH <= 0 || halfW <= 0) return;

    final fade = 1.0 - ((dayProgress - 0.65) / 0.15).clamp(0.0, 1.0);
    if (fade <= 0.005) return;

    for (var i = 0; i < 3; i++) {
      final fy = 0.28 + i * 0.22;
      final sy = topY + (bottomY - topY) * fy;
      final ny = ((sy - centerY) / halfH).abs();
      final oh = 64.0 + i * 8.0;
      final safeHalfW =
          halfW * (1.0 - (ny + (oh * 0.5) / halfH).clamp(0.0, 1.0));
      final ow = math.min(180.0 + i * 24.0, safeHalfW * 1.15);
      final travelHalfW = safeHalfW - ow * 0.5;
      if (travelHalfW <= 4.0 || ow <= 4.0) continue;

      final t = (animTime * (0.045 + i * 0.008) + i * 0.34) % 1.0;
      final edgeFade = math.sin(t * math.pi);
      if (edgeFade <= 0.01) continue;

      final sx = -travelHalfW + t * (2.0 * travelHalfW);
      _cloudShadowPaint.color = Color.fromRGBO(
        24,
        52,
        82,
        0.065 * fade * edgeFade,
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset(sx, sy), width: ow, height: oh),
        _cloudShadowPaint,
      );
    }
  }

  /// Renders soft additive warm golden light pools around lanterns, farmhouse
  /// windows, market stall lamps, and simmering artisan hearths at dusk AND
  /// cozy rainy weather, plus softly pulsing twilight fireflies around lanterns,
  /// blossom arches, and the homestead during cozy sunset (`dayProgress > 0.62`).
  void drawDuskLightPools(
    ui.Canvas canvas,
    IsoProjection iso,
    GameState state,
    double animTime, {
    required Rect visibleRect,
  }) {
    final isRain = state.weather == WeatherType.gentleRain;
    final showLightPools = state.dayProgress > 0.52 || isRain;
    final showFireflies = !isRain && state.dayProgress > 0.62;
    if (!showLightPools && !showFireflies) return;
    _ensureCachedOriginShaders();

    final duskT = ((state.dayProgress - 0.52) / 0.30).clamp(0.0, 1.0);
    final lightStrength = math.max(duskT, isRain ? 0.55 : 0.0);
    final fireflyStrength = showFireflies
        ? ((state.dayProgress - 0.62) / 0.14).clamp(0.0, 1.0)
        : 0.0;
    final size = state.gridSize;
    final tiles = state.tiles;
    final minX = visibleRect.left;
    final maxX = visibleRect.right;
    final minY = visibleRect.top;
    final maxY = visibleRect.bottom;

    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final tile = tiles[y * size + x];
        final s = tile.structure;
        final hasPool =
            showLightPools &&
            (s == StructureType.lantern ||
                s == StructureType.farmhouse ||
                s == StructureType.marketStall ||
                (s == StructureType.artisanPress && tile.producerActive));
        final hasFireflies =
            showFireflies &&
            (s == StructureType.lantern ||
                s == StructureType.flowerArch ||
                s == StructureType.farmhouse);
        if (!hasPool && !hasFireflies) {
          continue;
        }
        final center = iso.tileCenterToWorld(GridPos(x, y));
        if (center.x < minX ||
            center.x > maxX ||
            center.y < minY ||
            center.y > maxY) {
          continue;
        }

        if (hasPool) {
          final flicker = 0.90 + 0.10 * math.sin(animTime * 4.2 + x * 1.7 + y);
          final isFire = s == StructureType.artisanPress;
          final double radius = switch (s) {
            StructureType.farmhouse => 78.0,
            StructureType.lantern => 72.0,
            StructureType.marketStall => 62.0,
            _ => 56.0,
          };
          final double oy = switch (s) {
            StructureType.farmhouse => -16.0,
            StructureType.lantern => -14.0,
            StructureType.marketStall => -24.0,
            _ => -6.0,
          };

          canvas.save();
          canvas.translate(center.x, center.y + oy);
          _lightPoolPaint
            ..shader = isFire ? _firePoolShader : _warmPoolShader
            ..color = Color.fromRGBO(
              255,
              255,
              255,
              lightStrength * flicker * 0.95,
            );
          canvas.drawCircle(Offset.zero, radius, _lightPoolPaint);
          canvas.restore();
        }

        if (hasFireflies) {
          _drawStructureTwilightFireflies(
            canvas,
            center.x,
            center.y,
            x,
            y,
            s,
            fireflyStrength,
            animTime,
          );
        }
      }
    }
    _lightPoolPaint.shader = null;
  }

  void _drawStructureTwilightFireflies(
    ui.Canvas canvas,
    double cx,
    double cy,
    int gx,
    int gy,
    StructureType structure,
    double strength,
    double animTime,
  ) {
    final anchorY = switch (structure) {
      StructureType.farmhouse => cy - 22.0,
      StructureType.flowerArch => cy - 18.0,
      _ => cy - 16.0,
    };
    final orbitRx = structure == StructureType.farmhouse ? 34.0 : 22.0;
    final orbitRy = structure == StructureType.farmhouse ? 18.0 : 14.0;
    final count = structure == StructureType.farmhouse ? 5 : 3;

    for (var i = 0; i < count; i++) {
      final seed = gx * 3.1 + gy * 5.7 + i * 2.13;
      final fx =
          cx +
          math.sin(animTime * (0.72 + (i % 3) * 0.18) + seed) * orbitRx +
          math.cos(animTime * 0.35 + seed * 1.4) * 6.0;
      final fy =
          anchorY +
          math.cos(animTime * (0.64 + (i % 2) * 0.22) + seed * 1.2) * orbitRy;
      final pulse =
          0.32 + 0.68 * (0.5 + 0.5 * math.sin(animTime * 2.8 + seed * 1.7));
      final intensity = strength * pulse;
      if (intensity <= 0.02) continue;

      final pos = Offset(fx, fy);
      _fireflyPaint.color = Color.fromRGBO(255, 213, 79, 0.24 * intensity);
      canvas.drawCircle(pos, 7.2 + 2.4 * pulse, _fireflyPaint);
      _fireflyPaint.color = Color.fromRGBO(255, 241, 118, 0.52 * intensity);
      canvas.drawCircle(pos, 3.4, _fireflyPaint);
      _fireflyPaint.color = Color.fromRGBO(255, 253, 224, 0.92 * intensity);
      canvas.drawCircle(pos, 1.35, _fireflyPaint);
    }
  }

  /// Applies screen-space volumetric sunbeams, golden-hour wash, twilight
  /// grading, and gentle storybook vignette.
  void drawAtmosphericOverlay(
    ui.Canvas canvas,
    Size size,
    double dayProgress,
    WeatherType weather,
    double animTime,
  ) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;

    final shader = _atmoShader;
    if (shader != null) {
      shader.setFloat(0, w);
      shader.setFloat(1, h);
      shader.setFloat(2, dayProgress.clamp(0.0, 1.0));
      shader.setFloat(3, animTime);
      shader.setFloat(4, weather == WeatherType.gentleRain ? 1.0 : 0.0);
      _shaderPaint.shader = shader;
      canvas.drawRect(Rect.fromLTWH(0, 0, w, h), _shaderPaint);
    } else {
      _drawFallbackAtmosphericOverlay(
        canvas,
        w,
        h,
        dayProgress,
        weather,
        animTime,
      );
    }

    if (weather == WeatherType.goldenBreeze) {
      _drawGoldenBreezeParticles(canvas, w, h, dayProgress, animTime);
    }
  }

  void _drawGoldenBreezeParticles(
    ui.Canvas canvas,
    double w,
    double h,
    double dayProgress,
    double animTime,
  ) {
    final vis = 1.0 - ((dayProgress - 0.82) / 0.14).clamp(0.0, 1.0);
    if (vis <= 0.01) return;

    final spanW = w + 120.0;
    final spanH = h + 120.0;

    // 1. Drifting golden-hour blossom petals
    for (var i = 0; i < 12; i++) {
      final speedX = 24.0 + (i % 4) * 6.5;
      final speedY = 10.0 + (i % 3) * 4.0;
      final px =
          ((w * ((i * 37) % 100) / 100.0 + animTime * speedX) % spanW) - 60.0;
      final baseY = (h * ((i * 53) % 100) / 100.0 + animTime * speedY) % spanH;
      final py = baseY + math.sin(animTime * 1.4 + i * 1.1) * 14.0 - 40.0;
      final angle = animTime * (0.9 + (i % 3) * 0.25) + i * 0.8;
      final alpha = (0.34 + 0.18 * math.sin(animTime * 1.2 + i)) * vis;

      _breezePetalPaint.color = i.isEven
          ? Color.fromRGBO(255, 224, 150, alpha)
          : Color.fromRGBO(255, 205, 210, alpha * 0.92);

      canvas.save();
      canvas.translate(px, py);
      canvas.rotate(angle);
      canvas.drawOval(
        const Rect.fromLTWH(-4.5, -2.3, 9.0, 4.6),
        _breezePetalPaint,
      );
      canvas.restore();
    }

    // 2. Delicate floating golden dandelion seeds
    _breezeSeedPaint.strokeWidth = 0.9;
    for (var j = 0; j < 8; j++) {
      final speedX = 18.0 + (j % 3) * 5.0;
      final sx =
          ((w * ((j * 61 + 17) % 100) / 100.0 + animTime * speedX) % spanW) -
          50.0;
      final sy =
          ((h * ((j * 29 + 11) % 100) / 100.0 + animTime * (6.0 + j * 0.8)) %
              spanH) +
          math.cos(animTime * 1.1 + j * 1.7) * 16.0 -
          30.0;
      final sway = math.sin(animTime * 1.6 + j) * 0.35;
      final alpha = (0.42 + 0.16 * math.cos(animTime * 1.5 + j)) * vis;

      _breezeSeedPaint.color = Color.fromRGBO(255, 248, 220, alpha);
      final p0 = Offset(sx, sy);
      final stemTop = Offset(sx + sway * 5.0, sy - 6.0);
      canvas.drawLine(p0, stemTop, _breezeSeedPaint);
      canvas.drawLine(
        stemTop,
        Offset(stemTop.dx - 3.6, stemTop.dy - 2.6),
        _breezeSeedPaint,
      );
      canvas.drawLine(
        stemTop,
        Offset(stemTop.dx + 3.6, stemTop.dy - 2.6),
        _breezeSeedPaint,
      );
      canvas.drawLine(
        stemTop,
        Offset(stemTop.dx, stemTop.dy - 3.4),
        _breezeSeedPaint,
      );

      _breezePetalPaint.color = Color.fromRGBO(255, 236, 179, alpha * 1.15);
      canvas.drawCircle(p0, 1.5, _breezePetalPaint);
    }
  }

  void _drawFallbackAtmosphericOverlay(
    ui.Canvas canvas,
    double w,
    double h,
    double p,
    WeatherType weather,
    double animTime,
  ) {
    final isRain = weather == WeatherType.gentleRain;
    final sunArc = (p / 0.82).clamp(0.0, 1.0);
    final sunX = w * (0.18 + sunArc * 0.64);
    final sunY = h * (0.14 + 0.18 * math.pow((sunArc - 0.35) * 1.35, 2));

    // Sun-tracked volumetric god-rays fanning outward from the solar arc
    if (!isRain && p < 0.86) {
      final rayStrength = (1.0 - ((p - 0.68) / 0.18).clamp(0.0, 1.0));
      final goldenPeak =
          ((p - 0.52) / 0.20).clamp(0.0, 1.0) *
          (1.0 - ((p - 0.76) / 0.14).clamp(0.0, 1.0));
      final pulse = 0.85 + 0.15 * math.sin(animTime * 0.7);
      _beamPaint.color = Color.fromRGBO(
        255,
        (244 - goldenPeak * 46).round(),
        (202 - goldenPeak * 85).round(),
        (0.055 + 0.035 * goldenPeak) * rayStrength * pulse,
      );
      for (var i = 0; i < 4; i++) {
        final spread = -0.52 + i * 0.34;
        final endX = sunX + spread * w * 0.85;
        final bw = w * (0.08 + i * 0.02);
        _beamPath
          ..reset()
          ..moveTo(sunX - 10.0, sunY)
          ..lineTo(sunX + 10.0, sunY)
          ..lineTo(endX + bw, h)
          ..lineTo(endX - bw * 0.4, h)
          ..close();
        canvas.drawPath(_beamPath, _beamPaint);
      }
    }

    // Golden-hour / twilight / cozy misty rain color grading wash
    if (isRain) {
      if (_rainMistShader == null || _cachedMistH != h) {
        _cachedMistH = h;
        _rainMistShader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, h),
          const <Color>[
            Color(0x12607D8B),
            Color(0x28546E7A),
          ],
          const <double>[0.18, 1.0],
        );
      }
      _rainMistPaint.shader = _rainMistShader;
      canvas.drawRect(Rect.fromLTWH(0, 0, w, h), _rainMistPaint);
    } else if (p >= 0.56 && p < 0.84) {
      final t = math.sin(((p - 0.56) / 0.28).clamp(0.0, 1.0) * math.pi);
      _fxPaint.color = Color.fromRGBO(255, 183, 77, 0.085 * t);
      canvas.drawRect(Rect.fromLTWH(0, 0, w, h), _fxPaint);
    } else if (p >= 0.84) {
      final t = ((p - 0.84) / 0.16).clamp(0.0, 1.0);
      _fxPaint.color = Color.fromRGBO(24, 34, 118, 0.17 * t);
      canvas.drawRect(Rect.fromLTWH(0, 0, w, h), _fxPaint);
    }

    // Soft dusk firefly bokeh glow motes
    if (!isRain && p > 0.72) {
      final duskAlpha = ((p - 0.72) / 0.20).clamp(0.0, 1.0);
      for (var i = 0; i < 8; i++) {
        final fx = w * (0.14 + i * 0.11) + math.sin(animTime * 0.8 + i) * 18.0;
        final fy =
            h * (0.44 + (i % 3) * 0.14) +
            math.cos(animTime * 0.7 + i * 1.4) * 12.0;
        final pulse = 0.45 + 0.55 * math.sin(animTime * 2.6 + i * 1.9);
        _fxPaint.color = Color.fromRGBO(
          255,
          224,
          112,
          0.14 * pulse * duskAlpha,
        );
        canvas.drawCircle(Offset(fx, fy), 6.0, _fxPaint);
      }
    }
  }

  void dispose() {
    _skyShader?.dispose();
    _skyShader = null;
    _atmoShader?.dispose();
    _atmoShader = null;
    _skyProgram = null;
    _atmoProgram = null;
  }
}
