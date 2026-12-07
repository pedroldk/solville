import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/services/walkthrough_progress_store.dart';
import '../../domain/models/catalog.dart';
import '../../domain/models/game_state.dart';
import '../../domain/models/grid_pos.dart';
import '../../domain/models/solville_toast.dart';
import '../../domain/models/tile_state.dart';
import '../../domain/simulation/farm_simulation_engine.dart';
import '../../game/solville_game.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/solville_l10n_extensions.dart';
import '../hud/bottom_tool_dock.dart';
import '../hud/game_viewport_surface.dart';
import '../hud/top_status_bar.dart';
import '../modals/day_stats_modal.dart';
import '../modals/help_modal.dart';
import '../modals/homestead_modal.dart';
import '../modals/market_and_barn_modal.dart';
import '../modals/shop_modal.dart';
import '../modals/sun_pass_modal.dart';
import '../modals/trophy_cabinet_modal.dart';
import '../theme/solville_theme.dart';
import '../view_models/solville_controller.dart';
import '../widgets/mayor_sunny_guide_card.dart';
import '../widgets/solville_buttons.dart';
import '../widgets/solville_pill_button.dart';

/// Root playable screen combining the Flame 2.5D Isometric Diorama and adaptive
/// Flutter HUD overlays.
///
/// Uses [RepaintBoundary] layers to isolate the 60fps Flame canvas from HUD
/// widget rebuilds.
class SolvilleScreen extends StatefulWidget {
  const SolvilleScreen({super.key, required this.controller});

  final SolvilleController controller;

  @override
  State<SolvilleScreen> createState() => _SolvilleScreenState();
}

