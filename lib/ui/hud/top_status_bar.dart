import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/models/catalog.dart';
import '../../domain/models/game_state.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/solville_l10n_extensions.dart';
import '../theme/solville_theme.dart';
import '../view_models/solville_controller.dart';
import '../widgets/solville_buttons.dart';
import '../widgets/solville_icons.dart';
import '../widgets/solville_pill_button.dart';

/// Adaptive centered top HUD displaying Market, Shop, Quest pin, Trophies,
/// Soundscape, Cozy Version / Sun Pass, SFX mute, and Help controls.
class TopStatusBar extends StatelessWidget {
  const TopStatusBar({
    super.key,
    required this.controller,
    required this.onOpenShop,
    required this.onOpenMarket,
    required this.onOpenTrophies,
    required this.onOpenAudio,
    required this.onOpenHelp,
    this.onOpenSunPass,
    this.onToggleJournal,
    this.isJournalExpanded = false,
  });

  final SolvilleController controller;
  final VoidCallback onOpenShop;
  final VoidCallback onOpenMarket;
  final VoidCallback onOpenTrophies;
  final VoidCallback onOpenAudio;
  final VoidCallback onOpenHelp;
  final VoidCallback? onOpenSunPass;
  final VoidCallback? onToggleJournal;
  final bool isJournalExpanded;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = controller.state;
    final booms = state.market.boomProducts;
    final boomEmojis = booms.map(SolvilleCatalog.productEmoji).join(' ');

