import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Locale, VoidCallback;

import '../../data/repositories/save_game_repository.dart';
import '../../data/services/cozy_sound_service.dart';
import '../../data/services/family_preferences_service.dart';
import '../../data/services/monetization_service.dart';
import '../../data/services/platform_achievement_service.dart';
import '../../domain/models/catalog.dart';
import '../../domain/models/entitlement_state.dart';
import '../../domain/models/game_state.dart';
import '../../domain/models/grid_pos.dart';
import '../../domain/models/market_state.dart';
import '../../domain/models/solville_toast.dart';
import '../../domain/models/tile_state.dart';
import '../../domain/simulation/farm_simulation_engine.dart';
import '../../l10n/solville_l10n_extensions.dart';

enum _HapticKind { selection, light, medium }

typedef _HudSignature = ({
  int coins,
  int waterCharges,
  int carriedCrates,
  int barnCrates,
  int stallCrates,
  int day,
  WeatherType weather,
  int readyHarvests,
  int thirstyPlots,
  int claimedQuests,
  int unlockedTrophies,
  int onboardingStep,
  int dailyDelivered,
  bool dailyCompleted,
});

/// Central MVVM controller coordinating the Flame isometric world, Flutter HUD
/// overlays, persistence, soothing background ambience, achievements, and
/// cozy monetization (Sun Pass).
class SolvilleController extends ChangeNotifier {
  SolvilleController({
    FarmSimulationEngine? engine,
    SaveGameRepository? saveRepository,
    CozySoundService? soundService,
    PlatformAchievementService? achievementService,
    MonetizationService? monetizationService,
    FamilyPreferencesService? familyPreferencesService,
    EntitlementState? initialEntitlements,
    DateTime Function()? clock,
  }) : _engine = engine ?? FarmSimulationEngine(),
       _saveRepo = saveRepository ?? SaveGameRepository(),
       _sound = soundService ?? CozySoundService(),
       _achievements = achievementService ?? PlatformAchievementService(),
       _monetization = monetizationService ?? MonetizationService(),
       _familyPrefsService =
           familyPreferencesService ?? FamilyPreferencesService(),
       _entitlements = initialEntitlements ?? const EntitlementState(),
       _hasExplicitInitialEntitlements = initialEntitlements != null,
       _clock = clock ?? DateTime.now {
    _state = _engine.createNewGame();
  }

  final FarmSimulationEngine _engine;
  final SaveGameRepository _saveRepo;
  final CozySoundService _sound;
  final PlatformAchievementService _achievements;
  final MonetizationService _monetization;
  final FamilyPreferencesService _familyPrefsService;
  final bool _hasExplicitInitialEntitlements;
  final DateTime Function() _clock;

  late GameState _state;
  GameState get state => _state;

  int _lastCoinDelta = 0;
  int get lastCoinDelta => _lastCoinDelta;

  int _coinDeltaEpoch = 0;
  int get coinDeltaEpoch => _coinDeltaEpoch;

  void _setState(GameState nextState) {
    final prevCoins = _state.coins;
    _state = nextState;
    final delta = nextState.coins - prevCoins;
    if (delta != 0) {
      _lastCoinDelta = delta;
      _coinDeltaEpoch++;
    }
  }

  EntitlementState _entitlements;
  EntitlementState get entitlements => _entitlements;

  DateTime get nowUtc => _clock().toUtc();
  bool get isSunPassActive => _entitlements.isSunPassActive(nowUtc);
  bool get isMonetizationBusy => _monetization.isBusy;
  bool get canClaimSunnySurgeToday =>
      _entitlements.canClaimSunnySurgeOnDay(_state.day) &&
      !_state.market.sunnySurgeActive;

  final ValueNotifier<GridPos?> hoverNotifier = ValueNotifier<GridPos?>(null);
  GridPos? get hoveredTile => hoverNotifier.value;

  GridPos? _inspectedTile;
  GridPos? get inspectedTile => _inspectedTile;

  /// Live inspector readout for whichever tile is currently tapped/inspected.
  TileInspectionInfo? get activeInspection {
    final target = _inspectedTile;
    if (target == null || !_state.inBounds(target)) return null;
    return _engine.describeTileAt(
      _state,
      target,
      isSunPassActive: isSunPassActive,
    );
  }

  String spotlightHarvestLabel = '👇 Harvest 🍅';
  String spotlightSellLabel = '👇 Sell at Stall 🏪';
  String spotlightPlantLabel = '👇 Tap 3× Plant 🌱';
  String spotlightStepDigLabel = '👇 1/3: Tap to Dig ⛏️';
  String spotlightStepPlantLabel = '👇 2/3: Tap to Plant 🌱';
  String spotlightStepWaterLabel = '👇 3/3: Tap to Water 💧';
  String landmarkHomesteadLabel = '🏡 Homestead';
  String landmarkRefillLabel = '🪣 Refill';
  String landmarkBarnLabel = '🏠 Barn';

  void syncLocalizedWorldLabels({
    required String spotlightHarvest,
    required String spotlightSell,
    required String spotlightPlant,
    String? spotlightStepDig,
    String? spotlightStepPlant,
    String? spotlightStepWater,
    required String landmarkHomestead,
    required String landmarkRefill,
    required String landmarkBarn,
  }) {
    spotlightHarvestLabel = spotlightHarvest;
    spotlightSellLabel = spotlightSell;
    spotlightPlantLabel = spotlightPlant;
    if (spotlightStepDig != null) spotlightStepDigLabel = spotlightStepDig;
    if (spotlightStepPlant != null) {
      spotlightStepPlantLabel = spotlightStepPlant;
    }
    if (spotlightStepWater != null) {
      spotlightStepWaterLabel = spotlightStepWater;
    }
    landmarkHomesteadLabel = landmarkHomestead;
    landmarkRefillLabel = landmarkRefill;
    landmarkBarnLabel = landmarkBarn;
  }

  GridPos? _lastPaintDragTile;

  String? _toastMessage;
  String? get toastMessage => _toastMessage;
  SolvilleToast? _toast;
  SolvilleToast? get toast => _toast;
  double _toastTimer = 0.0;

  Locale? _appLocale;
  Locale? get appLocale => _appLocale;

  bool _isPaused = false;
  bool get isPaused => _isPaused;

  bool get sfxEnabled => _sound.sfxEnabled;
  BgmTrack get bgmTrack => _sound.bgmTrack;
  double get bgmVolume => _sound.bgmVolume;
  bool get isSteamActive => _achievements.isSteamActive;

