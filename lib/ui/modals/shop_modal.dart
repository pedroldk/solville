import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/models/catalog.dart';
import '../../domain/models/game_state.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/solville_l10n_extensions.dart';
import '../theme/solville_theme.dart';
import '../view_models/solville_controller.dart';
import '../widgets/solville_buttons.dart';
import '../widgets/solville_dialog_shell.dart';
import '../widgets/solville_icons.dart';

/// Town Shop modal offering Seed Licenses, Permanent Upgrades, and Placeable
/// Sprinklers / Animals / Garden Decor.
class ShopModal extends StatelessWidget {
  const ShopModal({super.key, required this.controller, this.initialTab = 0});

  final SolvilleController controller;
  final int initialTab;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context);
        final state = controller.state;
        final isPassActive = controller.isSunPassActive;

        final hasAffordableUpgrade = UpgradeTrack.values.any((track) {
          final nextDef = SolvilleCatalog.nextUpgradeFor(
            track,
            state.upgradeTier(track),
          );
          if (nextDef == null) return false;
          if (nextDef.requiresSunPass && !isPassActive) return false;
          return state.coins >= nextDef.cost;
        });

        final hasAffordableSeed = SolvilleCatalog.crops.values.any((crop) {
          if (state.unlockedSeeds.contains(crop.id)) return false;
          if (crop.requiresSunPass && !isPassActive) return false;
          return state.coins >= crop.licenseCost;
        });

        final nextExp = SolvilleCatalog.nextUpgradeFor(
          UpgradeTrack.farmExpansion,
          state.upgradeTier(UpgradeTrack.farmExpansion),
        );
        final hasAffordableExp =
            nextExp != null &&
            (!nextExp.requiresSunPass || isPassActive) &&
            state.coins >= nextExp.cost;
        final hasAffordableBuild =
            hasAffordableExp ||
            SolvilleCatalog.buildItems.values.any((item) {
              if (item.requiresSunPass && !isPassActive) return false;
              return state.coins >= item.cost;
            });

        return DefaultTabController(
          initialIndex: initialTab.clamp(0, 2),
          length: 3,
          child: _ShopTabTapAudio(
            onTabChanged: controller.playUiTap,
            child: SolvilleDialogShell(
              emoji: '🛒',
              leadingIcon: const SolvilleIcon(
                kind: SolvilleIconKind.shopBasket,
                size: 22,
              ),
              title: l10n.shopTitle,
              maxWidth: 680,
              maxHeight: 560,
              trailing: _AnimatedShopCoinPill(coins: state.coins),
              child: Column(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
                    child: SolvilleSegmentedTabs(
                      labels: <String>[
                        l10n.shopTabUpgrades,
                        l10n.shopTabSeeds,
                        l10n.shopTabBuild,
                      ],
                      icons: <Widget>[
                        _TabAffordabilityDot(active: hasAffordableUpgrade),
                        _TabAffordabilityDot(active: hasAffordableSeed),
                        _TabAffordabilityDot(active: hasAffordableBuild),
                      ],
                    ),
                  ),
                  Expanded(
                    child: TabBarView(
                      children: <Widget>[
                        _UpgradesTab(controller: controller),
                        _SeedsTab(controller: controller),
                        _BuildItemsTab(controller: controller),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ShopTabTapAudio extends StatefulWidget {
  const _ShopTabTapAudio({
    required this.onTabChanged,
    required this.child,
  });

  final VoidCallback onTabChanged;
  final Widget child;

  @override
  State<_ShopTabTapAudio> createState() => _ShopTabTapAudioState();
}

class _ShopTabTapAudioState extends State<_ShopTabTapAudio> {
  TabController? _tabController;
  int _lastIndex = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = DefaultTabController.maybeOf(context);
    if (!identical(_tabController, next)) {
      _tabController?.removeListener(_handleTab);
      _tabController = next;
      _lastIndex = next?.index ?? 0;
      _tabController?.addListener(_handleTab);
    }
  }

  void _handleTab() {
    final ctrl = _tabController;
    if (ctrl == null) return;
    if (ctrl.index != _lastIndex) {
      _lastIndex = ctrl.index;
      widget.onTabChanged();
    }
  }

  @override
  void dispose() {
    _tabController?.removeListener(_handleTab);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _TabAffordabilityDot extends StatelessWidget {
  const _TabAffordabilityDot({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    if (!active) return const SizedBox.shrink();
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: const Color(0xFF43A047),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.2),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x8843A047),
            blurRadius: 4,
            spreadRadius: 0.5,
          ),
        ],
      ),
    );
  }
}

class _AnimatedShopCoinPill extends StatefulWidget {
  const _AnimatedShopCoinPill({required this.coins});

  final int coins;

  @override
  State<_AnimatedShopCoinPill> createState() => _AnimatedShopCoinPillState();
}

class _AnimatedShopCoinPillState extends State<_AnimatedShopCoinPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _popController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 190),
  );

  @override
  void didUpdateWidget(covariant _AnimatedShopCoinPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.coins != oldWidget.coins) {
      _popController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _popController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _popController,
      builder: (context, child) {
        final pulse = math.sin(_popController.value * math.pi);
        final scale = 1.0 + 0.14 * pulse;
        return Transform.scale(
          scale: scale,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: SolvilleTheme.goldAccentDecoration(radius: 14).copyWith(
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: Color.lerp(
                    const Color(0x4DFFCA28),
                    const Color(0xAAFFB300),
                    pulse,
                  )!,
                  blurRadius: 3 + 6 * pulse,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: child,
          ),
        );
      },
      child: Text(
        '☀️ ${widget.coins}',
        style: const TextStyle(
          color: SolvilleTheme.timberDark,
          fontWeight: FontWeight.w900,
          fontSize: 15,
        ),
      ),
    );
  }
}

