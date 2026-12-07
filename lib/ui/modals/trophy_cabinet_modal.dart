import 'package:flutter/material.dart';

import '../../domain/models/catalog.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/community_l10n.dart';
import '../../l10n/solville_l10n_extensions.dart';
import '../theme/solville_theme.dart';
import '../view_models/solville_controller.dart';
import '../widgets/solville_buttons.dart';
import '../widgets/solville_dialog_shell.dart';
import '../widgets/solville_icons.dart';
import 'share_postcard_modal.dart';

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
        final progressPct = (progress * 100).round();
        final allUnlocked =
            totalTrophies > 0 && unlocked.length == totalTrophies;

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
          footer: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                SolvilleButton(
                  tone: SolvilleButtonTone.amber,
                  compact: true,
                  icon: Icons.share_rounded,
                  label: l10n.communityShareTrophiesBtn,
                  onPressed: () {
                    controller.playModalChime(opening: true);
                    showDialog<void>(
                      context: context,
                      barrierColor: const Color(0x7A24160E),
                      builder: (_) => SharePostcardModal(
                        controller: controller,
                        initialMode: SharePostcardMode.trophyShowcase,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
                child: SolvilleMenuCard(
                  color: allUnlocked
                      ? const Color(0xFFFFF3C4)
                      : const Color(0xFFFFF8E1),
                  highlighted: allUnlocked,
                  radius: 15,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          SolvilleBadge(
                            label: '🏆 ${unlocked.length}/$totalTrophies • $progressPct%',
                            color: allUnlocked
                                ? const Color(0xFFE8F5E9)
                                : const Color(0xFFFFECB3),
                            borderColor: allUnlocked
                                ? const Color(0xFF43A047)
                                : const Color(0x88E65100),
                            textColor: allUnlocked
                                ? const Color(0xFF1B5E20)
                                : SolvilleTheme.timberDark,
                            fontSize: 11.5,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            borderRadius: 9,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Container(
                              height: 11,
                              padding: const EdgeInsets.all(1.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFDFCFAF),
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(
                                  color: const Color(0x78795548),
                                  width: 1.0,
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(5),
                                child: FractionallySizedBox(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: progress,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: allUnlocked
                                            ? const <Color>[
                                                Color(0xFF66BB6A),
                                                Color(0xFF2E7D32),
                                              ]
                                            : const <Color>[
                                                Color(0xFFFFE082),
                                                Color(0xFFFFA000),
                                              ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SolvilleBadge(
                            label: '☀️ $earnedRewardCoins / $totalRewardCoins',
                            color: SolvilleTheme.parchment,
                            borderColor: const Color(0x66795548),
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
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 310,
                    mainAxisExtent: MediaQuery.textScalerOf(
                      context,
                    ).scale(134.0).clamp(132.0, 210.0),
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemCount: totalTrophies,
                  itemBuilder: (context, index) {
                    final def = SolvilleCatalog.trophies[index];
                    final isDone = unlocked.contains(def.id);
                    return _TrophyCard(
                      def: def,
                      isDone: isDone,
                      title: l10n.trophyTitle(def.id),
                      description: l10n.trophyDescription(def.id),
                      rewardText: isDone
                          ? l10n.trophyClaimed(def.rewardCoins)
                          : l10n.trophyReward(def.rewardCoins),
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

class _TrophyCard extends StatelessWidget {
  const _TrophyCard({
    required this.def,
    required this.isDone,
    required this.title,
    required this.description,
    required this.rewardText,
  });

  final TrophyDef def;
  final bool isDone;
  final String title;
  final String description;
  final String rewardText;

  @override
  Widget build(BuildContext context) {
    if (isDone) {
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              Color(0xFFFFFDF2),
              Color(0xFFFFF5CC),
              Color(0xFFFFE896),
            ],
          ),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: const Color(0xFFD98200), width: 1.8),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0xFFC47B00),
              offset: Offset(0, 2.5),
              blurRadius: 0,
            ),
            BoxShadow(
              color: Color(0x40FFB300),
              offset: Offset(0, 4),
              blurRadius: 4,
            ),
          ],
        ),
        child: _buildRow(),
      );
    }

    // Soft etched silhouette card for locked trophies
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFFECE3D1), Color(0xFFF5EFE2)],
        ),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFBBAE98), width: 1.3),
      ),
      child: _buildRow(),
    );
  }

  Widget _buildRow() {
    return Row(
      children: <Widget>[
        Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            SolvilleIconMedallion(
              size: 46,
              highlighted: isDone,
              backgroundColor: isDone
                  ? const Color(0xFFFFECB3)
                  : const Color(0xFFE3DAC8),
              borderColor: isDone
                  ? SolvilleTheme.sunGold
                  : const Color(0xFFBEB09A),
              child: isDone
                  ? Text(def.emoji, style: const TextStyle(fontSize: 25))
                  : Opacity(
                      opacity: 0.28,
                      child: Text(
                        def.emoji,
                        style: const TextStyle(fontSize: 23),
                      ),
                    ),
            ),
            if (!isDone)
              Positioned(
                right: -3,
                bottom: -3,
                child: Container(
                  width: 19,
                  height: 19,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5EFE2),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFF9E8E78),
                      width: 1.1,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: const SolvilleIcon(
                    kind: SolvilleIconKind.padlock,
                    size: 12,
                  ),
                ),
              ),
          ],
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
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: isDone
                            ? SolvilleTheme.timberDark
                            : SolvilleTheme.timberDark.withValues(alpha: 0.62),
                      ),
                    ),
                  ),
                  if (isDone)
                    const Padding(
                      padding: EdgeInsets.only(left: 4),
                      child: SolvilleBadge(
                        label: '✓',
                        color: Color(0xFFE8F5E9),
                        borderColor: Color(0xFF43A047),
                        textColor: Color(0xFF1B5E20),
                        fontSize: 10.5,
                        padding: EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        borderRadius: 7,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Flexible(
                child: Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: isDone
                        ? SolvilleTheme.timberDark.withValues(alpha: 0.88)
                        : SolvilleTheme.timberDark.withValues(alpha: 0.56),
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                rewardText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: isDone
                      ? const Color(0xFF2E7D32)
                      : const Color(0xFFC65D00),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