  FamilyPreferences _familyPrefs = const FamilyPreferences();
  bool get familyModeEnabled => _familyPrefs.familyModeEnabled;
  int get familyFarmNameIndex => _familyPrefs.familyFarmNameIndex;
  bool get isDailyFamilyActivityCompleted =>
      _familyPrefs.isDailyActivityCompletedForDay(_state.day);
  int get dailyFamilyActivityPromptIndex =>
      FamilyPreferencesService.dailyActivityPromptIndex(_state.day);

  double _hudRefreshAccumulator = 0.0;
  double _autoSaveAccumulator = 0.0;
  double _steamCallbackAccumulator = 0.0;
  int _lastHapticMs = -1000;
  _HapticKind _lastHapticKind = _HapticKind.selection;
  _HudSignature? _lastHudSignature;

  int _dayStartLifetimeCoins = 0;
  int _dayStartCratesHarvested = 0;
  int _dayStartWeedsCleared = 0;

  int _lastDayCoinsEarned = 0;
  int get lastDayCoinsEarned => _lastDayCoinsEarned;

  int _lastDayCratesHarvested = 0;
  int get lastDayCratesHarvested => _lastDayCratesHarvested;

  int _lastDayWeedsCleared = 0;
  int get lastDayWeedsCleared => _lastDayWeedsCleared;

  /// Callback hook so the Flame world spawns particles & floating popups.
  void Function(SimEvent event)? onVisualSimEvent;

  /// Callback hook to recenter camera on farmer.
  VoidCallback? onRequestCenterCamera;

  /// Callback hook to smoothly pan camera onto a specific farm tile.
  void Function(GridPos pos)? onRequestFocusTile;

  /// Optional UI hooks so clicking landmarks in the 2.5D world opens modals!
  VoidCallback? onRequestOpenMarketModal;
  VoidCallback? onRequestOpenHomesteadModal;
  VoidCallback? onRequestOpenSunPassModal;
  VoidCallback? onRequestOpenDayStatsModal;
  VoidCallback? onTutorialReplayed;

  Future<void> initialize() async {
    _achievements.initialize();
    _sound.initialize();

    if (!_hasExplicitInitialEntitlements) {
      _entitlements = await _saveRepo.loadEntitlementState();
    }

    unawaited(
      _monetization.initialize(
        onOwnedProductRestored: _handleOwnedProductRestored,
      ),
    );

    final audio = await _saveRepo.loadAudioSettings();
    _sound.sfxEnabled = audio.sfxEnabled;
    _sound.bgmTrack = audio.bgmTrack;
    _sound.bgmVolume = audio.bgmVolume;
    unawaited(_sound.applyBgmSettings());

    _appLocale = SolvilleLocaleHelper.parseLocaleCode(
      await _saveRepo.loadLocaleCode(),
    );

    _familyPrefs = await _familyPrefsService.load();

    final loaded = await _saveRepo.loadSave();
    if (loaded != null) {
      _state = _engine.ensureMinimumIslandSize(loaded);
      _ensureValidEquippedSelection();
      if (_state.gridSize != loaded.gridSize) {
        unawaited(_saveRepo.saveGame(_state));
      }
      for (final trophyId in _state.unlockedTrophies) {
        _achievements.unlockTrophyById(trophyId);
      }
    }
    _syncDayStartBaselines();
    _notifyHud();
  }

  void _syncDayStartBaselines() {
    _dayStartLifetimeCoins = _state.lifetimeCoinsEarned;
    _dayStartCratesHarvested = _state.totalCratesHarvested;
    _dayStartWeedsCleared = _state.weedsClearedCount;
    _lastDayCoinsEarned = 0;
    _lastDayCratesHarvested = 0;
    _lastDayWeedsCleared = 0;
  }

  Future<void> setAppLocale(Locale? locale) async {
    if (_appLocale == locale) return;
    _appLocale = locale;
    await _saveRepo.saveLocaleCode(SolvilleLocaleHelper.toStorageCode(locale));
    notifyListeners();
  }

  Future<void> setFamilyMode(bool enabled) async {
    if (_familyPrefs.familyModeEnabled == enabled) return;
    _familyPrefs = _familyPrefs.copyWith(familyModeEnabled: enabled);
    unawaited(_sound.playUiTap());
    await _familyPrefsService.saveFamilyMode(enabled);
    notifyListeners();
  }

  Future<void> setFamilyFarmName(int index) async {
    final safeIdx = FamilyPreferencesService.clampFarmNameIndex(index);
    if (_familyPrefs.familyFarmNameIndex == safeIdx) return;
    _familyPrefs = _familyPrefs.copyWith(familyFarmNameIndex: safeIdx);
    unawaited(_sound.playUiTap());
    await _familyPrefsService.saveFarmNameIndex(safeIdx);
    notifyListeners();
  }

  Future<void> toggleDailyFamilyActivity() async {
    final nextDay = isDailyFamilyActivityCompleted ? 0 : _state.day;
    _familyPrefs = _familyPrefs.copyWith(completedFamilyActivityDay: nextDay);
    unawaited(_sound.playUiTap());
    await _familyPrefsService.saveCompletedActivityDay(nextDay);
    notifyListeners();
  }

  /// Ensures browser autoplay unlocks background ambience on first user gesture.
  void notifyUserGestureForAudio() {
    unawaited(_sound.ensureBgmActive());
  }

  void onAppBackgrounded() {
    unawaited(_sound.pauseBgm());
    unawaited(_saveRepo.saveGame(_state));
  }

  void onAppResumed() {
    unawaited(_sound.ensureBgmActive());
  }

  double beeFlowerBonusAt(GridPos pos) =>
      _engine.computeBeeFlowerBonusAt(_state, pos);

  /// Called every frame by `SolvilleGame.update(dt)`.
  void advanceFrame(double dt) {
    var shouldNotify = false;
    if (_toastTimer > 0.0) {
      _toastTimer -= dt;
      if (_toastTimer <= 0.0 && (_toastMessage != null || _toast != null)) {
        _toastMessage = null;
        _toast = null;
        shouldNotify = true;
      }
    }

    _steamCallbackAccumulator += dt;
    if (_steamCallbackAccumulator >= 0.5) {
      _steamCallbackAccumulator = 0.0;
      _achievements.pumpCallbacks();
    }

    if (_isPaused) {
      if (shouldNotify) {
        _notifyHud();
      }
      return;
    }

    final result = _engine.tick(
      _state,
      dt,
      isSunPassActive: isSunPassActive,
      familyMode: _familyPrefs.familyModeEnabled,
    );
    _setState(result.state);
    final hasEvents = result.events.isNotEmpty;
    _dispatchEvents(result.events);

    _hudRefreshAccumulator += dt;
    if (hasEvents) {
      _hudRefreshAccumulator = 0.0;
      shouldNotify = true;
    } else if (_hudRefreshAccumulator >= 0.20) {
      _hudRefreshAccumulator = 0.0;
      final hasLiveHudTimer =
          _inspectedTile != null ||
          _state.actionQueue.isNotEmpty ||
          _state.farmer.workTimer > 0.0 ||
          _state.comboStreak > 0 ||
          _state.market.expressOrder != null ||
          _state.market.isRushActive;
      if (hasLiveHudTimer || _computeHudSignature() != _lastHudSignature) {
        shouldNotify = true;
      }
    }

    if (shouldNotify) {
      _notifyHud();
    }

    _autoSaveAccumulator += dt;
    if (_autoSaveAccumulator >= 15.0) {
      _autoSaveAccumulator = 0.0;
      unawaited(_saveRepo.saveGame(_state));
    }
  }