class _TierProgressPips extends StatelessWidget {
  const _TierProgressPips({
    required this.currentTier,
    required this.maxTier,
    this.nextHighlighted = false,
  });

  final int currentTier;
  final int maxTier;
  final bool nextHighlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: SolvilleTheme.recessedSlotDecoration(
        radius: 8,
        color: const Color(0xFFF3E6CA),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var i = 0; i < maxTier; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: 4),
            _buildPip(i),
          ],
        ],
      ),
    );
  }

  Widget _buildPip(int index) {
    final isOwned = index < currentTier;
    final isNext = index == currentTier;
    return Container(
      width: 8.5,
      height: 8.5,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isOwned
            ? const Color(0xFF43A047)
            : (isNext && nextHighlighted
                  ? const Color(0xFFFFCA28)
                  : const Color(0xFFE0D1B4)),
        border: Border.all(
          color: isOwned
              ? const Color(0xFF1B5E20)
              : (isNext && nextHighlighted
                    ? const Color(0xFFE65100)
                    : const Color(0x88795548)),
          width: 1.2,
        ),
      ),
    );
  }
}

class _UpgradesTab extends StatelessWidget {
  const _UpgradesTab({required this.controller});

  final SolvilleController controller;

  String _statBadge(
    UpgradeTrack track,
    int nextTier,
    int currentGridSize,
  ) {
    return switch ((track, nextTier)) {
      (UpgradeTrack.wateringCan, 1) => '💧 5 → 10',
      (UpgradeTrack.wateringCan, _) => '💧 10 → 18',
      (UpgradeTrack.crateStacker, 1) => '📦 1 → 2',
      (UpgradeTrack.crateStacker, _) => '📦 2 → 4',
      (UpgradeTrack.gardenBoots, 1) => '👟 +28%',
      (UpgradeTrack.gardenBoots, _) => '👟 +55%',
      (UpgradeTrack.farmExpansion, final tier) =>
        '🏝️ $currentGridSize×$currentGridSize → ${SolvilleCatalog.gridSizeForExpansionTier(tier)}×${SolvilleCatalog.gridSizeForExpansionTier(tier)}',
    };
  }

