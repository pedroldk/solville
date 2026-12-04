import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/models/catalog.dart';
import '../../domain/models/game_state.dart';
import '../../domain/models/market_state.dart';
import '../../domain/models/tile_state.dart';
import '../../game/solville_game.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/solville_l10n_extensions.dart';
import '../theme/solville_theme.dart';
import '../view_models/solville_controller.dart';
import '../widgets/solville_buttons.dart';
import '../widgets/solville_icons.dart';
import '../widgets/solville_pill_button.dart';

enum _ActiveTray { none, seeds, build, tools }

/// Zen-first adaptive bottom dock for Android, Web & Desktop:
/// - Unified 5-button dock (Smart, Seeds, Build, Manual Tools, Sweep) + compact
///   camera re-center button across all screen sizes.
/// - Seed, Build, and Manual Tool trays open only on tap and auto-close on
///   selection, outside tap, or Escape key so the diorama stays uncluttered.
/// - Live Tile Inspector Pill appears only when a tile is actively inspected.
class BottomToolDock extends StatefulWidget {
  const BottomToolDock({
    super.key,
    required this.controller,
    required this.game,
    required this.onOpenShop,
    this.onTrayVisibilityChanged,
    this.dismissTraySignal,
  });

  final SolvilleController controller;
  final SolvilleGame game;
  final VoidCallback onOpenShop;
  final ValueChanged<bool>? onTrayVisibilityChanged;
  final Listenable? dismissTraySignal;

  @override
  State<BottomToolDock> createState() => _BottomToolDockState();
}

class _BottomToolDockState extends State<BottomToolDock> {
  _ActiveTray _activeTray = _ActiveTray.none;

  @override
  void initState() {
    super.initState();
    widget.dismissTraySignal?.addListener(_handleExternalDismiss);
  }