  void setHoveredTile(GridPos? pos) {
    if (hoverNotifier.value == pos) return;
    hoverNotifier.value = pos;
  }

  void inspectTile(GridPos? pos) {
    if (_inspectedTile == pos) return;
    _inspectedTile = pos;
    notifyListeners();
  }

  void handleTileTap(GridPos pos) {
    notifyUserGestureForAudio();
    if (!_state.inBounds(pos)) return;
    _inspectedTile = pos;

    final tile = _state.tileAt(pos);

    // Direct world-landmark shortcuts when appropriate!
    if (tile.structure == StructureType.farmhouse) {
      unawaited(_sound.playModalChime(opening: true));
      onRequestOpenHomesteadModal?.call();
      notifyListeners();
      return;
    }

    final willHaveCrates =
        _state.farmer.carriedCrates.isNotEmpty ||
        _state.actionQueue.any(
          (a) =>
              a.kind == ActionKind.harvest || a.kind == ActionKind.pickupCrate,
        );

    if (tile.structure == StructureType.marketStall && !willHaveCrates) {
      unawaited(_sound.playModalChime(opening: true));
      onRequestOpenMarketModal?.call();
      notifyListeners();
      return;
    }

    if (tile.structure == StructureType.barn &&
        !willHaveCrates &&
        _state.totalBarnCrates == 0) {
      unawaited(_sound.playModalChime(opening: true));
      onRequestOpenMarketModal?.call();
      notifyListeners();
      return;
    }

    if (tile.structure.requiresSunPass &&
        !isSunPassActive &&
        !tile.isReadyToHarvest &&
        _state.activeTool != ToolMode.remove) {
      final buildDef = SolvilleCatalog.buildItems.values
          .where((b) => b.name.isNotEmpty)
          .firstWhere(
            (b) => switch (tile.structure) {
              StructureType.sprinklerSolar =>
                b.type == BuildItemType.sprinklerSolar,
              StructureType.lemonTree => b.type == BuildItemType.lemonTree,
              StructureType.artisanPress =>
                b.type == BuildItemType.artisanPress,
              StructureType.beehive => b.type == BuildItemType.beehive,
              StructureType.cowPaddock => b.type == BuildItemType.cowPaddock,
              StructureType.flowerArch => b.type == BuildItemType.flowerArch,
              _ => false,
            },
            orElse: () =>
                SolvilleCatalog.buildItems[BuildItemType.artisanPress]!,
          );
      _promptSunPassFor(
        buildDef.name,
        toast: SolvilleToast(
          SolvilleToastKind.sunPassRequiredBuild,
          buildItem: buildDef.type,
        ),
      );
      return;
    }

    final prevQueueLen = _state.actionQueue.length;
    final result = _engine.enqueueTileTap(_state, pos);
    if (result.state.actionQueue.length == prevQueueLen &&
        tile.structure == StructureType.artisanPress &&
        isSunPassActive &&
        !tile.producerActive &&
        tile.producerCrates == 0) {
      toggleKettleRecipe(pos);
      return;
    }
    if (result.state.actionQueue.length > prevQueueLen) {
      final added = result.state.actionQueue.last;
      if (_warnIfActionNeedsCoins(added, tile)) {
        unawaited(_sound.playGentleError());
        _triggerHaptic(_HapticKind.selection);
        _notifyHud();
        return;
      }
      unawaited(_sound.playQueueTick(result.state.actionQueue.length));
    } else if (result.events.isEmpty) {
      final blockedBuildOrLane =
          (pos.y == 0 && tile.structure != StructureType.marketStall) ||
          (_state.activeTool == ToolMode.build &&
              (tile.structure != StructureType.none ||
                  tile.crop != null ||
                  tile.droppedCrate != null));
      unawaited(
        blockedBuildOrLane ? _sound.playGentleError() : _sound.playUiTap(),
      );
    }
    _applyStep(result, haptic: result.state.actionQueue.length > prevQueueLen);
  }

  bool _warnIfActionNeedsCoins(QueuedAction added, TileState tile) {
    switch (added.kind) {
      case ActionKind.placeBuild:
        final item = added.buildItem ?? _state.selectedBuildItem;
        final def = SolvilleCatalog.buildItems[item];
        if (def != null && _state.coins < def.cost) {
          _showToast(
            'Need ${def.cost}☀️ for ${def.name}!',
            toast: SolvilleToast(
              SolvilleToastKind.needCoinsForBuild,
              buildItem: item,
              cost: def.cost,
            ),
          );
          return true;
        }
      case ActionKind.compost:
        if (_state.coins < SolvilleCatalog.compostCost) {
          _showToast(
            'Need ${SolvilleCatalog.compostCost}☀️ for Rich Compost!',
            toast: const SolvilleToast(
              SolvilleToastKind.needCoinsForCompost,
              cost: SolvilleCatalog.compostCost,
            ),
          );
          return true;
        }
      case ActionKind.tendAnimal:
        final animal = tile.animal;
        final def = animal != null
            ? SolvilleCatalog.animals[animal.type]
            : null;
        if (def != null && _state.coins < def.tendCost) {
          _showToast(
            'Need ${def.tendCost}☀️ for animal feed!',
            toast: SolvilleToast(
              SolvilleToastKind.needCoinsForFeed,
              cost: def.tendCost,
            ),
          );
          return true;
        }
      case ActionKind.plant:
        final seed = added.seedId ?? _state.selectedSeed;
        final def = SolvilleCatalog.crops[seed];
        final isUnlocked = _state.unlockedSeeds.contains(seed);
        final hasTrial = (_state.trialSeeds[seed] ?? 0) > 0;
        if (def != null &&
            tile.ground != GroundType.weeds &&
            isUnlocked &&
            !hasTrial &&
            _state.coins < def.seedCost) {
          _showToast(
            'Need ${def.seedCost}☀️ for ${def.name} seeds!',
            toast: SolvilleToast(
              SolvilleToastKind.needCoinsForSeed,
              product: seed,
              cost: def.seedCost,
            ),
          );
          return true;
        }
      default:
        break;
    }
    return false;
  }