  @override
  Widget build(BuildContext context) {
    final state = controller.state;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: <Widget>[
        for (final track in UpgradeTrack.values)
          _buildUpgradeCard(
            context,
            track,
            state.upgradeTier(track),
            state.coins,
            isGlovesSpotlight:
                track == UpgradeTrack.crateStacker &&
                state.shouldSpotlightGloves,
          ),
      ],
    );
  }

  Widget _buildUpgradeCard(
    BuildContext context,
    UpgradeTrack track,
    int currentTier,
    int coins, {
    bool isGlovesSpotlight = false,
  }) {
    final l10n = AppLocalizations.of(context);
    final nextDef = SolvilleCatalog.nextUpgradeFor(track, currentTier);
    final maxTier = track == UpgradeTrack.farmExpansion
        ? SolvilleCatalog.maxExpansionTier
        : 2;

    if (nextDef == null) {
      final maxGrid = SolvilleCatalog.gridSizeForExpansionTier(
        SolvilleCatalog.maxExpansionTier,
      );
      final maxedTitle = l10n.upgradeMaxedTitle(track, maxGrid);
      return SolvilleMenuCard(
        margin: const EdgeInsets.only(bottom: 10),
        color: const Color(0xFFFFFBF0),
        highlighted: true,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: <Widget>[
            const SolvilleIconMedallion(
              size: 42,
              radius: 13,
              highlighted: true,
              child: Text('🌟', style: TextStyle(fontSize: 23)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    maxedTitle,
                    style: const TextStyle(
                      color: SolvilleTheme.timberDark,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      _TierProgressPips(
                        currentTier: maxTier,
                        maxTier: maxTier,
                      ),
                      Text(
                        l10n.shopFullyUpgraded,
                        style: TextStyle(
                          color: SolvilleTheme.timberDark.withValues(
                            alpha: 0.72,
                          ),
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            SolvilleBadge(
              label: l10n.shopMaxBadge,
              color: const Color(0xFFE8F5E9),
              borderColor: const Color(0xFF43A047),
              textColor: const Color(0xFF1B5E20),
            ),
          ],
        ),
      );
    }

    final affordable = coins >= nextDef.cost;
    final lockedByPass = nextDef.requiresSunPass && !controller.isSunPassActive;
    final upgradeName = l10n.upgradeName(track, nextDef.tier);
    final upgradeDesc = l10n.upgradeDescription(track, nextDef.tier);
    final statBadge = _statBadge(
      track,
      nextDef.tier,
      controller.state.gridSize,
    );
    final shortfall = nextDef.cost - coins;

    Widget buildActionButton({required bool expand}) {
      if (lockedByPass) {
        return SolvilleButton(
          tone: SolvilleButtonTone.amber,
          compact: true,
          expand: expand,
          label: l10n.shopSunPassBadge,
          onPressed: () {
            Navigator.of(context).pop();
            controller.openSunPassModal();
          },
        );
      }
      return SolvilleButton(
        tone: SolvilleButtonTone.emerald,
        compact: expand,
        expand: expand,
        label: l10n.shopBuyCost(nextDef.cost),
        onPressed: affordable ? () => controller.purchaseUpgrade(track) : null,
      );
    }

    return SolvilleMenuCard(
      margin: const EdgeInsets.only(bottom: 10),
      highlighted: isGlovesSpotlight || (affordable && !lockedByPass),
      color: isGlovesSpotlight
          ? const Color(0xFFFFF3C4)
          : (affordable && !lockedByPass
                ? const Color(0xFFFFFBF0)
                : SolvilleTheme.parchment),
      borderColor: isGlovesSpotlight
          ? const Color(0xFFE65100)
          : (affordable && !lockedByPass ? const Color(0xFF43A047) : null),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stackAction = constraints.maxWidth < 340;
          final headerRow = Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              SolvilleIconMedallion(
                size: 46,
                radius: 13,
                highlighted: isGlovesSpotlight || (affordable && !lockedByPass),
                backgroundColor: isGlovesSpotlight
                    ? const Color(0xFFFFECB3)
                    : SolvilleTheme.warmCream,
                child: Text(nextDef.emoji, style: const TextStyle(fontSize: 25)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(
                          lockedByPass
                              ? l10n.shopItemSunPass(upgradeName)
                              : upgradeName,
                          style: const TextStyle(
                            color: SolvilleTheme.timberDark,
                            fontWeight: FontWeight.w800,
                            fontSize: 14.5,
                          ),
                        ),
                        if (isGlovesSpotlight)
                          SolvilleBadge(
                            label: l10n.shopGlovesSpotlight,
                            color: const Color(0xFFFFCA28),
                            borderColor: const Color(0xFFE65100),
                            fontSize: 10.5,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                          ),
                      ],
                    ),
                    if (upgradeDesc.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 3),
                      Text(
                        upgradeDesc,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: SolvilleTheme.timberDark.withValues(alpha: 0.78),
                          fontWeight: FontWeight.w600,
                          fontSize: 11.8,
                        ),
                      ),
                    ],
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        _TierProgressPips(
                          currentTier: currentTier,
                          maxTier: maxTier,
                          nextHighlighted: affordable && !lockedByPass,
                        ),
                        _MiniStatPill(statBadge),
                        _MiniStatPill('${nextDef.tier}/$maxTier'),
                        if (!lockedByPass && !affordable)
                          _MiniStatPill(
                            '-$shortfall☀️',
                            backgroundColor: const Color(0xFFFFEBEE),
                            borderColor: const Color(0x66C62828),
                            textColor: const Color(0xFFC62828),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (!stackAction) ...<Widget>[
                const SizedBox(width: 10),
                buildActionButton(expand: false),
              ],
            ],
          );
          if (!stackAction) return headerRow;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              headerRow,
              const SizedBox(height: 8),
              buildActionButton(expand: true),
            ],
          );
        },
      ),
    );
  }
}

