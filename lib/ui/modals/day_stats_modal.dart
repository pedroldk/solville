import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/models/catalog.dart';
import '../../domain/models/market_state.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/community_l10n.dart';
import '../../l10n/solville_l10n_extensions.dart';
import '../theme/solville_theme.dart';
import '../view_models/solville_controller.dart';
import '../widgets/solville_buttons.dart';
import '../widgets/solville_dialog_shell.dart';
import '../widgets/solville_icons.dart';
import 'share_postcard_modal.dart';

/// Playful, kid-friendly End-of-Day Stats modal showing the new Day number,
/// current piggy-bank Sols, harvest totals, funny farm award, and today's Market Boom forecast.
class DayStatsModal extends StatelessWidget {
  const DayStatsModal({super.key, required this.controller});

  final SolvilleController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context);
        final state = controller.state;
        final completedDay = math.max(1, state.day - 1);
        final awardIndex = (completedDay - 1) % 4;
        final funnyClucks =
            3 +
            controller.lastDayCratesHarvested * 2 +
            controller.lastDayWeedsCleared +
            completedDay;
        final boomProducts = ProductId.values
            .where((id) => state.market.trendFor(id) == MarketTrend.boom)
            .toList();
        final dailyReq = state.market.dailyRequest;
        final hasDailyReq = dailyReq != null && !dailyReq.isCompleted;

        return SolvilleDialogShell(
          emoji: '🌅',
          leadingIcon: const SolvilleIcon(
            kind: SolvilleIconKind.sunrise,
            size: 22,
          ),
          title: l10n.dayStatsTitle(state.day),
          maxWidth: 460,
          maxHeight: 640,
          shrinkWrap: true,
          footer: Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 11),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final shareBtn = SolvilleButton(
                  tone: SolvilleButtonTone.sky,
                  compact: true,
                  icon: Icons.share_rounded,
                  label: l10n.communityShareDayRecapBtn,
                  onPressed: () {
                    controller.playModalChime(opening: true);
                    showDialog<void>(
                      context: context,
                      barrierColor: const Color(0x7A24160E),
                      builder: (_) => SharePostcardModal(
                        controller: controller,
                      ),
                    );
                  },
                );
                final continueBtn = SolvilleButton(
                  tone: SolvilleButtonTone.emerald,
                  expand: true,
                  fontSize: 15.0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  label: l10n.dayStatsContinueBtn(state.day),
                  onPressed: () => Navigator.of(context).pop(),
                );
                if (constraints.maxWidth < 300) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      shareBtn,
                      const SizedBox(height: 6),
                      continueBtn,
                    ],
                  );
                }
                return Row(
                  children: <Widget>[
                    shareBtn,
                    const SizedBox(width: 8),
                    Expanded(child: continueBtn),
                  ],
                );
              },
            ),
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
            children: <Widget>[
              Text(
                l10n.dayStatsSubtitle(completedDay),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: SolvilleTheme.timberDark,
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 5),
              Center(
                child: SolvilleBadge(
                  label: l10n.weatherLabel(state.weather),
                  color: state.weather.name == 'gentleRain'
                      ? const Color(0xFFE1F5FE)
                      : const Color(0xFFFFF8E1),
                  borderColor: state.weather.name == 'gentleRain'
                      ? const Color(0x660288D1)
                      : const Color(0x78795548),
                  fontSize: 12,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3.5,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // Celebratory sunrise shimmer award banner
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0.0, end: 1.0),
                duration: const Duration(milliseconds: 195),
                curve: Curves.easeOutCubic,
                builder: (context, t, child) {
                  final shimmerCenter = -1.2 + 2.4 * t;
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment(shimmerCenter - 0.6, -0.4),
                        end: Alignment(shimmerCenter + 0.6, 0.6),
                        colors: const <Color>[
                          Color(0xFFFFF3C4),
                          Color(0xFFFFFBE6),
                          Color(0xFFFFE57F),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: const Color(0xFFE65100),
                        width: 1.8,
                      ),
                      boxShadow: const <BoxShadow>[
                        BoxShadow(
                          color: Color(0xFFC47B00),
                          offset: Offset(0, 2.5),
                          blurRadius: 0,
                        ),
                        BoxShadow(
                          color: Color(0x40FFB300),
                          offset: Offset(0, 4),
                          blurRadius: 5,
                        ),
                      ],
                    ),
                    child: child,
                  );
                },
                child: Column(
                  children: <Widget>[
                    Text(
                      l10n.dayStatsFunnyAwardTitle(awardIndex),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: SolvilleTheme.timberDark,
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      l10n.dayStatsFunnyAwardBody(awardIndex),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: SolvilleTheme.timberDark.withValues(alpha: 0.85),
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              LayoutBuilder(
                builder: (context, constraints) {
                  final twoCol = constraints.maxWidth >= 250;
                  final piggyTile = _DayStatTile(
                    emoji: '☀️',
                    leading: const SolvilleIcon(
                      kind: SolvilleIconKind.sunCoin,
                      size: 20,
                    ),
                    label: l10n.dayStatsPiggyBankLabel,
                    value: '☀️ ${state.coins}',
                    badgeText: l10n.dayStatsTodayPlus(
                      controller.lastDayCoinsEarned,
                    ),
                    backgroundColor: const Color(0xFFFFF8E1),
                    popDelayFactor: 0.0,
                  );
                  final harvestTile = _DayStatTile(
                    emoji: '🧺',
                    leading: const SolvilleIcon(
                      kind: SolvilleIconKind.barnCrate,
                      size: 20,
                    ),
                    label: l10n.dayStatsHarvestedLabel,
                    value: '${state.totalCratesHarvested}',
                    badgeText: '+${controller.lastDayCratesHarvested}',
                    backgroundColor: const Color(0xFFE8F5E9),
                    popDelayFactor: 0.15,
                  );

                  if (twoCol) {
                    return IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Expanded(child: piggyTile),
                          const SizedBox(width: 10),
                          Expanded(child: harvestTile),
                        ],
                      ),
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      piggyTile,
                      const SizedBox(height: 10),
                      harvestTile,
                    ],
                  );
                },
              ),
              if (boomProducts.isNotEmpty || hasDailyReq) ...<Widget>[
                const SizedBox(height: 8),
                SolvilleMenuCard(
                  color: const Color(0xFFFFF3E0),
                  borderColor: const Color(0xFFE65100),
                  highlighted: true,
                  radius: 14,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          const SolvilleIcon(
                            kind: SolvilleIconKind.marketStall,
                            size: 14,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              l10n.marketTodayPricesHeading,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: SolvilleTheme.timberDark,
                                fontWeight: FontWeight.w800,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 6,
                        runSpacing: 5,
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          if (boomProducts.isNotEmpty)
                            SolvilleBadge(
                              label:
                                  '${boomProducts.map(SolvilleCatalog.productEmoji).join(' ')} ${l10n.marketTrendLabel(MarketTrend.boom)}',
                              color: const Color(0xFFFFD54F),
                              borderColor: const Color(0xFFE65100),
                              textColor: const Color(0xFFBF360C),
                              fontSize: 11.5,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              borderRadius: 9,
                            ),
                          if (hasDailyReq)
                            SolvilleBadge(
                              label:
                                  '💌 ${SolvilleCatalog.productEmoji(dailyReq.product)} ×${dailyReq.requiredCount} (+${dailyReq.bonusReward}☀️)',
                              color: const Color(0xFFFFF8E1),
                              borderColor: const Color(0x78795548),
                              fontSize: 11.5,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              borderRadius: 9,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: SolvilleTheme.cardDecoration(
                  color: SolvilleTheme.warmCream,
                  radius: 14,
                ),
                child: Text(
                  l10n.dayStatsFunnyCounterLabel(funnyClucks),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: SolvilleTheme.timberDark,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: controller.toggleDailyFamilyActivity,
                child: SolvilleMenuCard(
                  color: controller.isDailyFamilyActivityCompleted
                      ? const Color(0xFFE8F5E9)
                      : const Color(0xFFF3FAEF),
                  borderColor: controller.isDailyFamilyActivityCompleted
                      ? const Color(0xFF43A047)
                      : null,
                  radius: 14,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: <Widget>[
                      Text(
                        controller.isDailyFamilyActivityCompleted
                            ? '✅'
                            : '👨‍👩‍👧‍👦',
                        style: const TextStyle(fontSize: 18),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              l10n.familyTogetherHeading,
                              style: const TextStyle(
                                color: SolvilleTheme.timberDark,
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                              ),
                            ),
                            Text(
                              l10n.familyTogetherPrompt(
                                controller.dailyFamilyActivityPromptIndex,
                              ),
                              style: TextStyle(
                                color: SolvilleTheme.timberDark.withValues(
                                  alpha: 0.82,
                                ),
                                fontWeight: FontWeight.w700,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: SolvilleBadge(
                          label: controller.isDailyFamilyActivityCompleted
                              ? l10n.familyTogetherDoneLabel
                              : l10n.familyTogetherTapHint,
                          color: controller.isDailyFamilyActivityCompleted
                              ? const Color(0xFFC8E6C9)
                              : SolvilleTheme.parchment,
                          borderColor: controller.isDailyFamilyActivityCompleted
                              ? const Color(0xFF43A047)
                              : const Color(0x78795548),
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DayStatTile extends StatelessWidget {
  const _DayStatTile({
    required this.emoji,
    required this.label,
    required this.value,
    required this.badgeText,
    required this.backgroundColor,
    this.leading,
    this.popDelayFactor = 0.0,
  });

  final String emoji;
  final Widget? leading;
  final String label;
  final String value;
  final String badgeText;
  final Color backgroundColor;
  final double popDelayFactor;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 190),
      curve: Curves.easeOutBack,
      builder: (context, rawT, child) {
        final localT = popDelayFactor <= 0.0
            ? rawT
            : ((rawT - popDelayFactor) / (1.0 - popDelayFactor)).clamp(
                0.0,
                1.2,
              );
        final scale = 0.90 + 0.10 * localT;
        return Opacity(
          opacity: localT.clamp(0.0, 1.0),
          child: Transform.scale(scale: scale, child: child),
        );
      },
      child: SolvilleMenuCard(
        color: backgroundColor,
        radius: 16,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SolvilleIconMedallion(
              size: 38,
              highlighted: true,
              backgroundColor: Color.lerp(backgroundColor, Colors.white, 0.5)!,
              child:
                  leading ?? Text(emoji, style: const TextStyle(fontSize: 20)),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: SolvilleTheme.timberDark.withValues(alpha: 0.8),
                fontWeight: FontWeight.w800,
                fontSize: 11.5,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: SolvilleTheme.timberDark,
                fontWeight: FontWeight.w900,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 5),
            SolvilleBadge(
              label: badgeText,
              color: SolvilleTheme.parchment,
              borderColor: const Color(0x55795548),
              fontSize: 11,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            ),
          ],
        ),
      ),
    );
  }
}