  /// Opens the Market & Barn modal (e.g. from the stall's on-canvas signpost).
  void openMarketModal() {
    notifyUserGestureForAudio();
    unawaited(_sound.playModalChime(opening: true));
    onRequestOpenMarketModal?.call();
    notifyListeners();
  }

  /// Cycles the active craft recipe on an idle Artisan Kettle at [pos].
  void toggleKettleRecipe(GridPos pos) {
    _applyStep(_engine.toggleKettleRecipe(_state, pos), haptic: true);
  }

  /// Awards +3☀️ when tapping a fluttering butterfly in the meadow.
  void boopButterfly(GridPos nearPos) {
    _applyStep(_engine.boopButterfly(_state, nearPos), haptic: true);
  }

  /// Shift+Drag row painting on PC/Steam or Sweep-mode drag on touch devices.
  bool _paintSweepMode = false;
  bool get paintSweepMode => _paintSweepMode;

  void togglePaintSweepMode() {
    notifyUserGestureForAudio();
    _paintSweepMode = !_paintSweepMode;
    unawaited(_sound.playUiTap());
    _triggerGentleHaptic();
    notifyListeners();
  }

  void resetPaintDrag() {
    _lastPaintDragTile = null;
  }

  void handlePaintDragTile(GridPos pos) {
    if (!_state.inBounds(pos) || _lastPaintDragTile == pos) return;
    _lastPaintDragTile = pos;
    _inspectedTile = pos;

    // Avoid combo-stacking multiple steps on the same tile during a drag sweep
    if (_state.actionQueue.any((a) => a.target == pos)) return;

    final tile = _state.tileAt(pos);
    final allowStructureSweep =
        _state.activeTool == ToolMode.remove && tile.structure.isRemovable;
    if (!allowStructureSweep &&
        tile.structure != StructureType.none &&
        tile.structure != StructureType.lemonTree &&
        tile.structure != StructureType.artisanPress &&
        tile.animal == null) {
      return;
    }

    final prevLen = _state.actionQueue.length;
    final result = _engine.enqueueTileTap(_state, pos);
    final added = result.state.actionQueue.length > prevLen;
    if (added) {
      unawaited(_sound.playQueueTick(result.state.actionQueue.length));
    }
    _applyStep(
      result,
      gestureAudio: false,
      haptic: added,
    );
  }

  void handleTileSecondaryTap(GridPos pos) {
    notifyUserGestureForAudio();
    final before = _state.actionQueue.length;
    _setState(_engine.cancelActionsAt(_state, pos));
    if (_state.actionQueue.length < before) {
      unawaited(_sound.playUiTap());
      _triggerGentleHaptic();
      _notifyHud();
    }
  }

  /// Soft wooden UI click for HUD buttons, tabs & chips (honors SFX settings).
  void playUiTap() {
    notifyUserGestureForAudio();
    unawaited(_sound.playUiTap());
  }

  /// Airy open/close accent for modals & panels (honors SFX settings).
  void playModalChime({required bool opening}) {
    notifyUserGestureForAudio();
    unawaited(_sound.playModalChime(opening: opening));
  }

  /// Cancels only the most recently queued task cleanly without wiping the queue.
  void undoLastQueuedAction() {
    notifyUserGestureForAudio();
    if (_state.actionQueue.isEmpty) return;
    _setState(_engine.undoLastAction(_state));
    unawaited(_sound.playUiTap());
    _triggerGentleHaptic();
    _notifyHud();
  }

  void clearActionQueue() {
    notifyUserGestureForAudio();
    if (_state.actionQueue.isEmpty) return;
    _setState(_engine.clearQueue(_state));
    unawaited(_sound.playUiTap());
    _triggerGentleHaptic();
    _notifyHud();
  }

  /// Focuses the Market Stall and queues crate delivery when carrying crates,
  /// or opens the Market modal when hands are empty.
  void deliverCarriedCratesToStall() {
    notifyUserGestureForAudio();
    if (_state.farmer.carriedCrates.isNotEmpty) {
      _inspectedTile = FarmSimulationEngine.marketStallPos;
      onRequestFocusTile?.call(FarmSimulationEngine.marketStallPos);
      final alreadyQueued = _state.actionQueue.any(
        (a) =>
            a.target == FarmSimulationEngine.marketStallPos &&
            a.kind == ActionKind.sellAtStall,
      );
      if (!alreadyQueued) {
        final prevLen = _state.actionQueue.length;
        final result = _engine.enqueueTileTap(
          _state,
          FarmSimulationEngine.marketStallPos,
        );
        if (result.state.actionQueue.length > prevLen) {
          unawaited(_sound.playQueueTick(result.state.actionQueue.length));
        }
        _applyStep(result, haptic: true);
      } else {
        unawaited(_sound.playUiTap());
        _triggerGentleHaptic();
        notifyListeners();
      }
    } else {
      openMarketModal();
    }
  }

  void untillTile(GridPos pos) {
    final prevLen = _state.actionQueue.length;
    final result = _engine.enqueueUntillAt(_state, pos);
    final added = result.state.actionQueue.length > prevLen;
    _applyStep(result, haptic: added);
  }

  void expandIsle() => purchaseUpgrade(UpgradeTrack.farmExpansion);

  void claimActiveQuestReward() => _applyStep(
    _engine.claimActiveQuestReward(_state),
    haptic: true,
    save: true,
  );