    return LayoutBuilder(
      builder: (context, constraints) {
        final mediaSize = MediaQuery.sizeOf(context);
        final isMobile =
            constraints.maxWidth < 860 || mediaSize.shortestSide < 600;
        final ultraNarrow = constraints.maxWidth <= 380;
        final compact = constraints.maxWidth < 920 || isMobile;

        final pillPadding = ultraNarrow
            ? const EdgeInsets.symmetric(horizontal: 5.5, vertical: 5.0)
            : (isMobile
                  ? const EdgeInsets.symmetric(horizontal: 7.0, vertical: 5.5)
                  : const EdgeInsets.symmetric(
                      horizontal: 10.0,
                      vertical: 6.5,
                    ));
        final pillRadius = ultraNarrow ? 10.5 : (isMobile ? 11.0 : 14.0);
        final pillFontSize = ultraNarrow ? 10.5 : (isMobile ? 11.0 : 12.5);
        final pillEmojiSize = ultraNarrow ? 11.5 : (isMobile ? 12.5 : 14.0);

        final hasDailyReq =
            state.market.dailyRequest != null &&
            !state.market.dailyRequest!.isCompleted;
        final activeQuest = state.activeQuest;
        final questProg = state.activeQuestProgress;
        final dimSecondary = state.isOnboardingActive;

        final iconSize = ultraNarrow ? 13.5 : (isMobile ? 14.5 : 16.0);
        final bgmIconKind = switch (controller.bgmTrack) {
          BgmTrack.sunnyLullaby => SolvilleIconKind.musicLullaby,
          BgmTrack.morningMeadow => SolvilleIconKind.musicMeadow,
          BgmTrack.cozyRain => SolvilleIconKind.musicRain,
          BgmTrack.twilightFireflies => SolvilleIconKind.sparkleCompost,
          BgmTrack.off => SolvilleIconKind.musicOff,
        };

        final meterDivider = SizedBox(
          width: 1.2,
          height: ultraNarrow ? 18 : 22,
          child: const DecoratedBox(
            decoration: BoxDecoration(
              color: Color(0x446D442B),
              borderRadius: BorderRadius.all(Radius.circular(1)),
            ),
          ),
        );

        final water = state.farmer.waterCharges;
        final isEmptyWater = water == 0;
        final isLowWater = water <= 1;

        final weatherEmoji = switch (state.weather) {
          WeatherType.sunny => '☀️',
          WeatherType.goldenBreeze => '🌤️',
          WeatherType.gentleRain => '🌧️',
        };
        final dayWeatherBg = switch (state.weather) {
          WeatherType.sunny => const Color(0xFFFFF8E1),
          WeatherType.goldenBreeze => const Color(0xFFFFF3E0),
          WeatherType.gentleRain => const Color(0xFFE1F5FE),
        };
        final sunArcColor = state.weather == WeatherType.gentleRain
            ? SolvilleTheme.skyWater
            : Color.lerp(
                const Color(0xFFFFCA28),
                const Color(0xFFE65100),
                state.dayProgress.clamp(0.0, 1.0),
              )!;

        final dayWeatherPill = SolvillePillButton(
          emoji: '',
          label: '',
          customContent: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                'D${state.day}',
                style: TextStyle(
                  color: SolvilleTheme.timberDark,
                  fontWeight: FontWeight.w800,
                  fontSize: pillFontSize,
                ),
              ),
              const SizedBox(width: 2.5),
              Text(
                weatherEmoji,
                style: TextStyle(fontSize: pillEmojiSize),
              ),
            ],
          ),
          tooltip: l10n.hudDayWeatherFull(
            state.day,
            l10n.weatherLabel(state.weather),
          ),
          semanticsLabel: l10n.hudDayWeatherFull(
            state.day,
            l10n.weatherLabel(state.weather),
          ),
          isMeter: true,
          backgroundColor: dayWeatherBg,
          progressValue: state.dayProgress.clamp(0.05, 1.0),
          progressColor: sunArcColor,
          padding: pillPadding,
          borderRadius: pillRadius,
          fontSize: pillFontSize,
          emojiSize: pillEmojiSize,
          onTap: onOpenAudio,
        );

        final menuItems = <Widget>[
          _RollingCoinPill(
            coins: state.coins,
            iconSize: iconSize,
            tooltip: l10n.hudSolsTooltip,
            padding: pillPadding,
            borderRadius: pillRadius,
            fontSize: pillFontSize,
            emojiSize: pillEmojiSize,
            onTap: onOpenShop,
          ),
          SolvillePillButton(
            emoji: '💧',
            leadingIcon: SolvilleIcon(
              kind: SolvilleIconKind.waterCan,
              size: iconSize,
            ),
            label: '$water/${state.maxWaterCharges}',
            tooltip: l10n.hudWaterTooltip,
            isMeter: true,
            highlighted: isLowWater,
            backgroundColor: isEmptyWater
                ? const Color(0xFFFFD8C8)
                : (isLowWater
                      ? const Color(0xFFFFECB3)
                      : const Color(0xFFE1F5FE)),
            borderColor: isEmptyWater
                ? const Color(0xFFD84315)
                : (isLowWater ? const Color(0xFFE65100) : null),
            padding: pillPadding,
            borderRadius: pillRadius,
            fontSize: pillFontSize,
            emojiSize: pillEmojiSize,
            onTap: controller.refillOrFocusWell,
          ),
          if (!isMobile) dayWeatherPill,
          meterDivider,
          _focusWrap(
            SolvillePillButton(
              emoji: '📈',
              leadingIcon: SolvilleIcon(
                kind: SolvilleIconKind.marketChart,
                size: iconSize,
              ),
              label: isMobile ? boomEmojis : l10n.hudMarketCompact(boomEmojis),
              tooltip: l10n.hudMarketCompact(boomEmojis),
              highlighted: state.market.isRushActive,
              badgeEmoji: state.market.expressOrder != null
                  ? '⚡'
                  : (hasDailyReq ? '💌' : null),
              backgroundColor: state.market.isRushActive
                  ? const Color(0xFFFFE082)
                  : const Color(0xFFFFF8E1),
              padding: pillPadding,
              borderRadius: pillRadius,
              fontSize: pillFontSize,
              emojiSize: pillEmojiSize,
              onTap: onOpenMarket,
            ),
            dim: dimSecondary,
          ),
          SolvillePillButton(
            emoji: '🛒',
            leadingIcon: SolvilleIcon(
              kind: SolvilleIconKind.shopBasket,
              size: iconSize,
            ),
            label: l10n.hudShop,
            highlighted: state.shouldSpotlightGloves,
            badgeEmoji: state.shouldSpotlightGloves ? '🧤' : null,
            backgroundColor: state.shouldSpotlightGloves
                ? const Color(0xFFFFE082)
                : const Color(0xFFE8F5E9),
            padding: pillPadding,
            borderRadius: pillRadius,
            fontSize: pillFontSize,
            emojiSize: pillEmojiSize,
            onTap: onOpenShop,
          ),
          if (activeQuest != null && onToggleJournal != null)
            questProg.isReadyToClaim
                ? SolvillePillButton(
                    emoji: '✨',
                    label: l10n
                        .questClaimBtn(activeQuest.rewardCoins)
                        .replaceFirst('✨ ', ''),
                    tooltip: l10n.questClaimBtn(activeQuest.rewardCoins),
                    highlighted: true,
                    backgroundColor: const Color(0xFFFFE082),
                    padding: pillPadding,
                    borderRadius: pillRadius,
                    fontSize: pillFontSize,
                    emojiSize: pillEmojiSize,
                    onTap: () => controller.claimOrFocusActiveQuest(
                      onOpenShop: (_) => onOpenShop(),
                      onOpenMarket: onOpenMarket,
                    ),
                  )
                : SolvillePillButton(
                    emoji: activeQuest.emoji,
                    label:
                        '${activeQuest.stepNumber}/${SolvilleCatalog.quests.length}',
                    tooltip: l10n.questGoalHeader(
                      activeQuest.stepNumber,
                      SolvilleCatalog.quests.length,
                      l10n.questTitle(activeQuest.id),
                    ),
                    highlighted: isJournalExpanded || state.isOnboardingActive,
                    backgroundColor:
                        (isJournalExpanded || state.isOnboardingActive)
                        ? const Color(0xFFFFECB3)
                        : const Color(0xFFFFF8E1),
                    padding: pillPadding,
                    borderRadius: pillRadius,
                    fontSize: pillFontSize,
                    emojiSize: pillEmojiSize,
                    onTap: onToggleJournal!,
                  ),
          _focusWrap(
            SolvillePillButton(
              emoji: '🏆',
              leadingIcon: SolvilleIcon(
                kind: SolvilleIconKind.trophy,
                size: iconSize,
              ),
              label:
                  '${state.unlockedTrophies.length}/${SolvilleCatalog.trophies.length}',
              tooltip: l10n.trophyCabinetTitle(
                state.unlockedTrophies.length,
                SolvilleCatalog.trophies.length,
              ),
              backgroundColor: const Color(0xFFFFECB3),
              padding: pillPadding,
              borderRadius: pillRadius,
              fontSize: pillFontSize,
              emojiSize: pillEmojiSize,
              onTap: onOpenTrophies,
            ),
            dim: dimSecondary,
          ),
          if (isMobile) dayWeatherPill,
          SolvillePillButton(
            emoji: controller.bgmTrack.shortEmoji,
            leadingIcon: SolvilleIcon(kind: bgmIconKind, size: iconSize),
            label: l10n.bgmTrackShortTitle(
              controller.bgmTrack,
              compact: compact,
              isMobile: isMobile,
            ),
            tooltip: l10n.hudHomesteadTooltip,
            backgroundColor: const Color(0xFFE1F5FE),
            padding: pillPadding,
            borderRadius: pillRadius,
            fontSize: pillFontSize,
            emojiSize: pillEmojiSize,
            onTap: onOpenAudio,
          ),
          if (!controller.entitlements.isFullEditionBuild &&
              onOpenSunPass != null)
            _focusWrap(
              SolvillePillButton(
                emoji: controller.entitlements.isPermanentSupporter
                    ? '👑'
                    : '☀️',
                leadingIcon: SolvilleIcon(
                  kind: controller.entitlements.isPermanentSupporter
                      ? SolvilleIconKind.crown
                      : SolvilleIconKind.sunCoin,
                  size: iconSize,
                ),
                label: compact
                    ? (controller.isSunPassActive
                          ? l10n.hudPassShortActive
                          : l10n.hudPassShort)
                    : l10n.entitlementStatusPillText(
                        controller.entitlements,
                        controller.nowUtc,
                      ),
                tooltip: l10n.hudSunPassTooltip,
                backgroundColor: controller.isSunPassActive
                    ? const Color(0xFFFFE082)
                    : const Color(0xFFFFF3E0),
                padding: pillPadding,
                borderRadius: pillRadius,
                fontSize: pillFontSize,
                emojiSize: pillEmojiSize,
                onTap: onOpenSunPass!,
              ),
              dim: dimSecondary,
            ),
          SolvilleIconButton(
            tooltip: controller.sfxEnabled
                ? l10n.hudMuteSfx
                : l10n.hudEnableSfx,
            tone: SolvilleButtonTone.cream,
            size: ultraNarrow ? 32 : 36,
            iconSize: ultraNarrow ? 16 : 18,
            icon: controller.sfxEnabled
                ? Icons.volume_up_rounded
                : Icons.volume_off_rounded,
            onPressed: controller.toggleSfx,
          ),
          SolvilleIconButton(
            tooltip: l10n.hudHelpTooltip,
            tone: SolvilleButtonTone.cream,
            size: ultraNarrow ? 32 : 36,
            iconSize: ultraNarrow ? 16 : 18,
            icon: Icons.help_outline_rounded,
            onPressed: onOpenHelp,
          ),
        ];

        return Padding(
          padding: EdgeInsets.fromLTRB(
            ultraNarrow ? 4 : (isMobile ? 8 : 10),
            isMobile ? 4 : 8,
            ultraNarrow ? 4 : (isMobile ? 8 : 10),
            isMobile ? 2 : 6,
          ),
          child: Align(
            alignment: Alignment.center,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: ultraNarrow ? 4 : (isMobile ? 6 : 8),
                vertical: isMobile ? 4 : 6,
              ),
              decoration: SolvilleTheme.hudBarDecoration(
                radius: isMobile ? 16 : 22,
              ),
              child: isMobile
                  ? _MobileScrollWithFade(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: _withHorizontalSpacing(
                          menuItems,
                          ultraNarrow ? 2.5 : 3.5,
                        ),
                      ),
                    )
                  : Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: menuItems,
                    ),
            ),
          ),
        );
      },
    );
  }

  Widget _focusWrap(Widget child, {required bool dim}) {
    return AnimatedOpacity(
      opacity: dim ? 0.55 : 1.0,
      duration: const Duration(milliseconds: 220),
      child: child,
    );
  }

  List<Widget> _withHorizontalSpacing(List<Widget> children, double gap) {
    final result = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        result.add(SizedBox(width: gap));
      }
      result.add(children[i]);
    }
    return result;
  }
}

