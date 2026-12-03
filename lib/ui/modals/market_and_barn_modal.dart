import 'package:flutter/material.dart';

import '../../domain/models/catalog.dart';
import '../../domain/models/market_state.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/solville_l10n_extensions.dart';
import '../theme/solville_theme.dart';
import '../view_models/solville_controller.dart';
import '../widgets/solville_buttons.dart';
import '../widgets/solville_dialog_shell.dart';
import '../widgets/solville_icons.dart';

/// Town Market Forecast, Pricing Strategy, Daily Village Request & Barn Storage.
class MarketAndBarnModal extends StatelessWidget {
  const MarketAndBarnModal({super.key, required this.controller});

  final SolvilleController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context);
        final state = controller.state;
        final market = state.market;
        final charmPct = (state.charmBonus * 100).round();
        final req = market.dailyRequest;
        final express = market.expressOrder;
        final stallFull = market.stallCrates.length >= MarketState.maxStallSlots;
        var hotBarnCount = 0;
        for (final entry in state.barnStock.entries) {
          if (entry.value <= 0) continue;
          final t = market.trendFor(entry.key);
          if (t == MarketTrend.boom || t == MarketTrend.high) {
            hotBarnCount += entry.value;
          }
        }
        final visibleProducts = ProductId.values.where((id) {
          if (!id.isSpecialtyCraft) return true;
          return (state.barnStock[id] ?? 0) > 0 ||
              market.trendFor(id) == MarketTrend.boom ||
              express?.product == id ||
              req?.product == id;
        }).toList();

        final expressBarnCount = express != null
            ? (state.barnStock[express.product] ?? 0)
            : 0;
        final reqBarnCount = req != null ? (state.barnStock[req.product] ?? 0) : 0;

        return SolvilleDialogShell(
          emoji: '🏪',
          leadingIcon: const SolvilleIcon(
            kind: SolvilleIconKind.marketStall,
            size: 22,
          ),
          title: l10n.marketTitle(state.day),
          maxWidth: 700,
          maxHeight: 590,
          trailing: charmPct > 0
              ? SolvilleBadge(
                  label: l10n.marketCharmBadge(charmPct),
                  color: const Color(0xFFFCE4EC),
                  borderColor: const Color(0x99AD1457),
                )
              : null,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            children: <Widget>[
              if (express != null)
                SolvilleMenuCard(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(11),
                  color: const Color(0xFFFFF3E0),
                  borderColor: const Color(0xFFE65100),
                  highlighted: true,
                  radius: 14,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          const SolvilleIconMedallion(
                            size: 34,
                            highlighted: true,
                            backgroundColor: Color(0xFFFFE0B2),
                            child: Text('⚡', style: TextStyle(fontSize: 18)),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              l10n.marketExpressHeading(
                                l10n.villagerName(express.villagerName),
                              ),
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                color: SolvilleTheme.timberDark,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            fit: FlexFit.loose,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: SolvilleBadge(
                                label:
                                    '⏳ ${l10n.marketExpressTimer(express.remainingSeconds.ceil())}',
                                color: const Color(0xFFFFE082),
                                borderColor: const Color(0xFFE65100),
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                minHeight: 8,
                                value: express.requiredCount > 0
                                    ? (express.deliveredCount /
                                              express.requiredCount)
                                          .clamp(0.0, 1.0)
                                    : 1.0,
                                backgroundColor: const Color(0x33795548),
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  Color(0xFFE65100),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            fit: FlexFit.loose,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                '${SolvilleCatalog.productEmoji(express.product)} ${express.deliveredCount}/${express.requiredCount}  →  +${express.bonusCoins}☀️${express.bonusTrialSeed != null ? ' +🎁🌱' : ''}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: SolvilleTheme.timberDark,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                          if (!express.isCompleted &&
                              expressBarnCount > 0 &&
                              !stallFull) ...<Widget>[
                            const SizedBox(width: 8),
                            SolvilleButton(
                              tone: SolvilleButtonTone.emerald,
                              compact: true,
                              fontSize: 11.5,
                              borderRadius: 10,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              label: '+1 🏪',
                              onPressed: () =>
                                  controller.stockStallFromBarn(express.product),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),

              if (market.isRushActive)
                SolvilleMenuCard(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  color: const Color(0xFFFFE082),
                  highlighted: true,
                  radius: 12,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Text(
                        '${l10n.hudRushBadge} • ⚡ 1.35×',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          color: SolvilleTheme.timberDark,
                        ),
                      ),
                      Text(
                        '⏳ ${l10n.marketExpressTimer(market.rushSecondsRemaining.ceil())}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          color: SolvilleTheme.timberDark,
                        ),
                      ),
                    ],
                  ),
                ),

              // Daily Village Request Card
              if (req != null)
                SolvilleMenuCard(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(11),
                  color: req.isCompleted
                      ? const Color(0xFFE8F5E9)
                      : const Color(0xFFFFF8E1),
                  highlighted: req.isCompleted,
                  radius: 14,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          SolvilleIconMedallion(
                            size: 34,
                            backgroundColor: req.isCompleted
                                ? const Color(0xFFC8E6C9)
                                : SolvilleTheme.warmCream,
                            child: Text(
                              req.isCompleted ? '✅' : '💌',
                              style: const TextStyle(fontSize: 18),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              l10n.marketOrderHeading(
                                l10n.villagerName(req.villagerName),
                              ),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: SolvilleTheme.timberDark,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            fit: FlexFit.loose,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: SolvilleBadge(
                                label: req.isCompleted
                                    ? '+${req.bonusReward}☀️ ✓'
                                    : '${SolvilleCatalog.productEmoji(req.product)} ${req.deliveredCount}/${req.requiredCount} → +${req.bonusReward}☀️',
                                color: req.isCompleted
                                    ? const Color(0xFFC8E6C9)
                                    : const Color(0xFFFFECB3),
                                borderColor: const Color(0x66795548),
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                minHeight: 7,
                                value: req.requiredCount > 0
                                    ? (req.deliveredCount / req.requiredCount)
                                          .clamp(0.0, 1.0)
                                    : 1.0,
                                backgroundColor: const Color(0x22795548),
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  req.isCompleted
                                      ? const Color(0xFF43A047)
                                      : SolvilleTheme.sunGold,
                                ),
                              ),
                            ),
                          ),
                          if (!req.isCompleted &&
                              reqBarnCount > 0 &&
                              !stallFull) ...<Widget>[
                            const SizedBox(width: 8),
                            SolvilleButton(
                              tone: SolvilleButtonTone.emerald,
                              compact: true,
                              fontSize: 11.5,
                              borderRadius: 10,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              label: '+1 🏪',
                              onPressed: () =>
                                  controller.stockStallFromBarn(req.product),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),

              // Pricing Stance Picker
              Text(
                l10n.marketPricingHeading,
                style: const TextStyle(
                  color: SolvilleTheme.timberDark,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: <Widget>[
                  for (final stance in PricingStance.values)
                    SolvilleChip(
                      selected: market.pricing == stance,
                      label: l10n.pricingStanceLabel(stance),
                      onTap: () => controller.setPricingStance(stance),
                    ),
                ],
              ),

              const SizedBox(height: 14),

              // Stall & Barn Summary
              LayoutBuilder(
                builder: (context, headerConstraints) {
                  final canStockHot = hotBarnCount > 0 && !stallFull;
                  final counterRow = Row(
                    children: <Widget>[
                      const SolvilleIcon(
                        kind: SolvilleIconKind.barnCrate,
                        size: 17,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          l10n.marketCounterAndBarn(
                            market.stallCrates.length,
                            MarketState.maxStallSlots,
                            state.totalBarnCrates,
                          ),
                          style: const TextStyle(
                            color: SolvilleTheme.timberDark,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (stallFull)
                        SolvilleBadge(
                          label:
                              '${market.stallCrates.length}/${MarketState.maxStallSlots}',
                          color: const Color(0xFFFFE082),
                          borderColor: const Color(0xFFE65100),
                          fontSize: 11,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                        ),
                    ],
                  );
                  final stockHotBtn = state.totalBarnCrates > 0
                      ? SolvilleButton(
                          tone: SolvilleButtonTone.primary,
                          compact: true,
                          icon: Icons.local_fire_department_rounded,
                          label: hotBarnCount > 0
                              ? '${l10n.marketStockHotGoods} ($hotBarnCount)'
                              : l10n.marketStockHotGoods,
                          onPressed: canStockHot
                              ? controller.stockAllBoomFromBarn
                              : null,
                        )
                      : null;

                  if (stockHotBtn == null) return counterRow;
                  if (headerConstraints.maxWidth >= 400) {
                    return Row(
                      children: <Widget>[
                        Expanded(child: counterRow),
                        const SizedBox(width: 8),
                        stockHotBtn,
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      counterRow,
                      const SizedBox(height: 6),
                      Align(alignment: Alignment.centerRight, child: stockHotBtn),
                    ],
                  );
                },
              ),
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 6),
                child: Text(
                  l10n.marketStallFlowHint,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: SolvilleTheme.timberDark.withValues(alpha: 0.78),
                  ),
                ),
              ),

              // Visual 8-Slot Market Stall Display Strip
              _StallDisplayStrip(
                stallCrates: market.stallCrates,
                market: market,
                charmBonus: state.charmBonus,
                expressProduct: express?.product,
                dailyProduct: (req != null && !req.isCompleted)
                    ? req.product
                    : null,
              ),

              const SizedBox(height: 10),
              const Divider(),
              Text(
                l10n.marketTodayPricesHeading,
                style: const TextStyle(
                  color: SolvilleTheme.timberDark,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),

              LayoutBuilder(
                builder: (context, constraints) {
                  final twoCol = constraints.maxWidth >= 440;
                  final tileWidth = twoCol
                      ? (constraints.maxWidth - 8) / 2
                      : constraints.maxWidth;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final id in visibleProducts)
                        SizedBox(
                          width: tileWidth,
                          child: _buildPriceRow(
                            l10n: l10n,
                            id: id,
                            trend: market.trendFor(id),
                            price: market.unitPriceFor(
                              id,
                              charmBonus: state.charmBonus,
                            ),
                            barnCount: state.barnStock[id] ?? 0,
                            stallFull: stallFull,
                            isDailyTarget:
                                req != null &&
                                !req.isCompleted &&
                                req.product == id,
                            isExpressTarget: express?.product == id,
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPriceRow({
    required AppLocalizations l10n,
    required ProductId id,
    required MarketTrend trend,
    required int price,
    required int barnCount,
    required bool stallFull,
    required bool isDailyTarget,
    required bool isExpressTarget,
  }) {
    final isBoom = trend == MarketTrend.boom;
    final isHigh = trend == MarketTrend.high;
    final hasRequest = isDailyTarget || isExpressTarget;

    final badgeColor = switch (trend) {
      MarketTrend.boom => const Color(0xFFFFD54F),
      MarketTrend.high => const Color(0xFFFFF3C4),
      MarketTrend.steady => const Color(0xFFEEEEEE),
      MarketTrend.surplus => const Color(0xFFE1F5FE),
    };
    final badgeBorder = switch (trend) {
      MarketTrend.boom => const Color(0xFFE65100),
      MarketTrend.high => const Color(0x88E65100),
      MarketTrend.steady => const Color(0x44795548),
      MarketTrend.surplus => const Color(0x660288D1),
    };
    final badgeText = switch (trend) {
      MarketTrend.boom => const Color(0xFFBF360C),
      MarketTrend.high => const Color(0xFF8C3B00),
      MarketTrend.steady => SolvilleTheme.timberDark,
      MarketTrend.surplus => const Color(0xFF01579B),
    };

    return SolvilleMenuCard(
      radius: 15,
      highlighted: isBoom || hasRequest,
      color: isBoom
          ? const Color(0xFFFFF2CF)
          : (hasRequest
                ? const Color(0xFFFFFBF0)
                : (isHigh ? const Color(0xFFFFFDF4) : SolvilleTheme.parchment)),
      borderColor: isBoom
          ? const Color(0xFFE65100)
          : (barnCount > 0 ? const Color(0x9943A047) : null),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        children: <Widget>[
          SolvilleIconMedallion(
            size: 38,
            radius: 11,
            highlighted: isBoom || hasRequest,
            backgroundColor: isBoom
                ? const Color(0xFFFFE082)
                : SolvilleTheme.warmCream,
            child: Text(
              SolvilleCatalog.productEmoji(id),
              style: const TextStyle(fontSize: 20),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        l10n.productName(id),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: SolvilleTheme.timberDark,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    if (isExpressTarget)
                      const Padding(
                        padding: EdgeInsets.only(left: 3),
                        child: Text('⚡', style: TextStyle(fontSize: 12)),
                      ),
                    if (isDailyTarget)
                      const Padding(
                        padding: EdgeInsets.only(left: 3),
                        child: Text('💌', style: TextStyle(fontSize: 12)),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 5,
                  runSpacing: 3,
                  children: <Widget>[
                    SolvilleBadge(
                      label: l10n.marketTrendLabel(trend),
                      color: badgeColor,
                      borderColor: badgeBorder,
                      textColor: badgeText,
                      fontSize: 11,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      borderRadius: 8,
                    ),
                    if (barnCount > 0)
                      SolvilleBadge(
                        label: '📦$barnCount',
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
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: isBoom
                    ? SolvilleTheme.goldAccentDecoration(radius: 9)
                    : SolvilleTheme.recessedSlotDecoration(
                        radius: 9,
                        color: isHigh
                            ? const Color(0xFFFFF8E1)
                            : const Color(0xFFF3E6CA),
                      ),
                child: Text(
                  '$price☀️',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 13,
                    color: isBoom
                        ? const Color(0xFF5D2000)
                        : SolvilleTheme.timberDark,
                  ),
                ),
              ),
              if (barnCount > 0) ...<Widget>[
                const SizedBox(height: 4),
                SolvilleButton(
                  tone: SolvilleButtonTone.emerald,
                  compact: true,
                  fontSize: 11.5,
                  borderRadius: 10,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  label: l10n.marketSellOne,
                  onPressed: stallFull
                      ? null
                      : () => controller.stockStallFromBarn(id),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Visual 8-slot wooden display counter showing live stocked crates vs empty slots.
class _StallDisplayStrip extends StatelessWidget {
  const _StallDisplayStrip({
    required this.stallCrates,
    required this.market,
    required this.charmBonus,
    this.expressProduct,
    this.dailyProduct,
  });

  final List<ProductId> stallCrates;
  final MarketState market;
  final double charmBonus;
  final ProductId? expressProduct;
  final ProductId? dailyProduct;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFFF3E2C1), Color(0xFFE7CFA4)],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: SolvilleTheme.cedarOuter, width: 1.5),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x334B2D1C),
            offset: Offset(0, 2),
            blurRadius: 0,
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Cozy striped stall awning ribbon
          SizedBox(
            height: 6,
            child: Row(
              children: <Widget>[
                for (var s = 0; s < 12; s++)
                  Expanded(
                    child: Container(
                      color: s.isEven
                          ? const Color(0xFFD84315)
                          : const Color(0xFFFFF8E1),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (var i = 0; i < MarketState.maxStallSlots; i++)
                  _buildSlot(i),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSlot(int index) {
    if (index < stallCrates.length) {
      final product = stallCrates[index];
      final trend = market.trendFor(product);
      final isBoom = trend == MarketTrend.boom;
      final isOrderTarget =
          product == expressProduct || product == dailyProduct;
      final price = market.unitPriceFor(product, charmBonus: charmBonus);

      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isBoom
                ? const <Color>[Color(0xFFFFF8E1), Color(0xFFFFE082)]
                : const <Color>[Color(0xFFFFFDF7), Color(0xFFFFF2D4)],
          ),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isBoom
                ? const Color(0xFFE65100)
                : (isOrderTarget
                      ? const Color(0xFF43A047)
                      : SolvilleTheme.cedarOuter),
            width: (isBoom || isOrderTarget) ? 1.7 : 1.3,
          ),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x334B2D1C),
              offset: Offset(0, 1.5),
              blurRadius: 0,
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              SolvilleCatalog.productEmoji(product),
              style: const TextStyle(fontSize: 15),
            ),
            const SizedBox(width: 4),
            Text(
              '$price☀️',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                color: SolvilleTheme.timberDark,
              ),
            ),
            if (isBoom)
              const Padding(
                padding: EdgeInsets.only(left: 2),
                child: Text('🔥', style: TextStyle(fontSize: 10.5)),
              ),
          ],
        ),
      );
    }

    return Container(
      width: 48,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      decoration: SolvilleTheme.recessedSlotDecoration(
        radius: 10,
        color: const Color(0xFFDFC9A1),
      ),
      alignment: Alignment.center,
      child: Text(
        '· ${index + 1} ·',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: SolvilleTheme.timberDark.withValues(alpha: 0.38),
        ),
      ),
    );
  }
}