  void claimOrFocusActiveQuest({
    required void Function(int initialTab) onOpenShop,
    required VoidCallback onOpenMarket,
  }) {
    notifyUserGestureForAudio();
    final quest = _state.activeQuest;
    if (quest == null) return;
    if (_state.activeQuestProgress.isReadyToClaim) {
      claimActiveQuestReward();
      return;
    }

    switch (quest.id) {
      case QuestId.buyGloves:
        onOpenShop(0);
      case QuestId.unlockStrawberry:
        onOpenShop(1);
      case QuestId.buildCoopOrExpand:
        onOpenShop(2);
      case QuestId.firstSale:
      case QuestId.fulfillVillageOrder:
        if (_state.farmer.carriedCrates.isNotEmpty) {
          _inspectedTile = FarmSimulationEngine.marketStallPos;
          onRequestFocusTile?.call(FarmSimulationEngine.marketStallPos);
          final result = _engine.enqueueTileTap(
            _state,
            FarmSimulationEngine.marketStallPos,
          );
          _applyStep(result, haptic: true);
        } else {
          onOpenMarket();
        }
      case QuestId.enrichCompost:
        selectTool(ToolMode.compost);
        final soilPos = _findFirstMatchingTile(
          (t) => t.ground == GroundType.soil && !t.fertilized,
        );
        if (soilPos != null) {
          _inspectedTile = soilPos;
          onRequestFocusTile?.call(soilPos);
        }
        notifyListeners();
      case QuestId.buildSprinkler:
        selectBuildItem(BuildItemType.sprinklerRotary);
        final openPos = _findFirstMatchingTile(
          (t) =>
              t.structure == StructureType.none &&
              t.crop == null &&
              t.ground == GroundType.grass,
        );
        if (openPos != null) {
          _inspectedTile = openPos;
          onRequestFocusTile?.call(openPos);
        }
        notifyListeners();
      case QuestId.firstHarvest:
        selectTool(ToolMode.smart);
        final ripePos =
            _findFirstMatchingTile((t) => t.crop != null && t.crop!.isRipe) ??
            const GridPos(4, 3);
        _inspectedTile = ripePos;
        onRequestFocusTile?.call(ripePos);
        notifyListeners();
      case QuestId.smartComboPlant:
        selectTool(ToolMode.smart);
        final emptyPos =
            _findFirstMatchingTile(
              (t) =>
                  t.structure == StructureType.none &&
                  t.landmark == LandmarkKind.none &&
                  t.crop == null &&
                  (t.ground == GroundType.soil || t.ground == GroundType.grass),
            ) ??
            const GridPos(6, 3);
        _inspectedTile = emptyPos;
        onRequestFocusTile?.call(emptyPos);
        notifyListeners();
      case QuestId.clearWeeds:
        selectTool(ToolMode.smart);
        final weedPos = _findFirstMatchingTile(
          (t) => t.ground == GroundType.weeds,
        );
        if (weedPos != null) {
          _inspectedTile = weedPos;
          onRequestFocusTile?.call(weedPos);
        }
        notifyListeners();
    }
  }

  GridPos? _findFirstMatchingTile(bool Function(TileState tile) predicate) {
    for (var y = 1; y < _state.gridSize; y++) {
      for (var x = 0; x < _state.gridSize; x++) {
        final pos = GridPos(x, y);
        if (predicate(_state.tileAt(pos))) return pos;
      }
    }
    return null;
  }

  void queueAllReadyHarvests() =>
      _applyStep(_engine.queueAllReadyHarvests(_state), haptic: true);

  void queueAllThirstyPlots() =>
      _applyStep(_engine.queueAllThirstyPlots(_state), haptic: true);

  void selectTool(ToolMode tool) {
    _inspectedTile = null;
    unawaited(_sound.playUiTap());
    _applyState(_engine.selectTool(_state, tool), haptic: true);
  }

  void selectSeed(ProductId seed) {
    final hasTrial = (_state.trialSeeds[seed] ?? 0) > 0;
    if (SolvilleCatalog.isCropSunPassOnly(seed) &&
        !isSunPassActive &&
        !hasTrial) {
      _promptSunPassFor(
        '${SolvilleCatalog.productName(seed)} seeds',
        toast: SolvilleToast(
          SolvilleToastKind.sunPassRequiredSeed,
          product: seed,
        ),
      );
      return;
    }
    if (_state.hasSeedAccess(seed)) {
      unawaited(_sound.playUiTap());
    } else {
      unawaited(_sound.playGentleError());
    }
    _applyState(_engine.selectSeed(_state, seed), haptic: true);
  }

  void selectBuildItem(BuildItemType item) {
    if (SolvilleCatalog.isBuildSunPassOnly(item) && !isSunPassActive) {
      final name = SolvilleCatalog.buildItems[item]?.name ?? 'Structure';
      _promptSunPassFor(
        name,
        toast: SolvilleToast(
          SolvilleToastKind.sunPassRequiredBuild,
          buildItem: item,
        ),
      );
      return;
    }
    unawaited(_sound.playUiTap());
    _applyState(_engine.selectBuildItem(_state, item), haptic: true);
  }

  void setPricingStance(PricingStance stance) {
    unawaited(_sound.playUiTap());
    _applyState(
      _engine.setPricingStance(_state, stance),
      gestureAudio: false,
      haptic: true,
      save: true,
    );
  }

  void stockStallFromBarn(ProductId product) {
    final prevStallLen = _state.market.stallCrates.length;
    final res = _engine.moveBarnCrateToStall(_state, product);
    final moved = res.state.market.stallCrates.length > prevStallLen;
    if (moved) {
      unawaited(_sound.playCrateStock());
    }
    _applyStep(
      res,
      gestureAudio: false,
      haptic: moved,
      hapticKind: _HapticKind.light,
      save: moved,
    );
  }

  void stockAllBoomFromBarn() {
    final plan = <({ProductId product, int maxCount})>[
      for (final entry in _sortedHotBarnEntries())
        (product: entry.key, maxCount: entry.value),
    ];
    _moveBarnPlanToStall(plan);
  }

  /// Stocks the Market Stall from Barn inventory in priority order:
  /// Express Order -> Daily Request -> Boom (+45%) -> High (+20%).
  void stockAllForActiveOrders() {
    notifyUserGestureForAudio();
    final market = _state.market;
    final stallCounts = <ProductId, int>{};
    for (final item in market.stallCrates) {
      stallCounts[item] = (stallCounts[item] ?? 0) + 1;
    }

    final plannedCounts = <ProductId, int>{};
    final plan = <({ProductId product, int maxCount})>[];

    void reserveForOrder(ProductId product, int remainingNeeded) {
      if (remainingNeeded <= 0) return;
      final onStall = stallCounts[product] ?? 0;
      final alreadyPlanned = plannedCounts[product] ?? 0;
      final inBarn = _state.barnStock[product] ?? 0;
      final availableInBarn = inBarn - alreadyPlanned;
      final missing = remainingNeeded - onStall - alreadyPlanned;
      if (missing <= 0 || availableInBarn <= 0) return;
      final take = missing < availableInBarn ? missing : availableInBarn;
      plannedCounts[product] = alreadyPlanned + take;
      plan.add((product: product, maxCount: take));
    }

    final express = market.expressOrder;
    if (express != null && !express.isCompleted && !express.isExpired) {
      reserveForOrder(
        express.product,
        express.requiredCount - express.deliveredCount,
      );
    }

    final daily = market.dailyRequest;
    if (daily != null && !daily.isCompleted) {
      reserveForOrder(
        daily.product,
        daily.requiredCount - daily.deliveredCount,
      );
    }

    for (final entry in _sortedHotBarnEntries()) {
      final alreadyPlanned = plannedCounts[entry.key] ?? 0;
      final remaining = entry.value - alreadyPlanned;
      if (remaining > 0) {
        plannedCounts[entry.key] = alreadyPlanned + remaining;
        plan.add((product: entry.key, maxCount: remaining));
      }
    }

    _moveBarnPlanToStall(plan);
  }