class _MobileScrollWithFade extends StatefulWidget {
  const _MobileScrollWithFade({required this.child});

  final Widget child;

  @override
  State<_MobileScrollWithFade> createState() => _MobileScrollWithFadeState();
}

class _MobileScrollWithFadeState extends State<_MobileScrollWithFade> {
  final ScrollController _scrollController = ScrollController();
  bool _showLeftFade = false;
  bool _showRightFade = false;
  bool _syncScheduled = false;

  @override
  void initState() {
    super.initState();
    _scheduleSync();
  }

  @override
  void didUpdateWidget(covariant _MobileScrollWithFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    _scheduleSync();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scheduleSync() {
    if (_syncScheduled) return;
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      _syncFades();
    });
  }

  void _syncFades() {
    if (!mounted || !_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final showLeft = pos.pixels > 4.0;
    final showRight = pos.maxScrollExtent - pos.pixels > 4.0;
    if (showLeft != _showLeftFade || showRight != _showRightFade) {
      setState(() {
        _showLeftFade = showLeft;
        _showRightFade = showRight;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: <Widget>[
        NotificationListener<ScrollNotification>(
          onNotification: (_) {
            _syncFades();
            return false;
          },
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (_) {
              _scheduleSync();
              return false;
            },
            child: SingleChildScrollView(
              controller: _scrollController,
              scrollDirection: Axis.horizontal,
              child: widget.child,
            ),
          ),
        ),
        if (_showLeftFade)
          const Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 16,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: <Color>[Color(0xF0FFF4D6), Color(0x00FFF4D6)],
                  ),
                ),
              ),
            ),
          ),
        if (_showRightFade)
          const Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: 22,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerRight,
                    end: Alignment.centerLeft,
                    colors: <Color>[Color(0xF5FFF3D0), Color(0x00FFF3D0)],
                  ),
                ),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 14,
                    color: Color(0xBB6D442B),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Animated rolling coin meter that smoothly counts up/down, pops briefly on