class _SeedsTab extends StatelessWidget {
  const _SeedsTab({required this.controller});

  final SolvilleController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = controller.state;

    return LayoutBuilder(
      builder: (context, constraints) {
        final twoCol = constraints.maxWidth >= 460;
        final cardWidth = twoCol
            ? (constraints.maxWidth - 28 - 10) / 2
            : constraints.maxWidth - 28;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              for (final crop in SolvilleCatalog.crops.values)
                SizedBox(
                  width: cardWidth,
                  child: _SeedVisualCard(
                    crop: crop,
                    trialCount: state.trialSeeds[crop.id] ?? 0,
                    isUnlocked: state.unlockedSeeds.contains(crop.id),
                    isEquipped: state.selectedSeed == crop.id,
                    isSunPassActive: controller.isSunPassActive,
                    coins: state.coins,
                    l10n: l10n,
                    onOpenSunPass: () {
                      Navigator.of(context).pop();
                      controller.openSunPassModal();
                    },
                    onEquip: () {
                      controller.selectSeed(crop.id);
                      Navigator.of(context).pop();
                    },
                    onUnlock: () => controller.unlockSeedLicense(crop.id),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _SeedVisualCard extends StatelessWidget {
  const _SeedVisualCard({
    required this.crop,
    required this.trialCount,
    required this.isUnlocked,
    required this.isEquipped,
    required this.isSunPassActive,
    required this.coins,
    required this.l10n,
    required this.onOpenSunPass,
    required this.onEquip,
    required this.onUnlock,
  });

  final CropDef crop;
  final int trialCount;
  final bool isUnlocked;
  final bool isEquipped;
  final bool isSunPassActive;
  final int coins;
  final AppLocalizations l10n;
  final VoidCallback onOpenSunPass;
  final VoidCallback onEquip;
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    final lockedByPass = crop.requiresSunPass && !isSunPassActive;
    final canEquip = isUnlocked || trialCount > 0;
    final canAffordLicense = coins >= crop.licenseCost;
    final licenseShortfall = crop.licenseCost - coins;
    final isFreeGiftSeed = !isUnlocked && trialCount > 0;
    final canAffordPlant = isFreeGiftSeed || coins >= crop.seedCost;
    final isNewlyAffordableLicense =
        !lockedByPass && !canEquip && canAffordLicense;
    final desc = l10n.cropDescription(crop.id);

    return TweenAnimationBuilder<double>(
      key: ValueKey<bool>(isUnlocked),
      tween: Tween<double>(begin: 0.96, end: 1.0),
      duration: const Duration(milliseconds: 170),
      curve: Curves.easeOutBack,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: SolvilleMenuCard(
        highlighted: isEquipped || isFreeGiftSeed || isNewlyAffordableLicense,
        color: lockedByPass && trialCount == 0
            ? const Color(0xFFFFF8E1)
            : (isEquipped
                  ? const Color(0xFFF3FBF3)
                  : (isNewlyAffordableLicense
                        ? const Color(0xFFFFFBF0)
                        : SolvilleTheme.parchment)),
        borderColor: isEquipped
            ? const Color(0xFF43A047)
            : (isNewlyAffordableLicense ? const Color(0xFF66BB6A) : null),
        radius: 15,
        padding: const EdgeInsets.all(11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                SolvilleIconMedallion(
                  size: 40,
                  radius: 12,
                  highlighted: isEquipped || isNewlyAffordableLicense,
                  backgroundColor: lockedByPass && trialCount == 0
                      ? const Color(0xFFFFF0C4)
                      : (isEquipped
                            ? const Color(0xFFE8F5E9)
                            : SolvilleTheme.warmCream),
                  child: Text(crop.emoji, style: const TextStyle(fontSize: 23)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.productName(crop.id),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: SolvilleTheme.timberDark,
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                if (isEquipped && canEquip)
                  const Padding(
                    padding: EdgeInsets.only(left: 4),
                    child: SolvilleBadge(
                      label: '✓',
                      color: Color(0xFFE8F5E9),
                      borderColor: Color(0xFF43A047),
                      textColor: Color(0xFF1B5E20),
                      fontSize: 11,
                      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      borderRadius: 8,
                    ),
                  ),
                if (trialCount > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: SolvilleBadge(
                      label: '🎁$trialCount',
                      color: const Color(0xFFE8F5E9),
                      borderColor: const Color(0xFF43A047),
                      textColor: const Color(0xFF2E7D32),
                      fontSize: 11,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      borderRadius: 8,
                    ),
                  ),
              ],
            ),
            if (desc.isNotEmpty) ...<Widget>[
              const SizedBox(height: 5),
              Text(
                desc,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: SolvilleTheme.timberDark.withValues(alpha: 0.78),
                  fontWeight: FontWeight.w600,
                  fontSize: 11.5,
                ),
              ),
            ],
            const SizedBox(height: 7),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: <Widget>[
                _MiniStatPill(
                  isFreeGiftSeed ? '🌱 🎁 0☀️' : '🌱 ${crop.seedCost}☀️',
                  backgroundColor: (!canAffordPlant && isUnlocked)
                      ? const Color(0xFFFFEBEE)
                      : null,
                  borderColor: (!canAffordPlant && isUnlocked)
                      ? const Color(0x66C62828)
                      : null,
                  textColor: (!canAffordPlant && isUnlocked)
                      ? const Color(0xFFC62828)
                      : null,
                ),
                _MiniStatPill('📦 ${crop.baseCrateValue}☀️'),
                _MiniStatPill('⏱ ${crop.growthSeconds.round()}s'),
                if (crop.maxHarvests > 1) _MiniStatPill('×${crop.maxHarvests}'),
                if (crop.id == ProductId.lavender) const _MiniStatPill('🐝 +35%'),
                if (!lockedByPass && !canEquip && !canAffordLicense)
                  _MiniStatPill(
                    '-$licenseShortfall☀️',
                    backgroundColor: const Color(0xFFFFEBEE),
                    borderColor: const Color(0x66C62828),
                    textColor: const Color(0xFFC62828),
                  ),
              ],
            ),
            const SizedBox(height: 9),
            if (lockedByPass && trialCount == 0)
              SolvilleButton(
                tone: SolvilleButtonTone.amber,
                compact: true,
                expand: true,
                label: l10n.shopSunPassBadge,
                onPressed: onOpenSunPass,
              )
            else if (canEquip)
              SolvilleButton(
                tone: isEquipped
                    ? SolvilleButtonTone.emerald
                    : SolvilleButtonTone.cream,
                compact: true,
                expand: true,
                icon: isEquipped ? Icons.arrow_forward_rounded : null,
                label: l10n.shopEquipSeed,
                onPressed: onEquip,
              )
            else
              SolvilleButton(
                tone: SolvilleButtonTone.emerald,
                compact: true,
                expand: true,
                label: l10n.shopUnlockCost(crop.licenseCost),
                onPressed: canAffordLicense ? onUnlock : null,
              ),
          ],
        ),
      ),
    );
  }
}

class _BuildItemsTab extends StatelessWidget {
  const _BuildItemsTab({required this.controller});