  List<MapEntry<ProductId, int>> _sortedHotBarnEntries() {
    return _state.barnStock.entries
        .where((e) {
          if (e.value <= 0) return false;
          final t = _state.market.trendFor(e.key);
          return t == MarketTrend.boom || t == MarketTrend.high;
        })
        .toList()
      ..sort((a, b) {
        final ta = _state.market.trendFor(a.key) == MarketTrend.boom ? 0 : 1;
        final tb = _state.market.trendFor(b.key) == MarketTrend.boom ? 0 : 1;
        return ta.compareTo(tb);
      });
  }

  void _moveBarnPlanToStall(List<({ProductId product, int maxCount})> plan) {
    var moved = 0;
    for (final step in plan) {
      for (var i = 0; i < step.maxCount; i++) {
        final prevLen = _state.market.stallCrates.length;
        final res = _engine.moveBarnCrateToStall(_state, step.product);
        _setState(res.state);
        _dispatchEvents(res.events);
        if (_state.market.stallCrates.length == prevLen) {
          // Stall reached max capacity; avoid spamming stallFull events.
          break;
        }
        moved++;
      }
      if (_state.market.stallCrates.length >= MarketState.maxStallSlots) {
        break;
      }
    }
    if (moved > 0) {
      unawaited(_sound.playCrateStock());
      _triggerHaptic(_HapticKind.light);
      unawaited(_saveRepo.saveGame(_state));
    }
    _notifyHud();
  }

  void unlockSeedLicense(ProductId cropId) {
    if (SolvilleCatalog.isCropSunPassOnly(cropId) && !isSunPassActive) {
      _promptSunPassFor(
        '${SolvilleCatalog.productName(cropId)} license',
        toast: SolvilleToast(
          SolvilleToastKind.sunPassRequiredSeedLicense,
          product: cropId,
        ),
      );
      return;
    }
    _applyStep(
      _engine.unlockSeedLicense(_state, cropId),
      gestureAudio: false,
      save: true,
    );
  }

  void purchaseUpgrade(UpgradeTrack track) {
    final currentTier = _state.upgradeTier(track);
    if (SolvilleCatalog.isNextUpgradeSunPassOnly(track, currentTier) &&
        !isSunPassActive) {
      final nextDef = SolvilleCatalog.nextUpgradeFor(track, currentTier);
      _promptSunPassFor(
        nextDef?.name ?? 'Upgrade',
        toast: SolvilleToast(
          SolvilleToastKind.sunPassRequiredUpgrade,
          upgradeTrack: track,
          tier: currentTier + 1,
        ),
      );
      return;
    }
    _applyStep(_engine.purchaseUpgrade(_state, track), save: true);
  }

  void openSunPassModal() {
    notifyUserGestureForAudio();
    unawaited(_sound.playModalChime(opening: true));
    onRequestOpenSunPassModal?.call();
    notifyListeners();
  }

  void _promptSunPassFor(String itemName, {SolvilleToast? toast}) {
    unawaited(_sound.playModalChime(opening: true));
    _showToast(
      '☀️ $itemName is part of the Cozy Version! Unlock everything forever with a one-time purchase.',
      toast: toast,
    );
    onRequestOpenSunPassModal?.call();
    notifyListeners();
  }

  void _ensureValidEquippedSelection() {
    if (isSunPassActive) return;
    var next = _state;
    if (SolvilleCatalog.isCropSunPassOnly(next.selectedSeed) &&
        (_state.trialSeeds[next.selectedSeed] ?? 0) <= 0) {
      next = next.copyWith(selectedSeed: ProductId.tomato);
    }
    if (SolvilleCatalog.isBuildSunPassOnly(next.selectedBuildItem)) {
      next = next.copyWith(selectedBuildItem: BuildItemType.sprinklerRotary);
    }
    _state = next;
  }

  /// Activates the daily "Sunny Surge" (Sunshower 100% hydration + +25% Market Boost).
  /// Included free every day once the Full Game is unlocked.
  Future<bool> activateSunnySurge() async {
    notifyUserGestureForAudio();
    if (!canClaimSunnySurgeToday) {
      _showToast(
        '🌦️ Sunny Surge is already active for Day ${_state.day}!',
        toast: SolvilleToast(
          SolvilleToastKind.sunnySurgeAlreadyActive,
          day: _state.day,
        ),
      );
      notifyListeners();
      return false;
    }

    if (!isSunPassActive) {
      _promptSunPassFor('Sunny Surge');
      return false;
    }

    final step = _engine.activateSunnySurge(_state);
    _entitlements = _entitlements.copyWith(lastSunnySurgeDay: _state.day);
    await _saveRepo.saveEntitlementState(_entitlements);
    _applyStep(step, gestureAudio: false, haptic: true, save: true);
    return true;
  }

  /// Purchases the one-time Full Game / Lifetime Cozy Edition unlock.
  Future<bool> purchaseLifetimePass() async {
    notifyUserGestureForAudio();
    notifyListeners();
    final res = await _monetization.purchaseLifetimePass();
    if (!res.isSuccess) {
      _showToast(
        'Purchase cancelled.',
        toast: const SolvilleToast(SolvilleToastKind.purchaseCancelled),
      );
      notifyListeners();
      return false;
    }
    _entitlements = _entitlements.copyWith(hasLifetimePass: true);
    await _saveRepo.saveEntitlementState(_entitlements);
    unawaited(_sound.playForEvent(SimEventType.trophyUnlocked));
    _showToast(
      '👑 Thank you! Solville Lifetime Cozy Edition is yours forever!',
      toast: const SolvilleToast(SolvilleToastKind.lifetimePassActivated),
    );
    notifyListeners();
    return true;
  }

