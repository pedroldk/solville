import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/services/walkthrough_progress_store.dart';
import '../../domain/models/game_state.dart';
import '../../domain/models/tile_state.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/walkthrough_l10n.dart';
import '../theme/solville_theme.dart';
import 'solville_buttons.dart';

/// Expressive portrait moods for Mayor Sunny.
enum MayorSunnyMood { welcoming, pointing, cheering, celebrating }

/// Custom-painted storybook medallion portrait of Mayor Sunny (zero external assets).
class MayorSunnyPortrait extends StatelessWidget {
  const MayorSunnyPortrait({
    super.key,
    this.size = 48.0,
    this.mood = MayorSunnyMood.welcoming,
  });

  final double size;
  final MayorSunnyMood mood;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox.square(
        key: const ValueKey<String>('mayor_sunny_portrait'),
        dimension: size,
        child: CustomPaint(
          painter: _MayorSunnyPortraitPainter(mood: mood),
        ),
      ),
    );
  }
}

class _MayorSunnyPortraitPainter extends CustomPainter {
  const _MayorSunnyPortraitPainter({required this.mood});

  final MayorSunnyMood mood;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    final c = Offset(size.width * 0.5, size.height * 0.5);
    final r = s * 0.48;

    // 1. Sunlit sky/meadow medallion backdrop
    final bgColors = mood == MayorSunnyMood.celebrating
        ? const <Color>[Color(0xFFFFFDE7), Color(0xFFFFE082)]
        : const <Color>[Color(0xFFFFF8E1), Color(0xFFFFECB3)];
    final bgPaint = Paint()
      ..isAntiAlias = true
      ..shader = RadialGradient(
        center: const Alignment(-0.2, -0.3),
        radius: 0.95,
        colors: bgColors,
      ).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r, bgPaint);

    // Subtle celebratory sun rays behind Mayor Sunny
    if (mood == MayorSunnyMood.celebrating || mood == MayorSunnyMood.cheering) {
      final rayPaint = Paint()
        ..isAntiAlias = true
        ..color = const Color(0x66FFB300)
        ..strokeWidth = (s * 0.045).clamp(1.2, 2.8)
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 8; i++) {
        final angle = i * (math.pi / 4) - math.pi / 8;
        final p1 = Offset(
          c.dx + math.cos(angle) * r * 0.66,
          c.dy + math.sin(angle) * r * 0.66,
        );
        final p2 = Offset(
          c.dx + math.cos(angle) * r * 0.88,
          c.dy + math.sin(angle) * r * 0.88,
        );
        canvas.drawLine(p1, p2, rayPaint);
      }
    }

    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: r - 1)));

    final fill = Paint()..isAntiAlias = true;
    final stroke = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFF4E342E)
      ..strokeWidth = (s * 0.032).clamp(1.0, 2.0);

    // 2. Sunny amber mayor jacket/shoulders
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(c.dx, c.dy + s * 0.34),
        width: s * 0.62,
        height: s * 0.44,
      ),
      Radius.circular(s * 0.22),
    );
    fill.color = const Color(0xFFFFA726);
    canvas.drawRRect(bodyRect, fill);
    canvas.drawRRect(bodyRect, stroke);

    // Cream collar shirt peek
    final collarPath = Path()
      ..moveTo(c.dx - s * 0.11, c.dy + s * 0.14)
      ..lineTo(c.dx, c.dy + s * 0.24)
      ..lineTo(c.dx + s * 0.11, c.dy + s * 0.14)
      ..close();
    fill.color = const Color(0xFFFFF8E1);
    canvas.drawPath(collarPath, fill);

    // Golden mayor sash & shining town medallion
    final sashPaint = Paint()
      ..isAntiAlias = true
      ..color = const Color(0xFFFFEE58)
      ..strokeWidth = (s * 0.085).clamp(2.2, 5.0)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(c.dx - s * 0.16, c.dy + s * 0.17),
      Offset(c.dx + s * 0.18, c.dy + s * 0.42),
      sashPaint,
    );
    fill.color = const Color(0xFFFFCA28);
    canvas.drawCircle(Offset(c.dx - s * 0.03, c.dy + s * 0.28), s * 0.075, fill);
    canvas.drawCircle(
      Offset(c.dx - s * 0.03, c.dy + s * 0.28),
      s * 0.075,
      stroke,
    );
    fill.color = const Color(0xFFFFFDE7);
    canvas.drawCircle(Offset(c.dx - s * 0.04, c.dy + s * 0.27), s * 0.028, fill);

    // 3. Back hair (chestnut brown)
    fill.color = const Color(0xFF5D4037);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(c.dx, c.dy - s * 0.01),
        width: s * 0.46,
        height: s * 0.42,
      ),
      fill,
    );

    // 4. Head / Face
    final headCenter = Offset(c.dx, c.dy - s * 0.01);
    final headRadius = s * 0.19;
    fill.color = const Color(0xFFFFCCBC);
    canvas.drawCircle(headCenter, headRadius, fill);
    canvas.drawCircle(headCenter, headRadius, stroke);

    // Rosy cheeks
    fill.color = const Color(0x70FF8A80);
    canvas.drawCircle(
      Offset(c.dx - s * 0.095, c.dy + s * 0.03),
      s * 0.042,
      fill,
    );
    canvas.drawCircle(
      Offset(c.dx + s * 0.095, c.dy + s * 0.03),
      s * 0.042,
      fill,
    );

    // Eyes
    if (mood == MayorSunnyMood.celebrating) {
      // Joyful curved happy eyes
      final eyeArc = Paint()
        ..isAntiAlias = true
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF3E2723)
        ..strokeWidth = (s * 0.034).clamp(1.2, 2.2);
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(c.dx - s * 0.065, c.dy - s * 0.015),
          width: s * 0.075,
          height: s * 0.06,
        ),
        math.pi,
        math.pi,
        false,
        eyeArc,
      );
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(c.dx + s * 0.065, c.dy - s * 0.015),
          width: s * 0.075,
          height: s * 0.06,
        ),
        math.pi,
        math.pi,
        false,
        eyeArc,
      );
    } else {
      fill.color = const Color(0xFF3E2723);
      canvas.drawCircle(
        Offset(c.dx - s * 0.065, c.dy - s * 0.018),
        s * 0.028,
        fill,
      );
      canvas.drawCircle(
        Offset(c.dx + s * 0.065, c.dy - s * 0.018),
        s * 0.028,
        fill,
      );
      // Catchlights
      fill.color = Colors.white;
      canvas.drawCircle(
        Offset(c.dx - s * 0.073, c.dy - s * 0.026),
        s * 0.011,
        fill,
      );
      canvas.drawCircle(
        Offset(c.dx + s * 0.057, c.dy - s * 0.026),
        s * 0.011,
        fill,
      );
    }

    // Smile
    final smilePaint = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF4E342E)
      ..strokeWidth = (s * 0.032).clamp(1.1, 2.0);
    if (mood == MayorSunnyMood.cheering || mood == MayorSunnyMood.celebrating) {
      final mouthRect = Rect.fromCenter(
        center: Offset(c.dx, c.dy + s * 0.055),
        width: s * 0.14,
        height: s * 0.10,
      );
      fill.color = const Color(0xFFD84315);
      canvas.drawArc(mouthRect, 0, math.pi, true, fill);
      canvas.drawArc(mouthRect, 0, math.pi, true, smilePaint);
    } else {
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(c.dx, c.dy + s * 0.042),
          width: s * 0.13,
          height: s * 0.085,
        ),
        0.15,
        math.pi - 0.30,
        false,
        smilePaint,
      );
    }

    // Hair bangs framing forehead
    fill.color = const Color(0xFF5D4037);
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(c.dx, c.dy - s * 0.045),
        width: s * 0.38,
        height: s * 0.25,
      ),
      math.pi,
      math.pi,
      true,
      fill,
    );

    // 5. Cozy sun hat + golden ribbon hatband + sunflower emblem
    // Hat brim
    final brimRect = Rect.fromCenter(
      center: Offset(c.dx, c.dy - s * 0.155),
      width: s * 0.56,
      height: s * 0.13,
    );
    fill.color = const Color(0xFFF6D37A);
    canvas.drawOval(brimRect, fill);
    canvas.drawOval(brimRect, stroke);

    // Hat crown
    final crownRRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(c.dx, c.dy - s * 0.22),
        width: s * 0.34,
        height: s * 0.17,
      ),
      Radius.circular(s * 0.07),
    );
    fill.color = const Color(0xFFFFE082);
    canvas.drawRRect(crownRRect, fill);
    canvas.drawRRect(crownRRect, stroke);

    // Golden ribbon hatband
    final bandRRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(c.dx, c.dy - s * 0.175),
        width: s * 0.34,
        height: s * 0.055,
      ),
      Radius.circular(s * 0.025),
    );
    fill.color = const Color(0xFFFF9800);
    canvas.drawRRect(bandRRect, fill);

    // Sunflower badge on hat brim
    final flowerCenter = Offset(c.dx + s * 0.145, c.dy - s * 0.185);
    fill.color = const Color(0xFFFFB300);
    for (var i = 0; i < 6; i++) {
      final a = i * math.pi / 3;
      canvas.drawCircle(
        Offset(
          flowerCenter.dx + math.cos(a) * s * 0.042,
          flowerCenter.dy + math.sin(a) * s * 0.042,
        ),
        s * 0.025,
        fill,
      );
    }
    fill.color = const Color(0xFF5D4037);
    canvas.drawCircle(flowerCenter, s * 0.026, fill);

    // 6. Mood-specific expressive hand gesture
    fill.color = const Color(0xFFFFCCBC);
    if (mood == MayorSunnyMood.welcoming) {
      // Friendly wave on right side
      final hand = Offset(c.dx + s * 0.26, c.dy + s * 0.12);
      canvas.drawCircle(hand, s * 0.058, fill);
      canvas.drawCircle(hand, s * 0.058, stroke);
    } else if (mood == MayorSunnyMood.pointing) {
      // Extended pointing hand/finger
      final armPaint = Paint()
        ..isAntiAlias = true
        ..color = const Color(0xFFFFA726)
        ..strokeWidth = s * 0.09
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(c.dx + s * 0.16, c.dy + s * 0.24),
        Offset(c.dx + s * 0.28, c.dy + s * 0.13),
        armPaint,
      );
      final hand = Offset(c.dx + s * 0.29, c.dy + s * 0.12);
      canvas.drawCircle(hand, s * 0.054, fill);
      canvas.drawCircle(hand, s * 0.054, stroke);
    } else {
      // Cheering / celebrating raised hands
      final leftHand = Offset(c.dx - s * 0.26, c.dy + s * 0.08);
      final rightHand = Offset(c.dx + s * 0.26, c.dy + s * 0.08);
      canvas.drawCircle(leftHand, s * 0.055, fill);
      canvas.drawCircle(leftHand, s * 0.055, stroke);
      canvas.drawCircle(rightHand, s * 0.055, fill);
      canvas.drawCircle(rightHand, s * 0.055, stroke);
    }

    canvas.restore();

    // 7. Outer medallion frame (cedar ink + golden highlight ring)
    final outerRim = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..color = const Color(0xFF6D442B)
      ..strokeWidth = (s * 0.045).clamp(1.4, 2.6);
    canvas.drawCircle(c, r - 1, outerRim);

    final innerGoldRim = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..color = const Color(0xFFFFD54F)
      ..strokeWidth = (s * 0.025).clamp(0.9, 1.6);
    canvas.drawCircle(c, r - s * 0.04, innerGoldRim);

    // 8. Corner sparkle accent for cheering / celebrating
    if (mood == MayorSunnyMood.celebrating || mood == MayorSunnyMood.cheering) {
      _drawStar(
        canvas,
        Offset(c.dx - r * 0.72, c.dy - r * 0.68),
        s * 0.08,
        const Color(0xFFFFB300),
      );
      _drawStar(
        canvas,
        Offset(c.dx + r * 0.76, c.dy - r * 0.56),
        s * 0.065,
        const Color(0xFFFFCA28),
      );
    }
  }

  void _drawStar(Canvas canvas, Offset center, double radius, Color color) {
    final p = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..lineTo(center.dx + radius * 0.28, center.dy - radius * 0.28)
      ..lineTo(center.dx + radius, center.dy)
      ..lineTo(center.dx + radius * 0.28, center.dy + radius * 0.28)
      ..lineTo(center.dx, center.dy + radius)
      ..lineTo(center.dx - radius * 0.28, center.dy + radius * 0.28)
      ..lineTo(center.dx - radius, center.dy)
      ..lineTo(center.dx - radius * 0.28, center.dy - radius * 0.28)
      ..close();
    canvas.drawPath(
      p,
      Paint()
        ..isAntiAlias = true
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _MayorSunnyPortraitPainter oldDelegate) =>
      oldDelegate.mood != mood;
}

