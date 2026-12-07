import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/catalog.dart';
import '../../domain/models/game_state.dart';
import '../../domain/models/tile_state.dart';

/// Progressive gameplay coaching milestones introduced by Mayor Sunny after
/// the 3-step opening walkthrough completes.
enum WalkthroughMilestone {
  marketOrders,
  shopUpgrades,
  animalsAndKettle,
  islandExpansion,
}

/// Persists dismissed/completed progressive walkthrough milestone tips and
/// onboarding celebration state via [SharedPreferences].
class WalkthroughProgressStore {
  static const String _dismissedKey = 'solville_walkthrough_dismissed_v1';
  static const String _celebratedKey = 'solville_walkthrough_celebrated_v1';

  Future<SharedPreferences>? _prefsFuture;

  Future<SharedPreferences> _getPrefs() {
    return _prefsFuture ??= SharedPreferences.getInstance().catchError((
      Object error,
    ) {
      _prefsFuture = null;
      throw error;
    });
  }

  /// Loads the set of progressive milestone tips already dismissed or completed.
  Future<Set<WalkthroughMilestone>> loadDismissedMilestones() async {
    try {
      final prefs = await _getPrefs();
      final raw = prefs.getStringList(_dismissedKey) ?? const <String>[];
      final result = <WalkthroughMilestone>{};
      for (final name in raw) {
        for (final value in WalkthroughMilestone.values) {
          if (value.name == name) {
            result.add(value);
          }
        }
      }
      return result;
    } catch (_) {
      return <WalkthroughMilestone>{};
    }
  }

  /// Marks [milestone] as dismissed/completed and persists it.
  Future<void> markMilestoneDismissed(WalkthroughMilestone milestone) async {
    try {
      final current = await loadDismissedMilestones();
      if (!current.add(milestone)) return;
      final prefs = await _getPrefs();
      await prefs.setStringList(
        _dismissedKey,
        current.map((m) => m.name).toList(growable: false),
      );
    } catch (_) {}
  }

  /// Whether the player has already seen and dismissed the onboarding
  /// completion celebration card.
  Future<bool> loadOnboardingCelebrated() async {
    try {
      final prefs = await _getPrefs();
      return prefs.getBool(_celebratedKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Persists whether the onboarding completion celebration has been dismissed.
  Future<void> setOnboardingCelebrated(bool value) async {
    try {
      final prefs = await _getPrefs();
      await prefs.setBool(_celebratedKey, value);
    } catch (_) {}
  }

  /// Clears all saved walkthrough milestone and celebration flags (e.g. on
  /// tutorial replay or fresh farm start).
  Future<void> resetAll() async {
    try {
      final prefs = await _getPrefs();
      await prefs.remove(_dismissedKey);
      await prefs.remove(_celebratedKey);
    } catch (_) {}
  }

  /// Returns the next relevant progressive milestone tip for [state], or `null`
  /// if onboarding is still active or no undismissed milestone applies yet.
  static WalkthroughMilestone? nextEligibleMilestone(
    GameState state,
    Set<WalkthroughMilestone> dismissed,
  ) {
    if (state.onboardingStep < 3) return null;

    if (!dismissed.contains(WalkthroughMilestone.marketOrders) &&
        (state.market.dailyRequest != null ||
            state.market.expressOrder != null ||
            state.claimedQuestsCount >= 3)) {
      return WalkthroughMilestone.marketOrders;
    }

    if (!dismissed.contains(WalkthroughMilestone.shopUpgrades) &&
        (state.shouldSpotlightGloves ||
            state.coins >= 65 ||
            state.claimedQuestsCount >= 4)) {
      return WalkthroughMilestone.shopUpgrades;
    }

    final hasAnimalOrKettle = state.tiles.any(
      (t) =>
          t.structure == StructureType.henhouse ||
          t.structure == StructureType.beehive ||
          t.structure == StructureType.cowPaddock ||
          t.structure == StructureType.artisanPress,
    );
    if (!dismissed.contains(WalkthroughMilestone.animalsAndKettle) &&
        (hasAnimalOrKettle ||
            state.claimedQuestsCount >= 5 ||
            state.unlockedSeeds.contains(ProductId.strawberry) ||
            state.coins >= 120 ||
            state.day >= 2)) {
      return WalkthroughMilestone.animalsAndKettle;
    }

    if (!dismissed.contains(WalkthroughMilestone.islandExpansion) &&
        (state.upgradeTier(UpgradeTrack.farmExpansion) >= 1 ||
            state.claimedQuestsCount >= 7 ||
            state.coins >= 200 ||
            state.day >= 3)) {
      return WalkthroughMilestone.islandExpansion;
    }

    return null;
  }
}