  /// Restores previous Full Game purchases from the platform store.
  Future<void> restorePurchases() async {
    notifyUserGestureForAudio();
    notifyListeners();
    final restored = await _monetization.restorePurchases();
    final hasLifetime =
        restored.contains(EntitlementState.lifetimePassProductId) ||
        restored.contains('solville_sun_pass_yearly');
    if (hasLifetime) {
      _entitlements = _entitlements.copyWith(hasLifetimePass: true);
      await _saveRepo.saveEntitlementState(_entitlements);
      _showToast(
        '✅ Restored your Solville Cozy Version purchase!',
        toast: const SolvilleToast(SolvilleToastKind.purchasesRestored),
      );
    } else {
      _showToast(
        'No previous store purchases found for this account.',
        toast: const SolvilleToast(SolvilleToastKind.noPreviousPurchases),
      );
    }
    notifyListeners();
  }

  void restToNextMorning() =>
      _applyStep(_engine.advanceToNextMorning(_state), save: true);

  void togglePause() {
    _isPaused = !_isPaused;
    notifyListeners();
  }

  void toggleSfx() {
    _sound.sfxEnabled = !_sound.sfxEnabled;
    unawaited(_persistAudioSettings());
    notifyListeners();
  }

  Future<void> setBgmTrack(BgmTrack track) async {
    await _sound.applyBgmSettings(track: track);
    await _persistAudioSettings();
    notifyListeners();
  }

  Future<void> cycleBgmTrack() async {
    final nextIndex = (_sound.bgmTrack.index + 1) % BgmTrack.values.length;
    await setBgmTrack(BgmTrack.values[nextIndex]);
    _showToast(
      'Ambience: ${_sound.bgmTrack.label}',
      toast: SolvilleToast(
        SolvilleToastKind.ambienceChanged,
        bgmTrack: _sound.bgmTrack,
      ),
    );
  }

  Future<void> setBgmVolume(double volume) async {
    await _sound.applyBgmSettings(volume: volume);
    await _persistAudioSettings();
    notifyListeners();
  }

  Future<void> _persistAudioSettings() {
    return _saveRepo.saveAudioSettings(
      SavedAudioSettings(
        sfxEnabled: _sound.sfxEnabled,
        bgmTrack: _sound.bgmTrack,
        bgmVolume: _sound.bgmVolume,
      ),
    );
  }

  Future<void> saveNow({bool showToast = true}) async {
    await _saveRepo.saveGame(_state);
    if (showToast) {
      _showToast(
        '💾 Farm progress saved!',
        toast: const SolvilleToast(SolvilleToastKind.farmSaved),
      );
      notifyListeners();
    }
  }

  /// Handles Android system back gestures on the root screen by dismissing
  /// transient selections/queues first and auto-saving farm state.
  bool handleBackNavigation() {
    if (_inspectedTile != null) {
      clearInspectedTile();
      return true;
    }
    if (_state.actionQueue.isNotEmpty) {
      clearActionQueue();
      return true;
    }
    if (_state.activeTool != ToolMode.smart) {
      selectTool(ToolMode.smart);
      return true;
    }
    unawaited(_saveRepo.saveGame(_state));
    return false;
  }

  Future<void> resetNewFarm() async {
    await _saveRepo.clearSave();
    _state = _engine.createNewGame();
    _lastCoinDelta = 0;
    _syncDayStartBaselines();
    _inspectedTile = null;
    _showToast(
      '🌱 Started a fresh sunny farm in Solville!',
      toast: const SolvilleToast(SolvilleToastKind.startedFreshFarm),
    );
    await _saveRepo.saveGame(_state);
    onRequestCenterCamera?.call();
    notifyListeners();
  }

  void requestCenterCamera() {
    onRequestCenterCamera?.call();
  }

  /// Restarts the 3-step visual tutorial without wiping the current farm save.
  Future<void> replayTutorial() async {
    notifyUserGestureForAudio();
    _inspectedTile = null;
    _paintSweepMode = false;
    final result = _engine.replayTutorial(_state);
    _applyStep(result, haptic: true, save: true);
    final target =
        _findFirstMatchingTile((t) => t.crop != null && t.crop!.isRipe) ??
        const GridPos(4, 3);
    onRequestFocusTile?.call(target);
    onTutorialReplayed?.call();
    notifyListeners();
  }

  /// Focuses the Stone Well and queues a refill when the watering can isn't full.
  void refillOrFocusWell() {
    notifyUserGestureForAudio();
    _inspectedTile = FarmSimulationEngine.wellPos;
    onRequestFocusTile?.call(FarmSimulationEngine.wellPos);
    if (_state.farmer.waterCharges < _state.maxWaterCharges &&
        !_state.actionQueue.any((a) => a.kind == ActionKind.refillWater)) {
      final result = _engine.enqueueTileTap(
        _state,
        FarmSimulationEngine.wellPos,
      );
      _applyStep(result, haptic: true);
    } else {
      notifyListeners();
    }
  }

  void clearInspectedTile() {
    _inspectedTile = null;
    notifyListeners();
  }

  void _applyState(
    GameState nextState, {
    bool gestureAudio = true,
    bool haptic = false,
    _HapticKind hapticKind = _HapticKind.selection,
    bool save = false,
  }) {
    if (gestureAudio) notifyUserGestureForAudio();
    _setState(nextState);
    if (haptic) _triggerHaptic(hapticKind);
    if (save) unawaited(_saveRepo.saveGame(_state));
    _notifyHud();
  }

  void _applyStep(
    SimulationStepResult result, {
    bool gestureAudio = true,
    bool haptic = false,
    _HapticKind hapticKind = _HapticKind.selection,
    bool save = false,
  }) {
    if (gestureAudio) notifyUserGestureForAudio();
    _setState(result.state);
    final eventHaptic = _dispatchEvents(result.events);
    if (haptic && eventHaptic == null) _triggerHaptic(hapticKind);
    if (save) unawaited(_saveRepo.saveGame(_state));
    _notifyHud();
  }

  static const Set<SolvilleToastKind> _routineVisualOnlyToasts =
      <SolvilleToastKind>{
        SolvilleToastKind.waterRefilled,
        SolvilleToastKind.storedInBarn,
        SolvilleToastKind.soldCrate,
        SolvilleToastKind.queuedHarvests,
        SolvilleToastKind.queuedWatering,
        SolvilleToastKind.noHarvestsReady,
        SolvilleToastKind.allCropsHydrated,
        SolvilleToastKind.placedBuild,
        SolvilleToastKind.fedAnimal,
        SolvilleToastKind.simmeringPreserves,
        SolvilleToastKind.queuedUntill,
        SolvilleToastKind.harvestCratesFirst,
        SolvilleToastKind.newDay,
      };