/// Interactive Mayor Sunny walkthrough & progressive coaching HUD card.
///
/// Displays:
/// 1. Stages 1–3 interactive onboarding narration (`onboardingStep` 0..2) with
///    step progress dots, reactive action cues, "Show Me" camera focus, and
///    minimize/expand toggle.
/// 2. Celebration cheer right after completing Stage 3.
/// 3. Progressive milestone coaching tips (Market Orders, Town Shop Upgrades,
///    Animals & Artisan Kettle, Island Expansion) once unlocked.
class MayorSunnyGuideCard extends StatelessWidget {
  const MayorSunnyGuideCard({
    super.key,
    required this.state,
    required this.isMinimized,
    required this.showCelebration,
    required this.activeMilestone,
    required this.onToggleMinimize,
    required this.onShowMe,
    required this.onDismissCelebration,
    required this.onMilestoneAction,
    required this.onDismissMilestone,
  });

  final GameState state;
  final bool isMinimized;
  final bool showCelebration;
  final WalkthroughMilestone? activeMilestone;
  final VoidCallback onToggleMinimize;
  final VoidCallback onShowMe;
  final VoidCallback onDismissCelebration;
  final ValueChanged<WalkthroughMilestone> onMilestoneAction;
  final ValueChanged<WalkthroughMilestone> onDismissMilestone;