/// coin gain, and floats a fleeting `+N` emerald/gold chip without shifting HUD width.
class _RollingCoinPill extends StatefulWidget {
  const _RollingCoinPill({
    required this.coins,
    required this.iconSize,
    required this.tooltip,
    required this.padding,
    required this.borderRadius,
    required this.fontSize,
    required this.emojiSize,
    required this.onTap,
  });

  final int coins;
  final double iconSize;
  final String tooltip;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final double fontSize;
  final double emojiSize;
  final VoidCallback onTap;

  @override
  State<_RollingCoinPill> createState() => _RollingCoinPillState();
}

class _RollingCoinPillState extends State<_RollingCoinPill>
    with TickerProviderStateMixin {
  late final AnimationController _rollController;
  late final AnimationController _deltaController;
  late int _fromCoins;
  late int _toCoins;
  int _deltaAmount = 0;

  @override
  void initState() {
    super.initState();
    _fromCoins = widget.coins;
    _toCoins = widget.coins;
    _rollController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
      value: 1.0,
    );
    _deltaController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1050),
    )..addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _deltaAmount = 0);
      }
    });
  }

  int get _currentDisplayedCoins {
    final t = Curves.easeOutCubic.transform(_rollController.value);
    return (_fromCoins + (_toCoins - _fromCoins) * t).round();
  }

  @override
  void didUpdateWidget(covariant _RollingCoinPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.coins != oldWidget.coins) {
      final diff = widget.coins - oldWidget.coins;
      _fromCoins = _currentDisplayedCoins;
      _toCoins = widget.coins;
      _rollController.forward(from: 0.0);
      if (diff > 0) {
        _deltaAmount = _deltaController.isAnimating
            ? (_deltaAmount + diff)
            : diff;
        _deltaController.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _rollController.dispose();
    _deltaController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        AnimatedBuilder(
          animation: Listenable.merge(<Listenable>[
            _rollController,
            _deltaController,
          ]),
          builder: (context, _) {
            final displayed = _currentDisplayedCoins;
            final deltaT = _deltaController.value;
            final popScale = (_deltaAmount > 0 && _deltaController.isAnimating && deltaT < 0.30)
                ? 1.0 + 0.10 * math.sin((deltaT / 0.30) * math.pi)
                : 1.0;
            return Transform.scale(
              scale: popScale,
              child: SolvillePillButton(
                emoji: '☀️',
                leadingIcon: SolvilleIcon(
                  kind: SolvilleIconKind.sunCoin,
                  size: widget.iconSize,
                ),
                label: '$displayed',
                tooltip: widget.tooltip,
                isMeter: true,
                highlighted: _deltaAmount > 0 && _deltaController.isAnimating && deltaT < 0.35,
                backgroundColor: const Color(0xFFFFF8E1),
                padding: widget.padding,
                borderRadius: widget.borderRadius,
                fontSize: widget.fontSize,
                emojiSize: widget.emojiSize,
                onTap: widget.onTap,
              ),
            );
          },
        ),
        if (_deltaAmount > 0)
          Positioned(
            top: -7,
            right: -2,
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _deltaController,
                builder: (context, child) {
                  final t = _deltaController.value;
                  final opacity = t < 0.15
                      ? (t / 0.15)
                      : (t > 0.65 ? (1.0 - (t - 0.65) / 0.35) : 1.0);
                  return Opacity(
                    opacity: opacity.clamp(0.0, 1.0),
                    child: Transform.translate(
                      offset: Offset(0, -6.0 * Curves.easeOut.transform(t)),
                      child: child,
                    ),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[Color(0xFF66BB6A), Color(0xFF2E7D32)],
                    ),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: const Color(0xFFFFE082),
                      width: 1.2,
                    ),
                    boxShadow: const <BoxShadow>[
                      BoxShadow(
                        color: Color(0x441B5E20),
                        blurRadius: 3,
                        offset: Offset(0, 1.5),
                      ),
                    ],
                  ),
                  child: Text(
                    '+$_deltaAmount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 9.5,
                      height: 1.05,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