class _SolvilleScreenState extends State<SolvilleScreen>
    with WidgetsBindingObserver {
  late final SolvilleGame _game;
  late bool _questPinCollapsed;
  bool _isDayStatsOpen = false;
  final ValueNotifier<bool> _isTrayOpenNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<int> _dismissTrayNotifier = ValueNotifier<int>(0);
  AppLocalizations? _lastSyncedL10n;
  final WalkthroughProgressStore _walkthroughStore = WalkthroughProgressStore();
  Set<WalkthroughMilestone> _dismissedMilestones = <WalkthroughMilestone>{};
  bool _walkthroughMinimized = false;
  bool _showWalkthroughCelebration = false;
  bool _onboardingCelebrated = false;
  late int _prevOnboardingStep;

  void _handleTutorialReplayed() {
    unawaited(_walkthroughStore.resetAll());
    if (mounted) {
      setState(() {
        _questPinCollapsed = false;
        _walkthroughMinimized = false;
        _showWalkthroughCelebration = false;
        _onboardingCelebrated = false;
        _prevOnboardingStep = widget.controller.state.onboardingStep;
        _dismissedMilestones = <WalkthroughMilestone>{};
      });
    }
  }

  Future<void> _loadWalkthroughProgress() async {
    final dismissed = await _walkthroughStore.loadDismissedMilestones();
    final celebrated = await _walkthroughStore.loadOnboardingCelebrated();
    if (!mounted) return;
    setState(() {
      _dismissedMilestones = dismissed;
      _onboardingCelebrated = celebrated;
    });
  }

  void _handleWalkthroughControllerSync() {
    if (!mounted) return;
    final currentStep = widget.controller.state.onboardingStep;
    if (_prevOnboardingStep < 3 && currentStep >= 3 && !_onboardingCelebrated) {
      _prevOnboardingStep = currentStep;
      _onboardingCelebrated = true;
      unawaited(_walkthroughStore.setOnboardingCelebrated(true));
      setState(() {
        _showWalkthroughCelebration = true;
        _walkthroughMinimized = false;
      });
      return;
    }
    _prevOnboardingStep = currentStep;
  }

  GridPos? _findWalkthroughTile(
    bool Function(TileState tile, GridPos pos) predicate,
  ) {
    final state = widget.controller.state;
    for (var y = 1; y < state.gridSize; y++) {
      for (var x = 0; x < state.gridSize; x++) {
        final pos = GridPos(x, y);
        if (predicate(state.tileAt(pos), pos)) return pos;
      }
    }
    return null;
  }

  void _handleWalkthroughShowMe() {
    final controller = widget.controller;
    final state = controller.state;
    controller.notifyUserGestureForAudio();
    if (state.onboardingStep == 0) {
      controller.selectTool(ToolMode.smart);
      final target =
          _findWalkthroughTile((t, _) => t.crop != null && t.crop!.isRipe) ??
          const GridPos(4, 3);
      controller.inspectTile(target);
      controller.onRequestFocusTile?.call(target);
    } else if (state.onboardingStep == 1) {
      controller.inspectTile(FarmSimulationEngine.marketStallPos);
      controller.onRequestFocusTile?.call(
        FarmSimulationEngine.marketStallPos,
      );
    } else if (state.onboardingStep == 2) {
      controller.selectTool(ToolMode.smart);
      final target =
          _findWalkthroughTile(
            (t, _) =>
                t.crop != null &&
                !t.crop!.isRipe &&
                t.moisture < 0.72 &&
                t.structure == StructureType.none,
          ) ??
          _findWalkthroughTile(
            (t, _) =>
                t.ground == GroundType.soil &&
                t.crop == null &&
                t.structure == StructureType.none,
          ) ??
          _findWalkthroughTile(
            (t, _) =>
                t.structure == StructureType.none &&
                t.landmark == LandmarkKind.none &&
                t.crop == null &&
                (t.ground == GroundType.weeds || t.ground == GroundType.grass),
          ) ??
          const GridPos(6, 3);
      controller.inspectTile(target);
      controller.onRequestFocusTile?.call(target);
    }
  }

  void _dismissMilestone(WalkthroughMilestone milestone) {
    setState(() {
      _dismissedMilestones = <WalkthroughMilestone>{
        ..._dismissedMilestones,
        milestone,
      };
    });
    unawaited(_walkthroughStore.markMilestoneDismissed(milestone));
  }

  void _handleMilestoneAction(WalkthroughMilestone milestone) {
    _dismissMilestone(milestone);
    switch (milestone) {
      case WalkthroughMilestone.marketOrders:
        _openMarket();
      case WalkthroughMilestone.shopUpgrades:
        _openShopTab(0);
      case WalkthroughMilestone.animalsAndKettle:
      case WalkthroughMilestone.islandExpansion:
        _openShopTab(2);
    }
  }

  void _dismissCelebration() {
    setState(() => _showWalkthroughCelebration = false);
    unawaited(_walkthroughStore.setOnboardingCelebrated(true));
  }

  void _dismissTray() {
    if (!_isTrayOpenNotifier.value) return;
    _dismissTrayNotifier.value++;
    _isTrayOpenNotifier.value = false;
  }

  bool _handleGlobalKeyEvent(KeyEvent event) {
    if (!mounted || event is! KeyDownEvent) return false;
    if (event.logicalKey == LogicalKeyboardKey.escape &&
        _isTrayOpenNotifier.value &&
        (ModalRoute.of(context)?.isCurrent ?? true)) {
      _dismissTray();
      return true;
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_handleGlobalKeyEvent);
    _questPinCollapsed =
        !widget.controller.state.isOnboardingActive &&
        widget.controller.state.claimedQuestsCount >= 3;
    _prevOnboardingStep = widget.controller.state.onboardingStep;
    widget.controller.addListener(_handleWalkthroughControllerSync);
    unawaited(_loadWalkthroughProgress());
    _game = SolvilleGame(controller: widget.controller);
    widget.controller.onRequestOpenMarketModal = _openMarket;
    widget.controller.onRequestOpenHomesteadModal = _openAudioAndHomestead;
    widget.controller.onRequestOpenSunPassModal = _openSunPass;
    widget.controller.onRequestOpenDayStatsModal = _openDayStats;
    widget.controller.onTutorialReplayed = _handleTutorialReplayed;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleGlobalKeyEvent);
    widget.controller.removeListener(_handleWalkthroughControllerSync);
    _isTrayOpenNotifier.dispose();
    _dismissTrayNotifier.dispose();
    if (identical(widget.controller.onRequestOpenMarketModal, _openMarket)) {
      widget.controller.onRequestOpenMarketModal = null;
    }
    if (identical(
      widget.controller.onRequestOpenHomesteadModal,
      _openAudioAndHomestead,
    )) {
      widget.controller.onRequestOpenHomesteadModal = null;
    }
    if (identical(widget.controller.onRequestOpenSunPassModal, _openSunPass)) {
      widget.controller.onRequestOpenSunPassModal = null;
    }
    if (identical(
      widget.controller.onRequestOpenDayStatsModal,
      _openDayStats,
    )) {
      widget.controller.onRequestOpenDayStatsModal = null;
    }
    if (identical(
      widget.controller.onTutorialReplayed,
      _handleTutorialReplayed,
    )) {
      widget.controller.onTutorialReplayed = null;
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Auto-save cleanly and pause/resume BGM across lifecycle states, keeping
    // desktop music playing when the window merely loses focus (inactive).
    final isDesktop =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.macOS ||
            defaultTargetPlatform == TargetPlatform.linux);
    switch (state) {
      case AppLifecycleState.inactive:
        if (!isDesktop) {
          widget.controller.onAppBackgrounded();
        }
        unawaited(widget.controller.saveNow(showToast: false));
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        widget.controller.onAppBackgrounded();
        unawaited(widget.controller.saveNow(showToast: false));
      case AppLifecycleState.resumed:
        if (!kIsWeb &&
            (defaultTargetPlatform == TargetPlatform.android ||
                defaultTargetPlatform == TargetPlatform.iOS)) {
          unawaited(
            SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
          );
        }
        widget.controller.onAppResumed();
    }
  }

  void _openShop() => _openShopTab(0);

  void _openShopTab(int initialTab) {
    _dismissTray();
    widget.controller.playModalChime(opening: true);
    showDialog<void>(
      context: context,
      barrierColor: const Color(0x7A24160E),
      builder: (_) => ShopModal(
        controller: widget.controller,
        initialTab: initialTab,
      ),
    ).whenComplete(() {
      if (!mounted) return;
      widget.controller.playModalChime(opening: false);
    });
  }

  void _openMarket() {
    _dismissTray();
    widget.controller.playModalChime(opening: true);
    showDialog<void>(
      context: context,
      barrierColor: const Color(0x7A24160E),
      builder: (_) => MarketAndBarnModal(controller: widget.controller),
    ).whenComplete(() {
      if (!mounted) return;
      widget.controller.playModalChime(opening: false);
    });
  }

  void _openTrophies() {
    _dismissTray();
    widget.controller.playModalChime(opening: true);
    showDialog<void>(
      context: context,
      barrierColor: const Color(0x7A24160E),
      builder: (_) => TrophyCabinetModal(controller: widget.controller),
    ).whenComplete(() {
      if (!mounted) return;
      widget.controller.playModalChime(opening: false);
    });
  }

  void _openAudioAndHomestead() {
    _dismissTray();
    widget.controller.playModalChime(opening: true);
    showDialog<void>(
      context: context,
      barrierColor: const Color(0x7A24160E),
      builder: (_) => HomesteadAndAudioModal(controller: widget.controller),
    ).whenComplete(() {
      if (!mounted) return;
      widget.controller.playModalChime(opening: false);
    });
  }

  void _openHelp() {
    _dismissTray();
    widget.controller.playModalChime(opening: true);
    showDialog<void>(
      context: context,
      barrierColor: const Color(0x7A24160E),
      builder: (_) => HelpAndControlsModal(controller: widget.controller),
    ).whenComplete(() {
      if (!mounted) return;
      widget.controller.playModalChime(opening: false);
    });
  }

  void _openSunPass() {
    _dismissTray();
    widget.controller.playModalChime(opening: true);
    showDialog<void>(
      context: context,
      barrierColor: const Color(0x7A24160E),
      builder: (_) => SunPassModal(controller: widget.controller),
    ).whenComplete(() {
      if (!mounted) return;
      widget.controller.playModalChime(opening: false);
    });
  }

  void _openDayStats() {
    if (!mounted || _isDayStatsOpen) return;
    _dismissTray();
    _isDayStatsOpen = true;
    widget.controller.playModalChime(opening: true);
    final wasAlreadyPaused = widget.controller.isPaused;
    if (!wasAlreadyPaused) {
      widget.controller.togglePause();
    }
    showDialog<void>(
      context: context,
      barrierColor: const Color(0x7A24160E),
      builder: (_) => DayStatsModal(controller: widget.controller),
    ).whenComplete(() {
      if (!mounted) return;
      _isDayStatsOpen = false;
      widget.controller.playModalChime(opening: false);
      if (!wasAlreadyPaused && widget.controller.isPaused) {
        widget.controller.togglePause();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          widget.controller.handleBackNavigation();
        }
      },
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            // 1. 2.5D Isometric Flame Diorama isolated in its own RepaintBoundary
            RepaintBoundary(child: GameViewportSurface(game: _game)),

            // 1b. Tap-outside-to-dismiss barrier active only when a dock tray is open
            ValueListenableBuilder<bool>(
              valueListenable: _isTrayOpenNotifier,
              builder: (context, isTrayOpen, _) {
                if (!isTrayOpen) return const SizedBox.shrink();
                return Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: _dismissTray,
                  ),
                );
              },
            ),

            // 2. Safe-area responsive HUD overlays with separate top/bottom RepaintBoundaries
            SafeArea(
              child: ListenableBuilder(
                listenable: widget.controller,
                builder: (context, _) {
                  final l10n = AppLocalizations.of(context);
                  if (!identical(_lastSyncedL10n, l10n)) {
                    _lastSyncedL10n = l10n;
                    widget.controller.syncLocalizedWorldLabels(
                      spotlightHarvest: l10n.spotlightHarvest,
                      spotlightSell: l10n.spotlightSell,
                      spotlightPlant: l10n.spotlightPlant,
                      spotlightStepDig: l10n.spotlightStepDig,
                      spotlightStepPlant: l10n.spotlightStepPlant,
                      spotlightStepWater: l10n.spotlightStepWater,
                      landmarkHomestead: l10n.landmarkHomesteadPill,
                      landmarkRefill: l10n.landmarkRefillPill,
                      landmarkBarn: l10n.landmarkBarnPill,
                    );
                  }
                    final toastData = widget.controller.toast;
                    final toast = toastData != null
                        ? l10n.resolveToast(toastData)
                        : widget.controller.toastMessage;
                    final state = widget.controller.state;
                    final express = state.market.expressOrder;
                    final dailyReq = state.market.dailyRequest;
                    final showDailyReq =
                        dailyReq != null && !dailyReq.isCompleted;
                    final activeQuest = state.activeQuest;
                    final questProg = state.activeQuestProgress;
                    final isCompactScreen =
                        MediaQuery.sizeOf(context).shortestSide < 600 ||
                        MediaQuery.sizeOf(context).width < 860;
                    final showEventBadges =
                        express != null ||
                        showDailyReq ||
                        state.market.isRushActive ||
                        state.comboStreak >= 2;

                    final viewportW =
                        MediaQuery.sizeOf(context).width -
                        MediaQuery.paddingOf(context).horizontal;
                    final compactQuestMaxWidth = math.max(
                      200.0,
                      math.min(420.0, viewportW - 24),
                    );

                    Widget buildQuestPill({required bool compact}) {
                      if (activeQuest == null) return const SizedBox.shrink();
                      final radius = compact ? 12.0 : 16.0;
                      final isOnboarding = state.isOnboardingActive;
                      return ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: compact
                              ? compactQuestMaxWidth
                              : double.infinity,
                        ),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              stops: const <double>[0.0, 0.16, 1.0],
                              colors: questProg.isReadyToClaim
                                  ? const <Color>[
                                      Color(0xFFFFFDF0),
                                      Color(0xFFFFF3C4),
                                      Color(0xFFFFE082),
                                    ]
                                  : (isOnboarding
                                        ? const <Color>[
                                            Color(0xFFFFFFFE),
                                            Color(0xFFFFFAEB),
                                            Color(0xFFFFEEBD),
                                          ]
                                        : const <Color>[
                                            Color(0xFFFFFFFE),
                                            Color(0xFFFFFBF0),
                                            Color(0xFFFFF0CF),
                                          ]),
                            ),
                            borderRadius: BorderRadius.circular(radius),
                            border: Border.all(
                              color:
                                  (questProg.isReadyToClaim || isOnboarding)
                                  ? const Color(0xFFE65100)
                                  : const Color(0xFF6D442B),
                              width: 1.9,
                            ),
                            boxShadow: const <BoxShadow>[
                              BoxShadow(
                                color: SolvilleTheme.cedarDark,
                                offset: Offset(0, 2.8),
                                blurRadius: 0,
                              ),
                              BoxShadow(
                                color: Color(0x2E261412),
                                offset: Offset(0, 5),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                          child: Material(
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(radius),
                            clipBehavior: Clip.antiAlias,
                            child: Stack(
                              children: <Widget>[
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                Flexible(
                                  child: InkWell(
                                    onTap: () => widget.controller
                                        .claimOrFocusActiveQuest(
                                          onOpenShop: _openShopTab,
                                          onOpenMarket: _openMarket,
                                        ),
                                    child: Padding(
                                      padding: compact
                                          ? const EdgeInsets.fromLTRB(
                                              7,
                                              4,
                                              4,
                                              4,
                                            )
                                          : const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 6,
                                            ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: <Widget>[
                                          SolvilleIconMedallion(
                                            size: compact ? 26 : 34,
                                            highlighted:
                                                questProg.isReadyToClaim,
                                            child: Text(
                                              activeQuest.emoji,
                                              style: TextStyle(
                                                fontSize: compact ? 13.5 : 17,
                                              ),
                                            ),
                                          ),
                                          SizedBox(width: compact ? 5 : 8),
                                          Flexible(
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: <Widget>[
                                                if (!compact && isOnboarding)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                          bottom: 2,
                                                        ),
                                                    child: Text(
                                                      l10n.tutorialMayorBadge,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        color: Color(
                                                          0xFFE65100,
                                                        ),
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        fontSize: 10.5,
                                                      ),
                                                    ),
                                                  ),
                                                Text(
                                                  compact
                                                      ? '${activeQuest.stepNumber}/${SolvilleCatalog.quests.length}: ${l10n.questTitle(activeQuest.id)}'
                                                      : l10n.questGoalHeader(
                                                          activeQuest
                                                              .stepNumber,
                                                          SolvilleCatalog
                                                              .quests
                                                              .length,
                                                          l10n.questTitle(
                                                            activeQuest.id,
                                                          ),
                                                        ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: SolvilleTheme
                                                        .timberDark,
                                                    fontWeight: FontWeight.w900,
                                                    fontSize: compact
                                                        ? 11
                                                        : 12.5,
                                                  ),
                                                ),
                                                Text(
                                                  l10n.questHint(
                                                    activeQuest.id,
                                                  ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: SolvilleTheme
                                                        .timberDark
                                                        .withValues(
                                                          alpha: 0.78,
                                                        ),
                                                    fontWeight: FontWeight.w600,
                                                    fontSize: compact
                                                        ? 10.0
                                                        : 11.0,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          SizedBox(width: compact ? 6 : 8),
                                          Container(
                                            padding: EdgeInsets.symmetric(
                                              horizontal: compact ? 7 : 10,
                                              vertical: compact ? 3 : 4,
                                            ),
                                            decoration: questProg.isReadyToClaim
                                                ? BoxDecoration(
                                                    gradient:
                                                        const LinearGradient(
                                                          begin: Alignment
                                                              .topCenter,
                                                          end: Alignment
                                                              .bottomCenter,
                                                          colors: <Color>[
                                                            Color(0xFF66BB6A),
                                                            Color(0xFF2E7D32),
                                                          ],
                                                        ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          10,
                                                        ),
                                                    border: Border.all(
                                                      color: const Color(
                                                        0xFF144418,
                                                      ),
                                                      width: 1.3,
                                                    ),
                                                    boxShadow: const <BoxShadow>[
                                                      BoxShadow(
                                                        color: Color(
                                                          0xFF1B5E20,
                                                        ),
                                                        offset: Offset(0, 2.0),
                                                        blurRadius: 0,
                                                      ),
                                                    ],
                                                  )
                                                : SolvilleTheme.recessedSlotDecoration(
                                                    radius: 10,
                                                  ),
                                            child: Text(
                                              questProg.isReadyToClaim
                                                  ? l10n.questClaimBtn(
                                                      activeQuest.rewardCoins,
                                                    )
                                                  : (compact
                                                        ? '${questProg.current}/${questProg.required} 👇'
                                                        : '${questProg.current}/${questProg.required} • +${activeQuest.rewardCoins}☀️ • ${l10n.tutorialShowMeBtn}'),
                                              style: TextStyle(
                                                color: questProg.isReadyToClaim
                                                    ? Colors.white
                                                    : SolvilleTheme.timberDark,
                                                fontWeight: FontWeight.w900,
                                                fontSize: compact ? 10 : 11.5,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: EdgeInsets.only(
                                    right: compact ? 5 : 7,
                                  ),
                                  child: SolvilleIconButton(
                                    tooltip: l10n.hudHideExtra,
                                    tone: SolvilleButtonTone.cream,
                                    icon: Icons.expand_less_rounded,
                                    size: compact ? 28 : 30,
                                    iconSize: compact ? 15 : 17,
                                    borderRadius: compact ? 14 : 15,
                                    onPressed: () => setState(() {
                                      _questPinCollapsed = true;
                                    }),
                                  ),
                                ),
                                  ],
                                ),
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  bottom: 0,
                                  child: SizedBox(
                                    height: 2.5,
                                    child: LinearProgressIndicator(
                                      value: (questProg.current /
                                              math.max(1, questProg.required))
                                          .clamp(0.0, 1.0),
                                      backgroundColor: const Color(0x286D442B),
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        questProg.isReadyToClaim
                                            ? SolvilleTheme.meadowGreen
                                            : SolvilleTheme.sunGold,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }

                    final compactBadgePad = isCompactScreen
                        ? const EdgeInsets.symmetric(horizontal: 8, vertical: 3)
                        : const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          );
                    final badgeRadius = isCompactScreen ? 12.0 : 14.0;
                    final badgeFontSize = isCompactScreen ? 11.0 : 11.5;

                    final eventBadgeWidgets = <Widget>[
                      if (showDailyReq)
                        SolvillePillButton(
                          emoji: '',
                          label:
                              '💌 ${SolvilleCatalog.productEmoji(dailyReq.product)} ${dailyReq.deliveredCount}/${dailyReq.requiredCount} +${dailyReq.bonusReward}☀️',
                          backgroundColor: const Color(0xFFFFF8E1),
                          padding: compactBadgePad,
                          borderRadius: badgeRadius,
                          fontSize: badgeFontSize,
                          emojiSize: badgeFontSize + 1,
                          onTap: _openMarket,
                        ),
                      if (express != null)
                        Builder(
                          builder: (context) {
                            final isUrgent = express.remainingSeconds <= 15.0;
                            return SolvillePillButton(
                              emoji: '',
                              label:
                                  '⚡ ${SolvilleCatalog.productEmoji(express.product)} ${express.deliveredCount}/${express.requiredCount} +${express.bonusCoins}☀️ • ${express.remainingSeconds.ceil()}s',
                              highlighted: true,
                              backgroundColor: isUrgent
                                  ? const Color(0xFFFFD8C8)
                                  : const Color(0xFFFFF3E0),
                              borderColor: isUrgent
                                  ? const Color(0xFFD84315)
                                  : const Color(0xFFE65100),
                              progressValue: express.progressFraction,
                              progressColor: isUrgent
                                  ? const Color(0xFFD84315)
                                  : SolvilleTheme.sunGold,
                              padding: compactBadgePad,
                              borderRadius: badgeRadius,
                              fontSize: badgeFontSize,
                              emojiSize: badgeFontSize + 1,
                              onTap: _openMarket,
                            );
                          },
                        ),
                      if (state.market.isRushActive)
                        SolvilleBadge(
                          label:
                              '${l10n.hudRushBadge} ${state.market.rushSecondsRemaining.ceil()}s',
                          color: const Color(0xFFFFE082),
                          borderColor: const Color(0xFFE65100),
                          padding: compactBadgePad,
                          borderRadius: badgeRadius,
                          fontSize: badgeFontSize,
                        ),
                      if (state.comboStreak >= 2)
                        _ComboStreakBadge(
                          streak: state.comboStreak,
                          timerFraction: (state.comboTimer / 8.5).clamp(
                            0.0,
                            1.0,
                          ),
                          padding: compactBadgePad,
                          borderRadius: badgeRadius,
                          fontSize: badgeFontSize,
                        ),
                    ];

                    final showQuestRow =
                        !_questPinCollapsed && activeQuest != null;
                    final activeMilestone =
                        WalkthroughProgressStore.nextEligibleMilestone(
                          state,
                          _dismissedMilestones,
                        );
                    final showWalkthroughGuide =
                        state.isOnboardingActive ||
                        _showWalkthroughCelebration ||
                        activeMilestone != null;
                    final showPauseBanner =
                        widget.controller.isPaused &&
                        !_isDayStatsOpen &&
                        (ModalRoute.of(context)?.isCurrent ?? true);
                    final toastTone = _toastToneFor(toastData?.kind);

                    return Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Flexible(
                          child: RepaintBoundary(
                            child: SingleChildScrollView(
                              physics: const ClampingScrollPhysics(),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  TopStatusBar(
                                    controller: widget.controller,
                                    onOpenShop: _openShop,
                                    onOpenMarket: _openMarket,
                                    onOpenTrophies: _openTrophies,
                                    onOpenAudio: _openAudioAndHomestead,
                                    onOpenHelp: _openHelp,
                                    onOpenSunPass: _openSunPass,
                                    isJournalExpanded: !_questPinCollapsed,
                                    onToggleJournal: () => setState(() {
                                      _questPinCollapsed = !_questPinCollapsed;
                                    }),
                                  ),
                                  if (isCompactScreen &&
                                      (showQuestRow || showEventBadges))
                                    _TopHudSlideFadeIn(
                                      key: ValueKey<String>(
                                        'compact-subrow-$showQuestRow-${activeQuest?.id ?? 'none'}',
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                          top: 2,
                                          left: 8,
                                          right: 8,
                                        ),
                                        child: Align(
                                          alignment: Alignment.center,
                                          child: SingleChildScrollView(
                                            scrollDirection: Axis.horizontal,
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: <Widget>[
                                                if (showQuestRow)
                                                  buildQuestPill(compact: true),
                                                for (var i = 0;
                                                    i < eventBadgeWidgets.length;
                                                    i++)
                                                  Padding(
                                                    padding: EdgeInsets.only(
                                                      left:
                                                          (showQuestRow || i > 0)
                                                          ? 5
                                                          : 0,
                                                    ),
                                                    child: eventBadgeWidgets[i],
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (!isCompactScreen && showQuestRow)
                                    _TopHudSlideFadeIn(
                                      key: ValueKey<String>(
                                        'quest-row-${activeQuest.id}',
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                          top: 4,
                                          left: 10,
                                          right: 10,
                                        ),
                                        child: ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxWidth: 680,
                                          ),
                                          child: buildQuestPill(compact: false),
                                        ),
                                      ),
                                    ),
                                  if (!isCompactScreen && showEventBadges)
                                    _TopHudSlideFadeIn(
                                      key: const ValueKey<String>(
                                        'event-badges-desktop',
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                          top: 4,
                                          left: 12,
                                          right: 12,
                                        ),
                                        child: Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          alignment: WrapAlignment.center,
                                          children: eventBadgeWidgets,
                                        ),
                                      ),
                                    ),
                                  if (showWalkthroughGuide)
                                    Padding(
                                      padding: EdgeInsets.only(
                                        top: isCompactScreen ? 3 : 5,
                                        left: 10,
                                        right: 10,
                                      ),
                                      child: MayorSunnyGuideCard(
                                        state: state,
                                        isMinimized: _walkthroughMinimized,
                                        showCelebration:
                                            _showWalkthroughCelebration,
                                        activeMilestone: activeMilestone,
                                        onToggleMinimize: () {
                                          widget.controller.playUiTap();
                                          setState(() {
                                            _walkthroughMinimized =
                                                !_walkthroughMinimized;
                                          });
                                        },
                                        onShowMe: _handleWalkthroughShowMe,
                                        onDismissCelebration:
                                            _dismissCelebration,
                                        onMilestoneAction:
                                            _handleMilestoneAction,
                                        onDismissMilestone: _dismissMilestone,
                                      ),
                                    ),
                                  if (showPauseBanner)
                                    _TopHudSlideFadeIn(
                                      key: const ValueKey<String>('pause-banner'),
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                          top: 6,
                                          left: 12,
                                          right: 12,
                                        ),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 5,
                                          ),
                                          decoration:
                                              SolvilleTheme.hudBarDecoration(
                                                radius: 18,
                                              ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: <Widget>[
                                              const Text(
                                                '⏸️',
                                                style: TextStyle(fontSize: 15),
                                              ),
                                              const SizedBox(width: 8),
                                              SolvilleButton(
                                                label: '▶',
                                                tone: SolvilleButtonTone.emerald,
                                                compact: true,
                                                borderRadius: 11,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 12,
                                                      vertical: 4,
                                                    ),
                                                onPressed: widget
                                                    .controller
                                                    .togglePause,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (toast != null)
                                    _SemanticToastBanner(
                                      key: ValueKey<String>(
                                        'toast-${toastTone.name}-$toast',
                                      ),
                                      message: toast,
                                      tone: toastTone,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Flexible(
                          child: RepaintBoundary(
                            child: SingleChildScrollView(
                              physics: const ClampingScrollPhysics(),
                              child: BottomToolDock(
                                controller: widget.controller,
                                game: _game,
                                onOpenShop: _openShop,
                                onTrayVisibilityChanged: (isOpen) {
                                  _isTrayOpenNotifier.value = isOpen;
                                },
                                dismissTraySignal: _dismissTrayNotifier,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopHudSlideFadeIn extends StatelessWidget {
  const _TopHudSlideFadeIn({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      builder: (context, t, animChild) {
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, -6.0 * (1.0 - t)),
            child: animChild,
          ),
        );
      },
      child: child,
    );
  }
}

enum _ToastTone { celebration, warning, info }

_ToastTone _toastToneFor(SolvilleToastKind? kind) {
  if (kind == null) return _ToastTone.info;
  switch (kind) {
    case SolvilleToastKind.trophyUnlocked:
    case SolvilleToastKind.questRewardClaimed:
    case SolvilleToastKind.tutorialComplete:
    case SolvilleToastKind.expandedIsle:
    case SolvilleToastKind.lifetimePassActivated:
    case SolvilleToastKind.goldenHarvest:
    case SolvilleToastKind.villageRushStarted:
    case SolvilleToastKind.expressOrderComplete:
    case SolvilleToastKind.landmarkDiscovered:
      return _ToastTone.celebration;
    case SolvilleToastKind.needCoinsSeedLicense:
    case SolvilleToastKind.needCoinsForUpgrade:
    case SolvilleToastKind.needCoinsForSeed:
    case SolvilleToastKind.needCoinsForCompost:
    case SolvilleToastKind.needCoinsForFeed:
    case SolvilleToastKind.needCoinsForBuild:
    case SolvilleToastKind.handsFull:
    case SolvilleToastKind.stallFull:
    case SolvilleToastKind.actionQueueFull:
    case SolvilleToastKind.pathBlocked:
      return _ToastTone.warning;
    default:
      return _ToastTone.info;
  }
}

class _SemanticToastBanner extends StatelessWidget {
  const _SemanticToastBanner({
    super.key,
    required this.message,
    required this.tone,
  });

  final String message;
  final _ToastTone tone;

  @override
  Widget build(BuildContext context) {
    final BoxDecoration decoration;
    final Widget? leading;
    final Color textColor;

    switch (tone) {
      case _ToastTone.celebration:
        decoration = BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: <double>[0.0, 0.25, 1.0],
            colors: <Color>[
              Color(0xFFFFFDE7),
              Color(0xFFFFE57F),
              Color(0xFFFFCA28),
            ],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE65100), width: 2.1),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0xFFB35600),
              offset: Offset(0, 3),
              blurRadius: 0,
            ),
            BoxShadow(
              color: Color(0x66FFCA28),
              offset: Offset(0, 4),
              blurRadius: 10,
              spreadRadius: 1,
            ),
          ],
        );
        leading = const Text('✨', style: TextStyle(fontSize: 14));
        textColor = SolvilleTheme.timberDark;
      case _ToastTone.warning:
        decoration = BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[Color(0xFFFFFBF7), Color(0xFFFFE4D2)],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFD84315), width: 1.9),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0xFF9C2507),
              offset: Offset(0, 2.5),
              blurRadius: 0,
            ),
            BoxShadow(
              color: Color(0x28D84315),
              offset: Offset(0, 4),
              blurRadius: 6,
            ),
          ],
        );
        leading = const Icon(
          Icons.info_outline_rounded,
          size: 16,
          color: Color(0xFFD84315),
        );
        textColor = const Color(0xFF5D1B09);
      case _ToastTone.info:
        decoration = SolvilleTheme.hudBarDecoration(radius: 18);
        leading = null;
        textColor = SolvilleTheme.timberDark;
    }

    final pill = IgnorePointer(
      child: Semantics(
        liveRegion: true,
        child: Padding(
          padding: const EdgeInsets.only(top: 6, left: 16, right: 16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: decoration,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (leading != null) ...<Widget>[
                    leading,
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      message,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: textColor,
                        fontWeight: tone == _ToastTone.celebration
                            ? FontWeight.w900
                            : FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  if (tone == _ToastTone.celebration) ...<Widget>[
                    const SizedBox(width: 6),
                    const Text('✨', style: TextStyle(fontSize: 14)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (tone == _ToastTone.celebration) {
      return TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 360),
        curve: Curves.elasticOut,
        builder: (context, t, child) {
          return Opacity(
            opacity: t.clamp(0.0, 1.0),
            child: Transform.scale(scale: 0.86 + 0.14 * t, child: child),
          );
        },
        child: pill,
      );
    }

    if (tone == _ToastTone.warning) {
      return TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        builder: (context, t, child) {
          final nudgeX = math.sin(t * math.pi * 3.0) * (1.0 - t) * 5.0;
          return Opacity(
            opacity: t.clamp(0.0, 1.0),
            child: Transform.translate(offset: Offset(nudgeX, 0), child: child),
          );
        },
        child: pill,
      );
    }

    return _TopHudSlideFadeIn(child: pill);
  }
}

class _ComboStreakBadge extends StatelessWidget {
  const _ComboStreakBadge({
    required this.streak,
    required this.timerFraction,
    required this.padding,
    required this.borderRadius,
    required this.fontSize,
  });

  final int streak;
  final double timerFraction;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final (
      String icon,
      Color bgColor,
      Color borderColor,
      Color textColor,
      Color barColor,
    ) = streak >= 6
        ? (
            '🔥',
            const Color(0xFFFFE082),
            const Color(0xFFE65100),
            const Color(0xFFBF360C),
            const Color(0xFFE65100),
          )
        : (streak >= 4
              ? (
                  '🌟',
                  const Color(0xFFFFF59D),
                  const Color(0xFFF57F17),
                  const Color(0xFF4E342E),
                  const Color(0xFFF57F17),
                )
              : (
                  '✨',
                  const Color(0xFFE8F5E9),
                  const Color(0xFF2E7D32),
                  const Color(0xFF1B5E20),
                  const Color(0xFF2E7D32),
                ));

    final topTint = Color.lerp(bgColor, Colors.white, 0.45)!;

    return TweenAnimationBuilder<double>(
      key: ValueKey<int>(streak),
      tween: Tween<double>(begin: 1.24, end: 1.0),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutBack,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[topTint, bgColor],
          ),
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(color: borderColor, width: 1.4),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x163E2723),
              offset: Offset(0, 1.5),
              blurRadius: 2,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(
            (borderRadius - 1.2).clamp(0.0, 100.0),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              Padding(
                padding: padding,
                child: Text(
                  '$icon $streak×',
                  maxLines: 1,
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.w900,
                    fontSize: fontSize,
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: SizedBox(
                  height: 2.5,
                  child: LinearProgressIndicator(
                    value: timerFraction,
                    backgroundColor: const Color(0x226D442B),
                    valueColor: AlwaysStoppedAnimation<Color>(barColor),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