  static WalkthroughStage3SubStep detectStage3SubStep(GameState state) {
    final hasQueuedWater = state.actionQueue.any(
      (a) => a.kind == ActionKind.water,
    );
    if (hasQueuedWater) return WalkthroughStage3SubStep.water;

    final hasUnwateredCrop = state.tiles.any(
      (t) =>
          t.crop != null &&
          !t.crop!.isRipe &&
          t.moisture < 0.72 &&
          t.structure == StructureType.none,
    );
    if (hasUnwateredCrop) return WalkthroughStage3SubStep.water;

    final hasQueuedSow = state.actionQueue.any(
      (a) => a.kind == ActionKind.plant,
    );
    if (hasQueuedSow) return WalkthroughStage3SubStep.sow;

    final hasEmptySoil = state.tiles.any(
      (t) =>
          t.ground == GroundType.soil &&
          t.crop == null &&
          t.structure == StructureType.none,
    );
    if (hasEmptySoil) return WalkthroughStage3SubStep.sow;

    return WalkthroughStage3SubStep.dig;
  }

  @override
  Widget build(BuildContext context) {
    final isOnboarding = state.isOnboardingActive;
    final hasContent =
        isOnboarding || showCelebration || activeMilestone != null;
    if (!hasContent) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context);
    final mediaSize = MediaQuery.sizeOf(context);
    final viewportW = mediaSize.width - MediaQuery.paddingOf(context).horizontal;
    final isCompact = mediaSize.shortestSide < 600 || mediaSize.width < 860;
    final isCompactLandscape =
        mediaSize.height < 440 && mediaSize.width > mediaSize.height;