  @override
  void didUpdateWidget(covariant BottomToolDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.dismissTraySignal, widget.dismissTraySignal)) {
      oldWidget.dismissTraySignal?.removeListener(_handleExternalDismiss);
      widget.dismissTraySignal?.addListener(_handleExternalDismiss);
    }
  }

  @override
  void dispose() {
    widget.dismissTraySignal?.removeListener(_handleExternalDismiss);
    super.dispose();
  }

  void _handleExternalDismiss() {
    _closeTray();
  }

  void _setTray(_ActiveTray next) {
    if (_activeTray == next) return;
    final wasOpen = _activeTray != _ActiveTray.none;
    final isOpen = next != _ActiveTray.none;
    setState(() => _activeTray = next);
    if (wasOpen != isOpen) {
      widget.onTrayVisibilityChanged?.call(isOpen);
    }
  }

  void _closeTray() => _setTray(_ActiveTray.none);

  void _toggleTray(_ActiveTray tray) {
    _setTray(_activeTray == tray ? _ActiveTray.none : tray);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final controller = widget.controller;
    final game = widget.game;
    final mediaSize = MediaQuery.sizeOf(context);
    final isMobile = mediaSize.shortestSide < 600;
    final isCompact = mediaSize.width < 860 || isMobile;
    final state = controller.state;
    final showTray = _activeTray != _ActiveTray.none;
    final maxTrayHeight = math
        .min(220.0, mediaSize.height * 0.36)
        .clamp(120.0, 220.0);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        isCompact ? 6 : 10,
        0,
        isCompact ? 6 : 10,
        isCompact ? 4 : 10,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // Row 0: Slim Live Tile Inspector Pill (hidden while a tray is open)
          if (!showTray)
            _TileInspectorPill(
              controller: controller,
              hideOnActionQueue: isCompact,
            ),

          // Row 1: Action Queue status pill only when tasks are queued
          if (!showTray && state.actionQueue.isNotEmpty)
            _DockSlideFadeIn(
              key: const ValueKey<String>('action-queue-pill'),
              child: Padding(
                padding: EdgeInsets.only(bottom: isCompact ? 4 : 6),
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: isCompact ? 9 : 12,
                    vertical: isCompact ? 4 : 5,
                  ),
                  decoration: SolvilleTheme.hudBarDecoration(radius: 20),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        l10n.dockQueuedCount(state.actionQueue.length),
                        style: TextStyle(
                          color: SolvilleTheme.timberDark,
                          fontWeight: FontWeight.w800,
                          fontSize: isCompact ? 11.5 : 12.5,
                        ),
                      ),
                      const SizedBox(width: 8),
                      SolvilleIconButton(
                        tone: SolvilleButtonTone.cream,
                        icon: Icons.undo_rounded,
                        size: isCompact ? 25 : 27,
                        iconSize: isCompact ? 14 : 15,
                        borderRadius: 9,
                        onPressed: controller.undoLastQueuedAction,
                      ),
                      const SizedBox(width: 5),
                      SolvilleButton(
                        label: l10n.dockClear,
                        tone: SolvilleButtonTone.coral,
                        compact: true,
                        fontSize: 11.0,
                        borderRadius: 10,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        onPressed: controller.clearActionQueue,
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Row 1b: Contextual One-Tap Quick-Action Strip (hidden when tray open)
          if (!showTray)
            _QuickActionStrip(
              controller: controller,
              isCompact: isCompact,
              isMobile: isMobile,
            ),

          // Row 2: Unified Pop-Up Tray (Seeds, Build, or Manual Tools)
          if (showTray)
            _DockSlideFadeIn(
              key: ValueKey<_ActiveTray>(_activeTray),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: switch (_activeTray) {
                  _ActiveTray.seeds => _SeedSelectorStrip(
                    controller: controller,
                    maxHeight: maxTrayHeight,
                    onOpenShop: () {
                      _closeTray();
                      widget.onOpenShop();
                    },
                    onCloseTray: _closeTray,
                  ),
                  _ActiveTray.build => _BuildSelectorStrip(
                    controller: controller,
                    maxHeight: maxTrayHeight,
                    onCloseTray: _closeTray,
                  ),
                  _ActiveTray.tools => _ManualToolsTray(
                    controller: controller,
                    maxHeight: maxTrayHeight,
                    onClose: _closeTray,
                  ),
                  _ActiveTray.none => const SizedBox.shrink(),
                },
              ),
            ),

          // Row 3: Unified 5-Button Zen Dock + Camera Re-center Icon
          _buildUnifiedDock(l10n, controller, state, game, isMobile: isMobile),
        ],
      ),
    );
  }

  Widget _buildUnifiedDock(
    AppLocalizations l10n,
    SolvilleController controller,
    GameState state,
    SolvilleGame game, {
    required bool isMobile,
  }) {
    final isManualActive =
        state.activeTool == ToolMode.dig ||
        state.activeTool == ToolMode.water ||
        state.activeTool == ToolMode.compost ||
        state.activeTool == ToolMode.remove;

    final (
      String manualEmoji,
      String manualLabel,
      SolvilleIconKind manualIconKind,
    ) = switch (state.activeTool) {
      ToolMode.water => ('🪣', l10n.toolWater, SolvilleIconKind.waterCan),
      ToolMode.compost => (
        '✨',
        l10n.toolCompost,
        SolvilleIconKind.sparkleCompost,
      ),
      ToolMode.remove => ('🌿', l10n.toolRemove, SolvilleIconKind.leafUntill),
      _ => ('⛏️', l10n.toolDig, SolvilleIconKind.trowel),
    };

    final isSeedsSelected =
        state.activeTool == ToolMode.seed || _activeTray == _ActiveTray.seeds;
    final isBuildSelected =
        state.activeTool == ToolMode.build || _activeTray == _ActiveTray.build;
    final isManualSelected = isManualActive || _activeTray == _ActiveTray.tools;
    final isSweepSelected = controller.paintSweepMode;
    final hasBoomingUnlockedCrop = state.unlockedSeeds.any(
      (id) =>
          SolvilleCatalog.crops.containsKey(id) &&
          state.market.trendFor(id) == MarketTrend.boom,
    );
    final showHotkeys = !isMobile;

    Widget wrapOnboardingTool(Widget child, {required bool isSelected}) {
      return AnimatedOpacity(
        opacity: (state.isOnboardingActive && !isSelected) ? 0.65 : 1.0,
        duration: const Duration(milliseconds: 200),
        child: child,
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
          decoration: isSweepSelected
              ? SolvilleTheme.hudBarDecoration(radius: 20).copyWith(
                  border: Border.all(
                    color: const Color(0xFF2E7D32),
                    width: 2.2,
                  ),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      color: Color(0xFF1B5E20),
                      offset: Offset(0, 3),
                      blurRadius: 0,
                    ),
                    BoxShadow(
                      color: Color(0x6643A047),
                      blurRadius: 10,
                      spreadRadius: 1.5,
                    ),
                  ],
                )
              : SolvilleTheme.hudBarDecoration(radius: 20),
          child: Row(
            children: <Widget>[
              Expanded(
                child: _ToolSlotButton(
                  hotkey: '1',
                  showHotkey: showHotkeys,
                  compact: true,
                  emoji: '🖐️',
                  customIcon: const SolvilleIcon(
                    kind: SolvilleIconKind.smartHand,
                    size: 18,
                  ),
                  label: l10n.toolSmart,
                  selected:
                      state.activeTool == ToolMode.smart &&
                      _activeTray == _ActiveTray.none,
                  onTap: () {
                    controller.selectTool(ToolMode.smart);
                    _closeTray();
                  },
                ),
              ),
              Expanded(
                child: wrapOnboardingTool(
                  _ToolSlotButton(
                    hotkey: '3',
                    showHotkey: showHotkeys,
                    compact: true,
                    emoji: SolvilleCatalog.productEmoji(state.selectedSeed),
                    label: l10n.toolSeed,
                    cornerBadge: hasBoomingUnlockedCrop ? '🔥' : null,
                    selected: isSeedsSelected,
                    onTap: () {
                      controller.selectTool(ToolMode.seed);
                      _toggleTray(_ActiveTray.seeds);
                    },
                  ),
                  isSelected: isSeedsSelected,
                ),
              ),
              Expanded(
                child: wrapOnboardingTool(
                  _ToolSlotButton(
                    hotkey: '6',
                    showHotkey: showHotkeys,
                    compact: true,
                    emoji: '🔨',
                    customIcon: const SolvilleIcon(
                      kind: SolvilleIconKind.hammer,
                      size: 18,
                    ),
                    label: l10n.toolBuild,
                    selected: isBuildSelected,
                    onTap: () {
                      controller.selectTool(ToolMode.build);
                      _toggleTray(_ActiveTray.build);
                    },
                  ),
                  isSelected: isBuildSelected,
                ),
              ),
              Expanded(
                child: wrapOnboardingTool(
                  _ToolSlotButton(
                    hotkey: '2',
                    showHotkey: showHotkeys,
                    compact: true,
                    emoji: manualEmoji,
                    customIcon: SolvilleIcon(kind: manualIconKind, size: 18),
                    label: manualLabel,
                    selected: isManualSelected,
                    onTap: () {
                      controller.playUiTap();
                      _toggleTray(_ActiveTray.tools);
                    },
                  ),
                  isSelected: isManualSelected,
                ),
              ),
              Expanded(
                child: wrapOnboardingTool(
                  _ToolSlotButton(
                    hotkey: 'S',
                    showHotkey: showHotkeys,
                    compact: true,
                    isToggleMode: true,
                    tooltip: l10n.dockSweepTooltip,
                    icon: Icons.gesture_rounded,
                    customIcon: const SolvilleIcon(
                      kind: SolvilleIconKind.sweepBrush,
                      size: 18,
                    ),
                    label: l10n.dockSweepLabel,
                    selected: isSweepSelected,
                    onTap: controller.togglePaintSweepMode,
                  ),
                  isSelected: isSweepSelected,
                ),
              ),
              const SizedBox(width: 3),
              SolvilleIconButton(
                tooltip: l10n.adaptiveCenterCameraTooltip(isMobile: isMobile),
                tone: SolvilleButtonTone.cream,
                icon: Icons.my_location_rounded,
                size: isMobile ? 38 : 40,
                iconSize: 19,
                borderRadius: 13,
                onPressed: game.centerCameraOnFarmer,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DockSlideFadeIn extends StatelessWidget {
  const _DockSlideFadeIn({super.key, required this.child});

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
            offset: Offset(0, 8.0 * (1.0 - t)),
            child: animChild,
          ),
        );
      },
      child: child,
    );
  }
}

