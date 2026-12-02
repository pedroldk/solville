import 'package:flutter/material.dart';

import '../../domain/models/catalog.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/solville_l10n_extensions.dart';
import '../theme/solville_theme.dart';
import '../view_models/solville_controller.dart';
import '../widgets/solville_buttons.dart';
import '../widgets/solville_dialog_shell.dart';
import '../widgets/solville_icons.dart';

/// Displays all 12 Alice Greenfingers-inspired Milestone Trophies and Steam
/// Achievement synchronization status.
class TrophyCabinetModal extends StatelessWidget {
  const TrophyCabinetModal({super.key, required this.controller});

  final SolvilleController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context);
        final unlocked = controller.state.unlockedTrophies;
        final totalTrophies = SolvilleCatalog.trophies.length;
        var earnedRewardCoins = 0;
        var totalRewardCoins = 0;
        for (final def in SolvilleCatalog.trophies) {
          totalRewardCoins += def.rewardCoins;
          if (unlocked.contains(def.id)) {
            earnedRewardCoins += def.rewardCoins;
          }
        }
        final progress = totalTrophies > 0
            ? (unlocked.length / totalTrophies).clamp(0.0, 1.0)
            : 0.0;

        return SolvilleDialogShell(
          emoji: '🏆',
          leadingIcon: const SolvilleIcon(
            kind: SolvilleIconKind.trophy,
            size: 22,
          ),
          title: l10n.trophyCabinetTitle(unlocked.length, totalTrophies),
          maxWidth: 660,
          maxHeight: 580,
          trailing: SolvilleBadge(
            label: controller.isSteamActive
                ? l10n.trophySteamSynced
                : l10n.trophyLocalCabinet,
            color: controller.isSteamActive
                ? const Color(0xFFE8F5E9)
                : SolvilleTheme.warmCream,
            borderColor: controller.isSteamActive
                ? const Color(0xFF43A047)
                : const Color(0x78795548),
            fontSize: 11.5,
          ),
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
                child: SolvilleMenuCard(
                  color: const Color(0xFFFFF8E1),
                  radius: 14,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                minHeight: 9,
                                value: progress,
                                backgroundColor: const Color(0x26795548),
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  unlocked.length == totalTrophies
                                      ? const Color(0xFF43A047)
                                      : SolvilleTheme.sunGold,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          SolvilleBadge(
                            label: '☀️ $earnedRewardCoins / $totalRewardCoins',
                            color: SolvilleTheme.parchment,
                            borderColor: const Color(0x66795548),
                            fontSize: 11.5,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 310,
                    mainAxisExtent: MediaQuery.textScalerOf(
                      context,
                    ).scale(132.0).clamp(128.0, 200.0),
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemCount: totalTrophies,
                  itemBuilder: (context, index) {
                    final def = SolvilleCatalog.trophies[index];
                    final isDone = unlocked.contains(def.id);
                    return SolvilleMenuCard(
                      padding: const EdgeInsets.all(10),
                      color: isDone
                          ? const Color(0xFFFFF8E1)
                          : const Color(0xFFF6F2E9),
                      borderColor: isDone ? null : const Color(0xFFB5A999),
                      highlighted: isDone,
                      radius: 15,
                      child: Row(
                        children: <Widget>[
                          SolvilleIconMedallion(
                            size: 44,
                            highlighted: isDone,
                            backgroundColor: isDone
                                ? const Color(0xFFFFECB3)
                                : const Color(0xFFE8E2D6),
                            child: isDone
                                ? Text(
                                    def.emoji,
                                    style: const TextStyle(fontSize: 24),
                                  )
                                : const SolvilleIcon(
                                    kind: SolvilleIconKind.padlock,
                                    size: 24,
                                  ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: Text(
                                        l10n.trophyTitle(def.id),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: isDone
                                              ? SolvilleTheme.timberDark
                                              : Colors.black54,
                                        ),
                                      ),
                                    ),
                                    if (isDone)
                                      const Padding(
                                        padding: EdgeInsets.only(left: 4),
                                        child: Text(
                                          '✓',
                                          style: TextStyle(
                                            color: Color(0xFF2E7D32),
                                            fontWeight: FontWeight.w900,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Flexible(
                                  child: Text(
                                    l10n.trophyDescription(def.id),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  isDone
                                      ? l10n.trophyClaimed(def.rewardCoins)
                                      : l10n.trophyReward(def.rewardCoins),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: isDone
                                        ? const Color(0xFF2E7D32)
                                        : const Color(0xFFE65100),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