    final mood = _resolveMood(isOnboarding);

    if (isMinimized) {
      return _MinimizedMayorPill(
        key: const ValueKey<String>('mayor_sunny_minimized_pill'),
        l10n: l10n,
        mood: mood,
        isOnboarding: isOnboarding,
        onboardingStep: state.onboardingStep,
        onTap: onToggleMinimize,
      );
    }

    final maxCardWidth = isCompact
        ? math.max(240.0, math.min(isCompactLandscape ? 540.0 : 440.0, viewportW - 20))
        : 580.0;

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxCardWidth),
      child: Container(
        key: const ValueKey<String>('mayor_sunny_guide_card'),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: showCelebration
                ? const <Color>[
                    Color(0xFFFFFDF0),
                    Color(0xFFFFF4C2),
                    Color(0xFFFFE082),
                  ]
                : const <Color>[
                    Color(0xFFFFFFFE),
                    Color(0xFFFFF9E8),
                    Color(0xFFFFEEBD),
                  ],
          ),
          borderRadius: BorderRadius.circular(isCompact ? 15 : 18),
          border: Border.all(
            color: showCelebration || isOnboarding
                ? const Color(0xFFE65100)
                : const Color(0xFF795548),
            width: 1.8,
          ),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: SolvilleTheme.cedarDark,
              offset: Offset(0, 2.5),
              blurRadius: 0,
            ),
            BoxShadow(
              color: Color(0x28261412),
              offset: Offset(0, 4),
              blurRadius: 8,
            ),
          ],
        ),
        padding: EdgeInsets.symmetric(
          horizontal: isCompactLandscape ? 8 : (isCompact ? 9 : 12),
          vertical: isCompactLandscape ? 5 : (isCompact ? 7 : 9),
        ),
        child: isOnboarding
            ? _buildOnboardingContent(
                l10n,
                mood: mood,
                isCompact: isCompact,
                isCompactLandscape: isCompactLandscape,
              )
            : (showCelebration
                  ? _buildCelebrationContent(
                      l10n,
                      isCompact: isCompact,
                      isCompactLandscape: isCompactLandscape,
                    )
                  : _buildMilestoneContent(
                      l10n,
                      activeMilestone!,
                      isCompact: isCompact,
                      isCompactLandscape: isCompactLandscape,
                    )),
      ),
    );
  }

  MayorSunnyMood _resolveMood(bool isOnboarding) {
    if (showCelebration) return MayorSunnyMood.celebrating;
    if (!isOnboarding) return MayorSunnyMood.pointing;
    if (state.onboardingStep == 1 && state.farmer.carriedCrates.isNotEmpty) {
      return MayorSunnyMood.cheering;
    }
    if (state.onboardingStep == 2 &&
        detectStage3SubStep(state) != WalkthroughStage3SubStep.dig) {
      return MayorSunnyMood.cheering;
    }
    if (state.onboardingStep == 0) {
      return MayorSunnyMood.welcoming;
    }
    return MayorSunnyMood.pointing;
  }

  Widget _buildOnboardingContent(
    AppLocalizations l10n, {
    required MayorSunnyMood mood,
    required bool isCompact,
    required bool isCompactLandscape,
  }) {
    final step = state.onboardingStep.clamp(0, 2);
    final stage3Sub = detectStage3SubStep(state);
    final portraitSize = isCompactLandscape ? 34.0 : (isCompact ? 42.0 : 50.0);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        MayorSunnyPortrait(size: portraitSize, mood: mood),
        SizedBox(width: isCompact ? 8 : 11),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Flexible(
                    child: Text(
                      l10n.walkthroughMayorName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: const Color(0xFFE65100),
                        fontWeight: FontWeight.w900,
                        fontSize: isCompact ? 10.5 : 11.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  _StepProgressDots(currentStep: step, totalSteps: 3),
                  const SizedBox(width: 5),
                  Text(
                    l10n.walkthroughStageBadge(step + 1, 3),
                    style: TextStyle(
                      color: SolvilleTheme.timberMuted,
                      fontWeight: FontWeight.w800,
                      fontSize: isCompact ? 9.5 : 10.5,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 1),
              Text(
                l10n.walkthroughStageTitle(step),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: SolvilleTheme.timberDark,
                  fontWeight: FontWeight.w900,
                  fontSize: isCompact ? 11.5 : 13.0,
                ),
              ),
              if (!isCompactLandscape) ...<Widget>[
                const SizedBox(height: 1.5),
                Text(
                  l10n.walkthroughStageNarration(
                    step,
                    carryingCrate: state.farmer.carriedCrates.isNotEmpty,
                    stage3SubStep: stage3Sub,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: SolvilleTheme.timberDark.withValues(alpha: 0.86),
                    fontWeight: FontWeight.w600,
                    fontSize: isCompact ? 10.5 : 11.5,
                    height: 1.25,
                  ),
                ),
              ],
              SizedBox(height: isCompactLandscape ? 3 : 5),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2.5,
                    ),
                    decoration: SolvilleTheme.recessedSlotDecoration(radius: 8),
                    child: Text(
                      l10n.walkthroughActionCue(step, stage3SubStep: stage3Sub),
                      style: TextStyle(
                        color: SolvilleTheme.timberDark,
                        fontWeight: FontWeight.w800,
                        fontSize: isCompact ? 10.0 : 10.8,
                      ),
                    ),
                  ),
                  SolvilleButton(
                    key: const ValueKey<String>('walkthrough_show_me_btn'),
                    label: l10n.walkthroughShowMeBtn,
                    tone: SolvilleButtonTone.amber,
                    compact: true,
                    icon: Icons.center_focus_strong_rounded,
                    fontSize: isCompact ? 10.5 : 11.5,
                    padding: EdgeInsets.symmetric(
                      horizontal: isCompact ? 8 : 10,
                      vertical: isCompact ? 3 : 4,
                    ),
                    borderRadius: 9,
                    onPressed: onShowMe,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        Tooltip(
          message: l10n.walkthroughMinimizeTooltip,
          child: InkWell(
            key: const ValueKey<String>('walkthrough_minimize_btn'),
            onTap: onToggleMinimize,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: const Color(0x33795548),
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Icon(
                Icons.keyboard_arrow_up_rounded,
                size: 18,
                color: SolvilleTheme.timberDark,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCelebrationContent(
    AppLocalizations l10n, {
    required bool isCompact,
    required bool isCompactLandscape,
  }) {
    final portraitSize = isCompactLandscape ? 36.0 : (isCompact ? 44.0 : 52.0);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        MayorSunnyPortrait(
          size: portraitSize,
          mood: MayorSunnyMood.celebrating,
        ),
        SizedBox(width: isCompact ? 8 : 11),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.walkthroughCelebrationTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: const Color(0xFFBF360C),
                  fontWeight: FontWeight.w900,
                  fontSize: isCompact ? 12.0 : 13.5,
                ),
              ),
              if (!isCompactLandscape) ...<Widget>[
                const SizedBox(height: 2),
                Text(
                  l10n.walkthroughCelebrationBody,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: SolvilleTheme.timberDark.withValues(alpha: 0.88),
                    fontWeight: FontWeight.w600,
                    fontSize: isCompact ? 10.5 : 11.5,
                    height: 1.25,
                  ),
                ),
              ],
              const SizedBox(height: 5),
              SolvilleButton(
                key: const ValueKey<String>(
                  'walkthrough_celebration_dismiss_btn',
                ),
                label: l10n.walkthroughKeepFarmingBtn,
                tone: SolvilleButtonTone.emerald,
                compact: true,
                icon: Icons.celebration_rounded,
                fontSize: isCompact ? 10.5 : 11.5,
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? 9 : 11,
                  vertical: isCompact ? 3.5 : 4.5,
                ),
                borderRadius: 9,
                onPressed: onDismissCelebration,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMilestoneContent(
    AppLocalizations l10n,
    WalkthroughMilestone milestone, {
    required bool isCompact,
    required bool isCompactLandscape,
  }) {
    final portraitSize = isCompactLandscape ? 34.0 : (isCompact ? 40.0 : 48.0);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        MayorSunnyPortrait(size: portraitSize, mood: MayorSunnyMood.pointing),
        SizedBox(width: isCompact ? 8 : 11),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '${l10n.walkthroughMayorName} • ${l10n.walkthroughMilestoneBadge(milestone)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: const Color(0xFFE65100),
                  fontWeight: FontWeight.w900,
                  fontSize: isCompact ? 10.0 : 11.0,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                l10n.walkthroughMilestoneTitle(milestone),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: SolvilleTheme.timberDark,
                  fontWeight: FontWeight.w900,
                  fontSize: isCompact ? 11.5 : 13.0,
                ),
              ),
              if (!isCompactLandscape) ...<Widget>[
                const SizedBox(height: 1.5),
                Text(
                  l10n.walkthroughMilestoneBody(milestone),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: SolvilleTheme.timberDark.withValues(alpha: 0.85),
                    fontWeight: FontWeight.w600,
                    fontSize: isCompact ? 10.5 : 11.5,
                    height: 1.25,
                  ),
                ),
              ],
              const SizedBox(height: 5),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  SolvilleButton(
                    key: const ValueKey<String>(
                      'walkthrough_milestone_action_btn',
                    ),
                    label: l10n.walkthroughMilestoneActionLabel(milestone),
                    tone: SolvilleButtonTone.primary,
                    compact: true,
                    fontSize: isCompact ? 10.5 : 11.5,
                    padding: EdgeInsets.symmetric(
                      horizontal: isCompact ? 8 : 10,
                      vertical: isCompact ? 3 : 4,
                    ),
                    borderRadius: 9,
                    onPressed: () => onMilestoneAction(milestone),
                  ),
                  SolvilleButton(
                    key: const ValueKey<String>(
                      'walkthrough_milestone_dismiss_btn',
                    ),
                    label: l10n.walkthroughGotItBtn,
                    tone: SolvilleButtonTone.cream,
                    compact: true,
                    fontSize: isCompact ? 10.5 : 11.5,
                    padding: EdgeInsets.symmetric(
                      horizontal: isCompact ? 8 : 10,
                      vertical: isCompact ? 3 : 4,
                    ),
                    borderRadius: 9,
                    onPressed: () => onDismissMilestone(milestone),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        Tooltip(
          message: l10n.walkthroughMinimizeTooltip,
          child: InkWell(
            key: const ValueKey<String>('walkthrough_minimize_btn'),
            onTap: onToggleMinimize,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: const Color(0x33795548),
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Icon(
                Icons.keyboard_arrow_up_rounded,
                size: 18,
                color: SolvilleTheme.timberDark,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MinimizedMayorPill extends StatelessWidget {
  const _MinimizedMayorPill({
    super.key,
    required this.l10n,
    required this.mood,
    required this.isOnboarding,
    required this.onboardingStep,
    required this.onTap,
  });

  final AppLocalizations l10n;
  final MayorSunnyMood mood;
  final bool isOnboarding;
  final int onboardingStep;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: l10n.walkthroughExpandTooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[Color(0xFFFFFFFE), Color(0xFFFFEEBD)],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE65100), width: 1.6),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: SolvilleTheme.cedarDark,
                offset: Offset(0, 2),
                blurRadius: 0,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              MayorSunnyPortrait(size: 24, mood: mood),
              const SizedBox(width: 6),
              Text(
                l10n.walkthroughMayorName,
                style: const TextStyle(
                  color: SolvilleTheme.timberDark,
                  fontWeight: FontWeight.w800,
                  fontSize: 11.0,
                ),
              ),
              if (isOnboarding) ...<Widget>[
                const SizedBox(width: 6),
                _StepProgressDots(
                  currentStep: onboardingStep.clamp(0, 2),
                  totalSteps: 3,
                ),
              ],
              const SizedBox(width: 4),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: SolvilleTheme.timberDark,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepProgressDots extends StatelessWidget {
  const _StepProgressDots({required this.currentStep, required this.totalSteps});

  final int currentStep;
  final int totalSteps;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var i = 0; i < totalSteps; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: 3),
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: i == currentStep ? 14 : 7,
            height: 7,
            decoration: BoxDecoration(
              color: i < currentStep
                  ? SolvilleTheme.meadowGreen
                  : (i == currentStep
                        ? const Color(0xFFE65100)
                        : const Color(0x55795548)),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ],
      ],
    );
  }
}