class _ManualToolsTray extends StatelessWidget {
  const _ManualToolsTray({
    required this.controller,
    required this.maxHeight,
    required this.onClose,
  });

  final SolvilleController controller;
  final double maxHeight;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = controller.state;
    final active = state.activeTool;
    final readyHarvests = state.readyHarvestCount;
    final thirstyPlots = state.thirstyPlotCount;

    final tools = <(ToolMode, String, String)>[
      (ToolMode.dig, '⛏️', l10n.toolDig),
      (ToolMode.water, '🪣', l10n.toolWater),
      (
        ToolMode.compost,
        '✨',
        '${l10n.toolCompost} (${SolvilleCatalog.compostCost}☀️)',
      ),
      (ToolMode.remove, '🌿', '${l10n.toolRemove} (${l10n.toolRemoveSub})'),
    ];

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 560, maxHeight: maxHeight),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 10, 10),
        decoration: SolvilleTheme.hudBarDecoration(radius: 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const SolvilleIcon(kind: SolvilleIconKind.trowel, size: 15),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${l10n.toolDig} / ${l10n.toolWater} / ${l10n.toolRemove}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: SolvilleTheme.timberDark,
                        fontWeight: FontWeight.w900,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  SolvilleIconButton(
                    tone: SolvilleButtonTone.coral,
                    icon: Icons.close_rounded,
                    size: 30,
                    iconSize: 16,
                    borderRadius: 15,
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).closeButtonTooltip,
                    onPressed: () {
                      controller.playUiTap();
                      onClose();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: <Widget>[
                  for (final (mode, emoji, label) in tools)
                    SolvilleChip(
                      selected: active == mode,
                      label: '$emoji $label',
                      onTap: () {
                        controller.selectTool(mode);
                        onClose();
                      },
                    ),
                ],
              ),
              if (readyHarvests > 0 || thirstyPlots > 0) ...<Widget>[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: <Widget>[
                    if (readyHarvests > 0)
                      SolvillePillButton(
                        emoji: '🌾',
                        label: l10n.dockHarvestRipe(readyHarvests),
                        backgroundColor: const Color(0xFFE8F5E9),
                        borderRadius: 14,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        fontSize: 11.5,
                        onTap: () {
                          controller.playUiTap();
                          controller.queueAllReadyHarvests();
                          onClose();
                        },
                      ),
                    if (thirstyPlots > 0)
                      SolvillePillButton(
                        emoji: '💧',
                        label: l10n.dockWaterDry(thirstyPlots),
                        backgroundColor: const Color(0xFFE1F5FE),
                        borderRadius: 14,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        fontSize: 11.5,
                        onTap: () {
                          controller.playUiTap();
                          controller.queueAllThirstyPlots();
                          onClose();
                        },
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SeedSelectorStrip extends StatelessWidget {
  const _SeedSelectorStrip({
    required this.controller,
    required this.maxHeight,
    required this.onOpenShop,
    required this.onCloseTray,
  });

  final SolvilleController controller;
  final double maxHeight;
  final VoidCallback onOpenShop;
  final VoidCallback onCloseTray;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = controller.state;
    final unlockedCrops = SolvilleCatalog.crops.values
        .where(
          (c) =>
              state.unlockedSeeds.contains(c.id) ||
              (state.trialSeeds[c.id] ?? 0) > 0,
        )
        .toList();
    final hasLocked = SolvilleCatalog.crops.values.any(
      (c) => !state.unlockedSeeds.contains(c.id),
    );

    final chips = <Widget>[
      for (final crop in unlockedCrops)
        Builder(
          builder: (context) {
            final trialCount = state.trialSeeds[crop.id] ?? 0;
            final hasTrial = trialCount > 0;
            final isSunPassLocked =
                crop.requiresSunPass && !controller.isSunPassActive;
            final needsUnlock = !state.unlockedSeeds.contains(crop.id);
            final canAfford =
                hasTrial ||
                (!isSunPassLocked &&
                    !needsUnlock &&
                    state.coins >= crop.seedCost);
            final isBoom = state.market.trendFor(crop.id) == MarketTrend.boom;
            final isOrdered =
                state.market.expressOrder?.product == crop.id ||
                (state.market.dailyRequest != null &&
                    !state.market.dailyRequest!.isCompleted &&
                    state.market.dailyRequest!.product == crop.id);
            final isHotDemand = isBoom || isOrdered;
            final chipBg = (isSunPassLocked || needsUnlock) && hasTrial
                ? const Color(0xFFE8F5E9)
                : (isSunPassLocked
                      ? const Color(0xFFFFF3E0)
                      : (isHotDemand
                            ? const Color(0xFFFFF3C4)
                            : (!canAfford
                                  ? const Color(0xFFF3ECE0)
                                  : SolvilleTheme.parchment)));
            final demandTag = isBoom
                ? (isOrdered ? ' 🔥💌' : ' 🔥')
                : (isOrdered ? ' 💌' : '');
            final growCue = '⏱️${crop.growthSeconds.round()}s';
            final chipLabel = hasTrial && (isSunPassLocked || needsUnlock)
                ? '${crop.emoji} ${l10n.productShortName(crop.id)} 🎁$trialCount • $growCue$demandTag'
                : (isSunPassLocked
                      ? '${l10n.dockSeedLockedLabel(crop.emoji, l10n.productShortName(crop.id))} • $growCue$demandTag'
                      : (hasTrial
                            ? '${crop.emoji} ${l10n.productShortName(crop.id)} ${crop.seedCost}☀️ • $growCue • 🎁$trialCount$demandTag'
                            : '${crop.emoji} ${l10n.productShortName(crop.id)} ${crop.seedCost}☀️ • $growCue$demandTag'));
            final chip = SolvilleChip(
              selected: state.selectedSeed == crop.id,
              highlighted: isHotDemand && canAfford,
              backgroundColor: chipBg,
              label: chipLabel,
              onTap: () {
                controller.selectSeed(crop.id);
                onCloseTray();
              },
            );
            if (!canAfford && !isSunPassLocked) {
              return Opacity(opacity: 0.58, child: chip);
            }
            return chip;
          },
        ),
      if (hasLocked)
        SolvilleChip(
          selected: false,
          unselectedTone: SolvilleButtonTone.emerald,
          label: l10n.dockUnlockSeeds,
          onTap: onOpenShop,
        ),
    ];

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 560, maxHeight: maxHeight),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 10, 10),
        decoration: SolvilleTheme.hudBarDecoration(radius: 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const SolvilleIcon(kind: SolvilleIconKind.seeds, size: 15),
                  const SizedBox(width: 6),
                  Text(
                    l10n.toolSeed,
                    style: const TextStyle(
                      color: SolvilleTheme.timberDark,
                      fontWeight: FontWeight.w900,
                      fontSize: 12.5,
                    ),
                  ),
                  const Spacer(),
                  SolvilleIconButton(
                    tone: SolvilleButtonTone.coral,
                    icon: Icons.close_rounded,
                    size: 30,
                    iconSize: 16,
                    borderRadius: 15,
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).closeButtonTooltip,
                    onPressed: () {
                      controller.playUiTap();
                      onCloseTray();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: chips,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BuildSelectorStrip extends StatelessWidget {
  const _BuildSelectorStrip({
    required this.controller,
    required this.maxHeight,
    required this.onCloseTray,
  });

  final SolvilleController controller;
  final double maxHeight;
  final VoidCallback onCloseTray;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = controller.state;
    final expTier = state.upgradeTier(UpgradeTrack.farmExpansion);
    final nextExp = SolvilleCatalog.nextUpgradeFor(
      UpgradeTrack.farmExpansion,
      expTier,
    );
    final nextSize = SolvilleCatalog.gridSizeForExpansionTier(expTier + 1);

    final expLocked =
        nextExp != null &&
        nextExp.requiresSunPass &&
        !controller.isSunPassActive;
    final canAffordExp =
        nextExp != null && !expLocked && state.coins >= nextExp.cost;

    final chips = <Widget>[
      if (nextExp != null)
        Builder(
          builder: (context) {
            final chip = SolvilleChip(
              selected: false,
              highlighted: canAffordExp,
              backgroundColor: expLocked
                  ? const Color(0xFFFFF3E0)
                  : (canAffordExp
                        ? const Color(0xFFFFE082)
                        : const Color(0xFFF3ECE0)),
              label: expLocked
                  ? l10n.dockExpandIsleLocked(state.gridSize, nextSize)
                  : l10n.dockExpandIsle(state.gridSize, nextSize, nextExp.cost),
              onTap: () {
                controller.expandIsle();
                onCloseTray();
              },
            );
            if (!canAffordExp && !expLocked) {
              return Opacity(opacity: 0.62, child: chip);
            }
            return chip;
          },
        ),
      for (final def in SolvilleCatalog.buildItems.values)
        Builder(
          builder: (context) {
            final isLocked = def.requiresSunPass && !controller.isSunPassActive;
            final canAfford = !isLocked && state.coins >= def.cost;
            final chip = SolvilleChip(
              selected: state.selectedBuildItem == def.type,
              selectedTone: SolvilleButtonTone.amber,
              backgroundColor: isLocked
                  ? const Color(0xFFFFF3E0)
                  : (!canAfford
                        ? const Color(0xFFF3ECE0)
                        : SolvilleTheme.parchment),
              label: isLocked
                  ? l10n.dockBuildLockedLabel(
                      def.emoji,
                      l10n.buildItemName(def.type),
                    )
                  : '${def.emoji} ${l10n.buildItemName(def.type)} (${def.cost}☀️)',
              onTap: () {
                controller.selectBuildItem(def.type);
                onCloseTray();
              },
            );
            if (!canAfford && !isLocked) {
              return Opacity(opacity: 0.58, child: chip);
            }
            return chip;
          },
        ),
    ];

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 560, maxHeight: maxHeight + 16),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 10, 10),
        decoration: SolvilleTheme.hudBarDecoration(radius: 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const SolvilleIcon(kind: SolvilleIconKind.hammer, size: 15),
                  const SizedBox(width: 6),
                  Text(
                    l10n.toolBuild,
                    style: const TextStyle(
                      color: SolvilleTheme.timberDark,
                      fontWeight: FontWeight.w900,
                      fontSize: 12.5,
                    ),
                  ),
                  const Spacer(),
                  SolvilleIconButton(
                    tone: SolvilleButtonTone.coral,
                    icon: Icons.close_rounded,
                    size: 30,
                    iconSize: 16,
                    borderRadius: 15,
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).closeButtonTooltip,
                    onPressed: () {
                      controller.playUiTap();
                      onCloseTray();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: chips,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolSlotButton extends StatefulWidget {
  const _ToolSlotButton({
    required this.hotkey,
    required this.label,
    required this.selected,
    required this.onTap,
    this.emoji,
    this.icon,
    this.customIcon,
    this.cornerBadge,
    this.showHotkey = true,
    this.compact = false,
    this.isToggleMode = false,
    this.tooltip,
  });

  final String hotkey;
  final String? emoji;
  final IconData? icon;
  final Widget? customIcon;
  final String? cornerBadge;
  final String label;
  final bool selected;
  final bool showHotkey;
  final bool compact;
  final bool isToggleMode;
  final String? tooltip;
  final VoidCallback onTap;

  @override
  State<_ToolSlotButton> createState() => _ToolSlotButtonState();
}

class _ToolSlotButtonState extends State<_ToolSlotButton> {
  bool _pressed = false;
  bool _hovered = false;
  bool _focused = false;

  void _setPressed(bool value) {
    if (_pressed != value && mounted) {
      setState(() => _pressed = value);
    }
  }

  void _setHovered(bool value) {
    if (_hovered != value && mounted) {
      setState(() {
        _hovered = value;
        if (!value) _pressed = false;
      });
    }
  }

  void _setFocused(bool value) {
    if (_focused != value && mounted) {
      setState(() => _focused = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final radius = widget.compact ? 13.0 : 14.0;
    const maxLip = 2.8;
    final currentLip = _pressed ? 0.9 : maxLip;
    final topPad = _pressed ? maxLip - 0.9 : 0.0;
    final hoverShift = (_hovered && !_pressed)
        ? -0.9
        : (widget.selected ? -2.0 : 0.0);
    final scale = _pressed ? 0.965 : ((_hovered && !_pressed) ? 1.015 : 1.0);

    final selectedGradient = widget.isToggleMode
        ? const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: <double>[0.0, 0.16, 0.25, 1.0],
            colors: <Color>[
              Color(0xFFF4FBF4),
              Color(0xFFC8E6C9),
              Color(0xFFA5D6A7),
              Color(0xFF66BB6A),
            ],
          )
        : const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: <double>[0.0, 0.16, 0.25, 1.0],
            colors: <Color>[
              Color(0xFFFFFDF0),
              Color(0xFFFFE57F),
              Color(0xFFFFD54F),
              Color(0xFFFFB300),
            ],
          );

    final selectedBorderColor = _focused
        ? SolvilleTheme.focusRing
        : (widget.isToggleMode
              ? const Color(0xFF1B5E20)
              : const Color(0xFF8C3B00));
    final selectedLipColor = widget.isToggleMode
        ? const Color(0xFF2E7D32)
        : const Color(0xFFC47B00);
    final selectedGlowColor = widget.isToggleMode
        ? const Color(0x5543A047)
        : const Color(0x66FFCA28);
    final activeNotchColor = widget.isToggleMode
        ? const Color(0xFF1B5E20)
        : const Color(0xFFE65100);

    Widget slot = Padding(
      padding: EdgeInsets.symmetric(horizontal: widget.compact ? 2 : 3),
      child: Semantics(
        button: true,
        selected: widget.selected,
        label: widget.label,
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
          onShowHoverHighlight: _setHovered,
          onShowFocusHighlight: _setFocused,
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onTap();
                return null;
              },
            ),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => _setPressed(true),
            onTapUp: (_) => _setPressed(false),
            onTapCancel: () => _setPressed(false),
            onTap: widget.onTap,
            child: AnimatedScale(
              scale: scale,
              duration: const Duration(milliseconds: 95),
              curve: Curves.easeOutBack,
              child: Transform.translate(
                offset: Offset(0, hoverShift),
                child: Padding(
                  padding: EdgeInsets.only(top: topPad, bottom: currentLip),
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.topCenter,
                    children: <Widget>[
                      Container(
                        constraints: widget.compact
                            ? const BoxConstraints(minWidth: 0, minHeight: 44)
                            : const BoxConstraints(minWidth: 68, minHeight: 50),
                        padding: widget.compact
                            ? const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 4,
                              )
                            : const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                        decoration: BoxDecoration(
                          gradient: widget.selected
                              ? selectedGradient
                              : const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  stops: <double>[0.0, 0.16, 1.0],
                                  colors: <Color>[
                                    Color(0xFFFFFFFF),
                                    Color(0xFFFFFCF3),
                                    Color(0xFFF6E6C5),
                                  ],
                                ),
                          borderRadius: BorderRadius.circular(radius),
                          border: Border.all(
                            color: _focused
                                ? SolvilleTheme.focusRing
                                : (widget.selected
                                      ? selectedBorderColor
                                      : const Color(0x886D442B)),
                            width: (_focused || widget.selected) ? 1.8 : 1.25,
                          ),
                          boxShadow: <BoxShadow>[
                            BoxShadow(
                              color: widget.selected
                                  ? selectedLipColor
                                  : const Color(0xFFC4AA80),
                              offset: Offset(0, currentLip),
                              blurRadius: 0,
                            ),
                            if (_focused)
                              const BoxShadow(
                                color: SolvilleTheme.focusGlow,
                                blurRadius: 4,
                                spreadRadius: 1.5,
                              )
                            else if (widget.selected)
                              BoxShadow(
                                color: selectedGlowColor,
                                blurRadius: 4,
                                offset: const Offset(0, 2),
                              )
                            else if (_hovered && !_pressed)
                              const BoxShadow(
                                color: Color(0x30FFCA28),
                                blurRadius: 3,
                                offset: Offset(0, 2),
                              ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  if (widget.showHotkey) ...<Widget>[
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: widget.selected
                                            ? const Color(0x33E65100)
                                            : const Color(0x1F4E342E),
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: Text(
                                        widget.hotkey,
                                        style: const TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w900,
                                          color: SolvilleTheme.timberMuted,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  if (widget.customIcon != null)
                                    widget.customIcon!
                                  else if (widget.icon != null)
                                    Icon(
                                      widget.icon,
                                      size: widget.compact ? 17 : 18,
                                      color: widget.selected
                                          ? activeNotchColor
                                          : SolvilleTheme.timberDark,
                                    )
                                  else
                                    Text(
                                      widget.emoji ?? '',
                                      style: TextStyle(
                                        fontSize: widget.compact ? 15 : 17,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                widget.label,
                                maxLines: 1,
                                style: TextStyle(
                                  color: SolvilleTheme.timberDark,
                                  fontSize: widget.compact ? 10.5 : 11.5,
                                  fontWeight: widget.selected
                                      ? FontWeight.w900
                                      : FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (widget.cornerBadge != null &&
                          widget.cornerBadge!.isNotEmpty)
                        Positioned(
                          top: 1.5,
                          right: 2,
                          child: IgnorePointer(
                            child: Container(
                              padding: const EdgeInsets.all(1.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF3E0),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: const Color(0xFFE65100),
                                  width: 1.0,
                                ),
                                boxShadow: const <BoxShadow>[
                                  BoxShadow(
                                    color: Color(0x28261412),
                                    blurRadius: 1.5,
                                    offset: Offset(0, 1),
                                  ),
                                ],
                              ),
                              child: Text(
                                widget.cornerBadge!,
                                style: const TextStyle(
                                  fontSize: 8.5,
                                  height: 1.0,
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (widget.selected)
                        Positioned(
                          top: -1.5,
                          child: Container(
                            width: 18,
                            height: 3.5,
                            decoration: BoxDecoration(
                              color: activeNotchColor,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      slot = Tooltip(message: widget.tooltip!, child: slot);
    }
    return slot;
  }
}

class _QuickActionStrip extends StatelessWidget {
  const _QuickActionStrip({
    required this.controller,
    required this.isCompact,
    required this.isMobile,
  });

  final SolvilleController controller;
  final bool isCompact;
  final bool isMobile;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = controller.state;
    final carriedCount = state.farmer.carriedCrates.length;
    final alreadyQueuedSell = state.actionQueue.any(
      (a) => a.kind == ActionKind.sellAtStall,
    );
    final showSellQuick = carriedCount > 0 && !alreadyQueuedSell;
    final readyHarvests = state.readyHarvestCount;
    final showHarvestQuick = readyHarvests >= 2;
    final thirstyPlots = state.thirstyPlotCount;
    final showWaterQuick = thirstyPlots >= 2;

    if (!showSellQuick && !showHarvestQuick && !showWaterQuick) {
      return const SizedBox.shrink();
    }

    final pad = EdgeInsets.symmetric(
      horizontal: isCompact ? 8.5 : 11.0,
      vertical: isCompact ? 4.0 : 5.0,
    );
    final fontSize = isCompact ? 11.5 : 12.0;
    final emojiSize = isCompact ? 12.5 : 13.5;

    final carriedEmojis = state.farmer.carriedCrates
        .map(SolvilleCatalog.productEmoji)
        .take(3)
        .join('');
    final carriedSuffix = carriedCount > 3 ? '…' : '';
    final sellVerb = l10n.spotlightSell
        .replaceFirst('👇 ', '')
        .replaceFirst(' 🏪', '');
    final harvestWord = l10n.spotlightHarvest
        .replaceFirst('👇 ', '')
        .replaceFirst(' 🍅', '');

    final pills = <Widget>[
      if (showSellQuick)
        SolvillePillButton(
          emoji: '🏪',
          label: isCompact
              ? '$carriedEmojis$carriedSuffix ×$carriedCount'
              : '$sellVerb $carriedEmojis$carriedSuffix ×$carriedCount',
          tooltip: l10n.spotlightSell,
          highlighted: true,
          backgroundColor: const Color(0xFFFFE082),
          borderRadius: 14,
          padding: pad,
          fontSize: fontSize,
          emojiSize: emojiSize,
          onTap: controller.deliverCarriedCratesToStall,
        ),
      if (showHarvestQuick)
        SolvillePillButton(
          emoji: '🌾',
          label: '$harvestWord ${l10n.dockHarvestRipe(readyHarvests)}',
          tooltip: l10n.adaptiveHarvestRipeTooltip(isMobile: isMobile),
          backgroundColor: const Color(0xFFE8F5E9),
          borderRadius: 14,
          padding: pad,
          fontSize: fontSize,
          emojiSize: emojiSize,
          onTap: () {
            controller.playUiTap();
            controller.queueAllReadyHarvests();
          },
        ),
      if (showWaterQuick)
        SolvillePillButton(
          emoji: '💧',
          label: '${l10n.toolWater} ${l10n.dockWaterDry(thirstyPlots)}',
          tooltip: l10n.dockWaterDryTooltip,
          backgroundColor: const Color(0xFFE1F5FE),
          borderRadius: 14,
          padding: pad,
          fontSize: fontSize,
          emojiSize: emojiSize,
          onTap: () {
            controller.playUiTap();
            controller.queueAllThirstyPlots();
          },
        ),
    ];

    return _DockSlideFadeIn(
      key: const ValueKey<String>('quick-action-strip'),
      child: Padding(
        padding: EdgeInsets.only(bottom: isCompact ? 4 : 6),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (var i = 0; i < pills.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 6),
                pills[i],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TileInspectorPill extends StatelessWidget {
  const _TileInspectorPill({
    required this.controller,
    required this.hideOnActionQueue,
  });

  final SolvilleController controller;
  final bool hideOnActionQueue;

  @override
  Widget build(BuildContext context) {
    if (hideOnActionQueue && controller.state.actionQueue.isNotEmpty) {
      return const SizedBox.shrink();
    }
    final raw = controller.activeInspection;
    if (raw == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final info = l10n.localizeTileInspection(
      controller.state,
      raw,
      isSunPassActive: controller.isSunPassActive,
    );
    final tile = controller.state.tileAt(info.pos);
    final (double? barValue, Color barColor) = _inspectorProgressFor(tile);

    return _DockSlideFadeIn(
      key: ValueKey<String>(
        'inspector-${info.pos.x}-${info.pos.y}-${info.title}',
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: SolvilleTheme.hudBarDecoration(radius: 15),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(info.emoji, style: const TextStyle(fontSize: 15)),
                const SizedBox(width: 6),
                Flexible(
                  flex: 3,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        info.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: SolvilleTheme.timberDark,
                          fontWeight: FontWeight.w800,
                          fontSize: 11.5,
                        ),
                      ),
                      if (barValue != null) ...<Widget>[
                        const SizedBox(height: 2.5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: SizedBox(
                            height: 3.5,
                            child: LinearProgressIndicator(
                              value: barValue.clamp(0.0, 1.0),
                              backgroundColor: const Color(0x286D442B),
                              valueColor: AlwaysStoppedAnimation<Color>(
                                barColor,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  flex: 2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2.5,
                    ),
                    decoration: SolvilleTheme.recessedSlotDecoration(
                      radius: 8,
                      color: const Color(0xFFFFF3C4),
                    ),
                    child: Text(
                      '👆 ${info.nextTapHint}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: SolvilleTheme.timberDark,
                        fontWeight: FontWeight.w800,
                        fontSize: 10.5,
                      ),
                    ),
                  ),
                ),
                if (info.canCycleKettleRecipe) ...<Widget>[
                  const SizedBox(width: 6),
                  SolvilleIconButton(
                    tooltip: l10n.inspectorRecipeBtn,
                    tone: SolvilleButtonTone.sky,
                    size: 28,
                    borderRadius: 10,
                    onPressed: () => controller.toggleKettleRecipe(info.pos),
                    child: const Text('🔄', style: TextStyle(fontSize: 12)),
                  ),
                ],
                if (info.canQuickUntill) ...<Widget>[
                  const SizedBox(width: 6),
                  SolvilleIconButton(
                    tooltip: l10n.inspectorClearTooltip,
                    tone: SolvilleButtonTone.cream,
                    size: 28,
                    borderRadius: 10,
                    onPressed: () {
                      controller.untillTile(info.pos);
                      controller.inspectTile(null);
                    },
                    child: const Text('🌿', style: TextStyle(fontSize: 12)),
                  ),
                ],
                const SizedBox(width: 6),
                SolvilleIconButton(
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  tone: SolvilleButtonTone.coral,
                  icon: Icons.close_rounded,
                  size: 26,
                  iconSize: 14,
                  borderRadius: 13,
                  onPressed: () => controller.inspectTile(null),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  (double?, Color) _inspectorProgressFor(TileState tile) {
    final crop = tile.crop;
    if (crop != null && !crop.isRipe) {
      return (
        crop.growth,
        crop.isDrooping
            ? const Color(0xFFE65100)
            : (tile.moisture > 0.35
                  ? SolvilleTheme.meadowGreen
                  : const Color(0xFFFFB300)),
      );
    }
    final animal = tile.animal;
    if (animal != null && !animal.needsTending && animal.readyCrates == 0) {
      return (animal.progress, SolvilleTheme.sunGold);
    }
    if ((tile.structure == StructureType.artisanPress && tile.producerActive) ||
        (tile.structure == StructureType.lemonTree &&
            tile.producerCrates == 0)) {
      return (tile.producerProgress, const Color(0xFFFB8C00));
    }
    if (tile.ground == GroundType.soil && crop == null) {
      return (
        tile.moisture,
        tile.moisture > 0.35 ? SolvilleTheme.skyWater : const Color(0xFFFFB300),
      );
    }
    return (null, SolvilleTheme.meadowGreen);
  }
}
