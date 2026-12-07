import 'package:shared_preferences/shared_preferences.dart';

/// Persisted inclusive family preferences for Solville.
///
/// Zero PII is collected or stored: the Family Farm Name uses an index into
/// 8 curated whimsical presets (100% Google Play Families compliant).
class FamilyPreferences {
  const FamilyPreferences({
    this.familyModeEnabled = false,
    this.familyFarmNameIndex = 0,
    this.completedFamilyActivityDay = 0,
  });

  final bool familyModeEnabled;
  final int familyFarmNameIndex;
  final int completedFamilyActivityDay;

  bool isDailyActivityCompletedForDay(int day) =>
      day > 0 && completedFamilyActivityDay == day;

  FamilyPreferences copyWith({
    bool? familyModeEnabled,
    int? familyFarmNameIndex,
    int? completedFamilyActivityDay,
  }) {
    return FamilyPreferences(
      familyModeEnabled: familyModeEnabled ?? this.familyModeEnabled,
      familyFarmNameIndex:
          (familyFarmNameIndex ?? this.familyFarmNameIndex).clamp(
            0,
            FamilyPreferencesService.farmNameCount - 1,
          ),
      completedFamilyActivityDay:
          completedFamilyActivityDay ?? this.completedFamilyActivityDay,
    );
  }
}

/// Persists Cozy Family Mode, Kid-Safe Farm Name preset index, and daily
/// "Play Together" activity completion in `SharedPreferences`.
class FamilyPreferencesService {
  static const String _familyModeKey = 'solville_family_mode_v1';
  static const String _farmNameIndexKey = 'solville_family_farm_name_idx_v1';
  static const String _activityDayKey = 'solville_family_activity_day_v1';

  static const int farmNameCount = 8;
  static const int dailyActivityPromptCount = 6;

  /// Fallback English preset names matching the 8 whimsical Google Play
  /// Families compliant farm names.
  static const List<String> defaultFarmNames = <String>[
    'Sunny Meadow Farm',
    'Berry Patch Isle',
    'Rainbow Sprout Cove',
    'Honeybee Hollow',
    'Starlight Garden',
    'Clover Creek Farm',
    'Sunflower Bay',
    'Acorn Hill Farm',
  ];

  static int clampFarmNameIndex(int index) => index.clamp(0, farmNameCount - 1);

  static int dailyActivityPromptIndex(int day) {
    final safeDay = day < 1 ? 1 : day;
    return (safeDay - 1) % dailyActivityPromptCount;
  }

  Future<SharedPreferences>? _prefsFuture;

  Future<SharedPreferences> _getPrefs() {
    return _prefsFuture ??= SharedPreferences.getInstance().catchError((
      Object error,
    ) {
      _prefsFuture = null;
      throw error;
    });
  }

  Future<FamilyPreferences> load() async {
    try {
      final prefs = await _getPrefs();
      final familyMode = prefs.getBool(_familyModeKey) ?? false;
      final rawIdx = prefs.getInt(_farmNameIndexKey) ?? 0;
      final completedDay = prefs.getInt(_activityDayKey) ?? 0;
      return FamilyPreferences(
        familyModeEnabled: familyMode,
        familyFarmNameIndex: clampFarmNameIndex(rawIdx),
        completedFamilyActivityDay: completedDay < 0 ? 0 : completedDay,
      );
    } catch (_) {
      return const FamilyPreferences();
    }
  }

  Future<void> saveFamilyMode(bool enabled) async {
    try {
      final prefs = await _getPrefs();
      await prefs.setBool(_familyModeKey, enabled);
    } catch (_) {}
  }

  Future<void> saveFarmNameIndex(int index) async {
    try {
      final prefs = await _getPrefs();
      await prefs.setInt(_farmNameIndexKey, clampFarmNameIndex(index));
    } catch (_) {}
  }

  Future<void> saveCompletedActivityDay(int day) async {
    try {
      final prefs = await _getPrefs();
      await prefs.setInt(_activityDayKey, day < 0 ? 0 : day);
    } catch (_) {}
  }

  Future<void> saveAll(FamilyPreferences value) async {
    try {
      final prefs = await _getPrefs();
      await prefs.setBool(_familyModeKey, value.familyModeEnabled);
      await prefs.setInt(
        _farmNameIndexKey,
        clampFarmNameIndex(value.familyFarmNameIndex),
      );
      await prefs.setInt(
        _activityDayKey,
        value.completedFamilyActivityDay < 0
            ? 0
            : value.completedFamilyActivityDay,
      );
    } catch (_) {}
  }
}