  final SolvilleController controller;

  String _capabilityBadge(BuildItemType type) => switch (type) {
    BuildItemType.sprinklerRotary => '💦 3×3',
    BuildItemType.sprinklerSolar => '💦 5×5',
    BuildItemType.lemonTree => '🍋 24s • 🌸+2%',
    BuildItemType.artisanPress => '🍯 ×3 🫙',
    BuildItemType.henhouse => '🥚 16s',
    BuildItemType.beehive => '🍯 20s • 🌸',
    BuildItemType.cowPaddock => '🥛 22s',
    BuildItemType.stonePath => '👟 +40%',
    BuildItemType.lantern => '🌸 +3%',
    BuildItemType.flowerArch => '🌸 +6% • 🐝+20%',
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = controller.state;
    final expTier = state.upgradeTier(UpgradeTrack.farmExpansion);
    final nextExp = SolvilleCatalog.nextUpgradeFor(
      UpgradeTrack.farmExpansion,
      expTier,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final twoCol = constraints.maxWidth >= 460;
        final cardWidth = twoCol
            ? (constraints.maxWidth - 28 - 10) / 2
            : constraints.maxWidth - 28;
        final nextExpLocked =
            nextExp != null &&
            nextExp.requiresSunPass &&
            !controller.isSunPassActive;
        final nextExpAffordable =
            nextExp != null && state.coins >= nextExp.cost;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (nextExp != null)
                SolvilleMenuCard(
                  color: const Color(0xFFFFF8E1),
                  highlighted: !nextExpLocked && nextExpAffordable,
                  borderColor: (!nextExpLocked && nextExpAffordable)
                      ? const Color(0xFF43A047)
                      : null,
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: LayoutBuilder(
                    builder: (context, expConstraints) {
                      final stackExpBtn = expConstraints.maxWidth < 340;
                      Widget buildExpButton({required bool expand}) {
                        if (nextExpLocked) {
                          return SolvilleButton(
                            tone: SolvilleButtonTone.amber,
                            compact: true,
                            expand: expand,
                            label: l10n.shopSunPassBadge,
                            onPressed: () {
                              Navigator.of(context).pop();
                              controller.openSunPassModal();
                            },
                          );
                        }
                        return SolvilleButton(
                          tone: SolvilleButtonTone.emerald,
                          compact: expand,
                          expand: expand,
                          label: l10n.shopExpandCost(nextExp.cost),
                          onPressed: nextExpAffordable
                              ? controller.expandIsle
                              : null,
                        );
                      }

                      final expRow = Row(
                        children: <Widget>[
                          SolvilleIconMedallion(
                            size: 44,
                            radius: 13,
                            highlighted: true,
                            child: Text(
                              nextExp.emoji,
                              style: const TextStyle(fontSize: 24),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  l10n.shopCurrentIsleTitle(
                                    l10n.upgradeName(
                                      UpgradeTrack.farmExpansion,
                                      nextExp.tier,
                                    ),
                                    state.gridSize,
                                  ),
                                  style: const TextStyle(
                                    color: SolvilleTheme.timberDark,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  l10n.upgradeDescription(
                                    UpgradeTrack.farmExpansion,
                                    nextExp.tier,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: SolvilleTheme.timberDark.withValues(
                                      alpha: 0.78,
                                    ),
                                    fontWeight: FontWeight.w600,
                                    fontSize: 11.5,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: <Widget>[
                                    _TierProgressPips(
                                      currentTier: expTier,
                                      maxTier: SolvilleCatalog.maxExpansionTier,
                                      nextHighlighted:
                                          !nextExpLocked && nextExpAffordable,
                                    ),
                                    _MiniStatPill(
                                      '🏝️ ${state.gridSize}×${state.gridSize} → ${SolvilleCatalog.gridSizeForExpansionTier(nextExp.tier)}×${SolvilleCatalog.gridSizeForExpansionTier(nextExp.tier)}',
                                    ),
                                    if (!nextExpLocked && !nextExpAffordable)
                                      _MiniStatPill(
                                        '-${nextExp.cost - state.coins}☀️',
                                        backgroundColor: const Color(
                                          0xFFFFEBEE,
                                        ),
                                        borderColor: const Color(0x66C62828),
                                        textColor: const Color(0xFFC62828),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (!stackExpBtn) ...<Widget>[
                            const SizedBox(width: 8),
                            buildExpButton(expand: false),
                          ],
                        ],
                      );
                      if (!stackExpBtn) return expRow;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          expRow,
                          const SizedBox(height: 8),
                          buildExpButton(expand: true),
                        ],
                      );
                    },
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: SolvilleTheme.recessedSlotDecoration(radius: 11),
                  child: Row(
                    children: <Widget>[
                      const Text('🔨', style: TextStyle(fontSize: 14)),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          l10n.shopBuildHint,
                          style: TextStyle(
                            color: SolvilleTheme.timberDark.withValues(
                              alpha: 0.85,
                            ),
                            fontWeight: FontWeight.w700,
                            fontSize: 11.8,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  for (final item in SolvilleCatalog.buildItems.values)
                    Builder(
                      builder: (context) {
                        final locked =
                            item.requiresSunPass && !controller.isSunPassActive;
                        final affordable = state.coins >= item.cost;
                        final isEquipped =
                            state.activeTool == ToolMode.build &&
                            state.selectedBuildItem == item.type;
                        final desc = l10n.buildItemDescription(item.type);

                        return SizedBox(
                          width: cardWidth,
                          child: SolvilleMenuCard(
                            highlighted: isEquipped || (!locked && affordable),
                            color: locked
                                ? const Color(0xFFFFF8E1)
                                : (isEquipped
                                      ? const Color(0xFFFFFBF0)
                                      : SolvilleTheme.parchment),
                            borderColor: isEquipped
                                ? const Color(0xFFE65100)
                                : (!locked && affordable
                                      ? const Color(0x8843A047)
                                      : null),
                            radius: 15,
                            padding: const EdgeInsets.all(11),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    SolvilleIconMedallion(
                                      size: 40,
                                      radius: 12,
                                      highlighted: isEquipped,
                                      backgroundColor: locked
                                          ? const Color(0xFFFFF0C4)
                                          : SolvilleTheme.warmCream,
                                      child: Text(
                                        item.emoji,
                                        style: const TextStyle(fontSize: 23),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        l10n.buildItemName(item.type),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: SolvilleTheme.timberDark,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ),
                                    if (isEquipped && !locked)
                                      const Padding(
                                        padding: EdgeInsets.only(left: 4),
                                        child: SolvilleBadge(
                                          label: '✓',
                                          color: Color(0xFFFFECB3),
                                          borderColor: Color(0xFFE65100),
                                          fontSize: 11,
                                          padding: EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          borderRadius: 8,
                                        ),
                                      ),
                                  ],
                                ),
                                if (desc.isNotEmpty) ...<Widget>[
                                  const SizedBox(height: 5),
                                  Text(
                                    desc,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: SolvilleTheme.timberDark
                                          .withValues(alpha: 0.78),
                                      fontWeight: FontWeight.w600,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 7),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: <Widget>[
                                    _MiniStatPill(
                                      '${item.cost}☀️',
                                      backgroundColor: (!locked && !affordable)
                                          ? const Color(0xFFFFEBEE)
                                          : null,
                                      borderColor: (!locked && !affordable)
                                          ? const Color(0x66C62828)
                                          : null,
                                      textColor: (!locked && !affordable)
                                          ? const Color(0xFFC62828)
                                          : null,
                                    ),
                                    _MiniStatPill(_capabilityBadge(item.type)),
                                    if (!locked && !affordable)
                                      _MiniStatPill(
                                        '-${item.cost - state.coins}☀️',
                                        backgroundColor: const Color(
                                          0xFFFFEBEE,
                                        ),
                                        borderColor: const Color(0x66C62828),
                                        textColor: const Color(0xFFC62828),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 9),
                                locked
                                    ? SolvilleButton(
                                        tone: SolvilleButtonTone.amber,
                                        compact: true,
                                        expand: true,
                                        label: l10n.shopSunPassBadge,
                                        onPressed: () {
                                          Navigator.of(context).pop();
                                          controller.openSunPassModal();
                                        },
                                      )
                                    : SolvilleButton(
                                        tone: SolvilleButtonTone.primary,
                                        compact: true,
                                        expand: true,
                                        icon: Icons.arrow_forward_rounded,
                                        label: l10n.shopPlaceOnFarm,
                                        onPressed: affordable
                                            ? () {
                                                controller.selectBuildItem(
                                                  item.type,
                                                );
                                                Navigator.of(context).pop();
                                              }
                                            : null,
                                      ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MiniStatPill extends StatelessWidget {
  const _MiniStatPill(
    this.label, {
    this.backgroundColor,
    this.borderColor,
    this.textColor,
  });

  final String label;
  final Color? backgroundColor;
  final Color? borderColor;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final bg = backgroundColor ?? const Color(0xFFF3E6CA);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: borderColor != null
          ? BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderColor!, width: 1.2),
            )
          : SolvilleTheme.recessedSlotDecoration(radius: 8, color: bg),
      child: Text(
        label,
        style: TextStyle(
          color: textColor ?? SolvilleTheme.timberDark,
          fontWeight: FontWeight.w800,
          fontSize: 11.5,
        ),
      ),
    );
  }
}