  static const Set<SolvilleToastKind> _errorHintToasts = <SolvilleToastKind>{
    SolvilleToastKind.actionQueueFull,
    SolvilleToastKind.stallFull,
    SolvilleToastKind.needCoinsSeedLicense,
    SolvilleToastKind.needCoinsForUpgrade,
    SolvilleToastKind.pathBlocked,
    SolvilleToastKind.needCoinsForSeed,
    SolvilleToastKind.needCoinsForCompost,
    SolvilleToastKind.handsFull,
    SolvilleToastKind.harvestCratesFirst,
    SolvilleToastKind.needCoinsForFeed,
    SolvilleToastKind.needCoinsForBuild,
  };

  _HapticKind? _hapticForEvent(SimEventType type) {
    return switch (type) {
      SimEventType.harvest ||
      SimEventType.goldenHarvest ||
      SimEventType.shopPurchase ||
      SimEventType.trophyUnlocked ||
      SimEventType.questCompleted ||
      SimEventType.expressOrderFulfilled ||
      SimEventType.landmarkDiscovered => _HapticKind.medium,
      SimEventType.dig ||
      SimEventType.plant ||
      SimEventType.water ||
      SimEventType.refill ||
      SimEventType.compost ||
      SimEventType.weedTreasure ||
      SimEventType.butterflyBoop ||
      SimEventType.coinsEarned ||
      SimEventType.kettleRecipeChanged => _HapticKind.light,
      SimEventType.sprinklerPulse ||
      SimEventType.villageRushStarted ||
      SimEventType.newDay ||
      SimEventType.statusHint => null,
    };
  }

  _HapticKind? _dispatchEvents(List<SimEvent> events) {
    _HapticKind? bestHaptic;
    for (final event in events) {
      onVisualSimEvent?.call(event);
      final kind = event.toast?.kind;
      var eventHaptic = _hapticForEvent(event.type);

      if (event.type == SimEventType.harvest && event.amount >= 2) {
        unawaited(_sound.playHarvestCombo(event.amount));
      } else if (event.type == SimEventType.statusHint) {
        if (kind == SolvilleToastKind.soldCrate ||
            kind == SolvilleToastKind.storedInBarn) {
          unawaited(_sound.playCrateStock());
          eventHaptic = _HapticKind.light;
        } else if (kind == SolvilleToastKind.queuedHarvests ||
            kind == SolvilleToastKind.queuedWatering) {
          unawaited(_sound.playQueueTick(_state.actionQueue.length));
        } else if (kind != null && _errorHintToasts.contains(kind)) {
          unawaited(_sound.playGentleError());
        } else if (kind == SolvilleToastKind.noHarvestsReady ||
            kind == SolvilleToastKind.allCropsHydrated) {
          unawaited(_sound.playUiTap());
        }
      } else {
        unawaited(_sound.playForEvent(event.type));
      }

      if (eventHaptic != null &&
          (bestHaptic == null || eventHaptic.index > bestHaptic.index)) {
        bestHaptic = eventHaptic;
      }

      if (event.type == SimEventType.trophyUnlocked && event.trophyId != null) {
        _achievements.unlockTrophyById(event.trophyId!);
        unawaited(_saveRepo.saveGame(_state));
      }

      if (event.type == SimEventType.newDay) {
        _lastDayCoinsEarned =
            (_state.lifetimeCoinsEarned - _dayStartLifetimeCoins).clamp(
              0,
              999999,
            );
        _lastDayCratesHarvested =
            (_state.totalCratesHarvested - _dayStartCratesHarvested).clamp(
              0,
              999999,
            );
        _lastDayWeedsCleared = (_state.weedsClearedCount - _dayStartWeedsCleared)
            .clamp(0, 999999);
        _dayStartLifetimeCoins = _state.lifetimeCoinsEarned;
        _dayStartCratesHarvested = _state.totalCratesHarvested;
        _dayStartWeedsCleared = _state.weedsClearedCount;
        onRequestOpenDayStatsModal?.call();
      }

      final suppressToast =
          kind != null && _routineVisualOnlyToasts.contains(kind);
      if (!suppressToast &&
          event.message != null &&
          event.message!.isNotEmpty) {
        _showToast(event.message!, toast: event.toast);
      }
    }
    if (bestHaptic != null) {
      _triggerHaptic(bestHaptic);
    }
    return bestHaptic;
  }

  void _showToast(String message, {SolvilleToast? toast}) {
    _toastMessage = message;
    _toast = toast;
    _toastTimer = 4.2;
  }

  _HudSignature _computeHudSignature() {
    final req = _state.market.dailyRequest;
    return (
      coins: _state.coins,
      waterCharges: _state.farmer.waterCharges,
      carriedCrates: _state.farmer.carriedCrates.length,
      barnCrates: _state.totalBarnCrates,
      stallCrates: _state.market.stallCrates.length,
      day: _state.day,
      weather: _state.weather,
      readyHarvests: _state.readyHarvestCount,
      thirstyPlots: _state.thirstyPlotCount,
      claimedQuests: _state.claimedQuestsCount,
      unlockedTrophies: _state.unlockedTrophies.length,
      onboardingStep: _state.onboardingStep,
      dailyDelivered: req?.deliveredCount ?? 0,
      dailyCompleted: req?.isCompleted ?? false,
    );
  }

  void _notifyHud() {
    _lastHudSignature = _computeHudSignature();
    notifyListeners();
  }

  void _triggerGentleHaptic() => _triggerHaptic(_HapticKind.selection);

  void _triggerHaptic(_HapticKind kind) {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return;
    }
    final nowMs = _clock().millisecondsSinceEpoch;
    final elapsedMs = nowMs - _lastHapticMs;
    if (elapsedMs >= 0 && elapsedMs < 45 && kind.index <= _lastHapticKind.index) {
      return;
    }
    _lastHapticMs = nowMs;
    _lastHapticKind = kind;
    switch (kind) {
      case _HapticKind.selection:
        unawaited(HapticFeedback.selectionClick());
      case _HapticKind.light:
        unawaited(HapticFeedback.lightImpact());
      case _HapticKind.medium:
        unawaited(HapticFeedback.mediumImpact());
    }
  }

  void _handleOwnedProductRestored(String productId) {
    if ((productId == EntitlementState.lifetimePassProductId ||
            productId == 'solville_sun_pass_yearly') &&
        !_entitlements.hasLifetimePass) {
      _entitlements = _entitlements.copyWith(hasLifetimePass: true);
      unawaited(_saveRepo.saveEntitlementState(_entitlements));
      notifyListeners();
    }
  }

  @override
  void dispose() {
    hoverNotifier.dispose();
    _monetization.dispose();
    unawaited(_saveRepo.saveGame(_state));
    unawaited(_sound.dispose());
    super.dispose();
  }
}
