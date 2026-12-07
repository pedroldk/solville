import 'dart:math' as math;
import 'dart:typed_data';

import '../models/catalog.dart';
import '../models/game_state.dart';
import '../models/grid_pos.dart';
import '../models/market_state.dart';
import '../models/solville_toast.dart';
import '../models/tile_state.dart';
import '../pathfinding/astar_pathfinder.dart';
import 'farm_map_generator.dart';
import 'market_simulator.dart';
import 'trophy_evaluator.dart';

/// Result of a simulation update or player command.
class SimulationStepResult {
  const SimulationStepResult({
    required this.state,
    this.events = const <SimEvent>[],
  });

  final GameState state;
  final List<SimEvent> events;
}

/// Concise, readable summary of a hovered or inspected tile plus what
/// tapping it next will do.
class TileInspectionInfo {
  const TileInspectionInfo({
    required this.pos,
    required this.emoji,
    required this.title,
    required this.statusSummary,
    required this.nextTapHint,
    this.canQuickUntill = false,
    this.canCycleKettleRecipe = false,
    this.nextActionKind,
    this.nextSeedId,
    this.nextBuildItem,
    this.beeBonusPct = 0,
    this.willHaveCrates = false,
  });

  final GridPos pos;
  final String emoji;
  final String title;
  final String statusSummary;
  final String nextTapHint;
  final bool canQuickUntill;
  final bool canCycleKettleRecipe;
  final ActionKind? nextActionKind;
  final ProductId? nextSeedId;
  final BuildItemType? nextBuildItem;
  final int beeBonusPct;
  final bool willHaveCrates;
}

/// Deterministic core simulation engine for Solville.
class FarmSimulationEngine {
  FarmSimulationEngine({
    math.Random? random,
    this.pathfinder = const AStarPathfinder(),
  }) : _rng = random ?? math.Random();

  static const GridPos farmhousePos = FarmMapGenerator.farmhousePos;
  static const GridPos wellPos = FarmMapGenerator.wellPos;
  static const GridPos barnPos = FarmMapGenerator.barnPos;
  static const GridPos marketStallPos = FarmMapGenerator.marketStallPos;

  /// Duration of one full cozy daylight cycle in seconds (~6 minutes).
  static const double dayLengthSeconds = 360.0;

  final math.Random _rng;
  final AStarPathfinder pathfinder;

  /// Creates a welcoming, immediately lively starter farm (`11×11` isle).
  GameState createNewGame() {
    const gridSize = SolvilleCatalog.starterGridSize;
    final tiles = FarmMapGenerator.createStarterTiles(gridSize);
    final unlockedSeeds = <ProductId>{ProductId.tomato, ProductId.carrot};
    final market = MarketSimulator.generateMorningMarket(
      rng: _rng,
      unlockedSeeds: unlockedSeeds,
      existingStallCrates: const <ProductId>[],
      pricing: PricingStance.fair,
      extraAccessible: const <ProductId>[],
    );

    return GameState(
      gridSize: gridSize,
      tiles: tiles,
      farmer: const FarmerState(x: 3.0, y: 3.0, waterCharges: 5),
      actionQueue: const <QueuedAction>[],
      nextActionId: 1,
      coins: 90,
      lifetimeCoinsEarned: 0,
      day: 1,
      dayProgress: 0.12,
      weather: WeatherType.sunny,
      activeTool: ToolMode.smart,
      selectedSeed: ProductId.tomato,
      selectedBuildItem: BuildItemType.sprinklerRotary,
      unlockedSeeds: unlockedSeeds,
      barnStock: const <ProductId, int>{},
      market: market,
      upgradeTiers: const <UpgradeTrack, int>{},
      unlockedTrophies: const <String>{},
      totalCratesHarvested: 0,
      boomCratesSold: 0,
      compostedPlotsCount: 0,
      requestsCompleted: 0,
      onboardingStep: 0,
    );
  }

  /// Synchronizes a loaded save's grid size with its purchased expansion tier
  /// (`11×11` at tier 0, expanding `+3` per tier) while keeping all player content.
  GameState ensureMinimumIslandSize(GameState state) {
    final targetSize = SolvilleCatalog.gridSizeForExpansionTier(
      state.upgradeTier(UpgradeTrack.farmExpansion),
    );
    return FarmMapGenerator.syncFarmGridToSize(state, targetSize);
  }

  /// Advances the world by [dt] seconds (clamped for frame stability).
  SimulationStepResult tick(
    GameState state,
    double dt, {
    bool isSunPassActive = true,
    bool familyMode = false,
  }) {
    final safeDt = dt.clamp(0.0, 0.25);
    if (safeDt <= 0.0) {
      return SimulationStepResult(state: state);
    }

    final events = <SimEvent>[];
    var current = state;

    // 1. Daylight & combo streak decay
    if (current.comboTimer > 0.0) {
      final remCombo = current.comboTimer - safeDt;
      current = remCombo <= 0.0
          ? current.copyWith(comboStreak: 0, comboTimer: 0.0)
          : current.copyWith(comboTimer: remCombo);
    }

    final nextDayProgress = current.dayProgress + (safeDt / dayLengthSeconds);
    if (nextDayProgress >= 1.0) {
      final advanced = advanceToNextMorning(current);
      current = advanced.state;
      events.addAll(advanced.events);
    } else {
      current = current.copyWith(dayProgress: nextDayProgress);
    }

    // 2. Soil moisture, crops, sprinklers, orchard trees, artisan press & animals
    current = _tickTilesAndAutomation(
      current,
      safeDt,
      events,
      isSunPassActive: isSunPassActive,
      familyMode: familyMode,
    );

    // 3. Townsfolk purchases, Village Rush & timed Express Orders
    // In Cozy Family Mode, Express Orders count down 40% slower (0.60x rate)
    // so parents and kids have an unhurried window to fulfill them together.
    if (familyMode && current.market.expressOrder != null) {
      final express = current.market.expressOrder!;
      current = current.copyWith(
        market: current.market.copyWith(
          expressOrder: express.copyWith(
            remainingSeconds: express.remainingSeconds + safeDt * 0.40,
          ),
        ),
      );
    }
    current = MarketSimulator.tickMarketStallSales(
      current,
      safeDt,
      events,
      marketStallPos: marketStallPos,
      rng: _rng,
    );

    // 4. Farmer movement & Action Queue execution
    current = _tickFarmerAndQueue(current, safeDt, events);

    // 5. Cozy safety net: never allow a 0-coin soft-lock
    current = _ensureNoSoftLock(current, events);

    // 6. Check Milestone Trophies
    current = TrophyEvaluator.evaluateTrophies(current, events);

    return SimulationStepResult(state: current, events: events);
  }

  /// Activates the daily "Sunny Surge" boost:
  /// - Triggers an instant Sunshower (`WeatherType.gentleRain`) and hydrates all soil to 100%
  /// - Grants a +25% Golden Market Boost on all produce sold for the rest of the day
  SimulationStepResult activateSunnySurge(GameState state) {
    final updatedTiles = List<TileState>.from(state.tiles);
    for (var i = 0; i < updatedTiles.length; i++) {
      final t = updatedTiles[i];
      if (t.ground == GroundType.soil) {
        updatedTiles[i] = t.copyWith(
          moisture: 1.0,
          crop: t.crop?.copyWith(thirstySeconds: 0.0),
        );
      }
    }
    final nextState = state.copyWith(
      weather: WeatherType.gentleRain,
      tiles: updatedTiles,
      market: state.market.copyWith(sunnySurgeActive: true),
    );
    return SimulationStepResult(
      state: nextState,
      events: const <SimEvent>[
        SimEvent(
          type: SimEventType.water,
          message:
              '🌦️ Sunny Surge! All plots hydrated & +25% Golden Market Boost active today!',
          toast: SolvilleToast(SolvilleToastKind.sunnySurge),
        ),
      ],
    );
  }

  /// Restarts Mayor Sunny's 3-step visual onboarding without resetting the farm.
  SimulationStepResult replayTutorial(GameState state) {
    final nextState = state.copyWith(
      onboardingStep: 0,
      activeTool: ToolMode.smart,
      actionQueue: const <QueuedAction>[],
    );
    return SimulationStepResult(
      state: nextState,
      events: const <SimEvent>[
        SimEvent(
          type: SimEventType.statusHint,
          message:
              "🎓 Tutorial restarted! Follow Mayor Sunny's glowing steps.",
          toast: SolvilleToast(SolvilleToastKind.tutorialReplayed),
        ),
      ],
    );
  }

  /// Computes flower synergy speed bonus (`0.0..1.05`) for a Beehive at [pos].
  double computeBeeFlowerBonusAt(GameState state, GridPos pos) {
    return _computeBeeFlowerBonus(state.tiles, state.gridSize, pos.x, pos.y);
  }

  /// Appends an action to the Alice Greenfingers multi-click queue when a tile
  /// is tapped or clicked. Supports combo-tapping the same tile (Dig -> Sow -> Water)!
  SimulationStepResult enqueueTileTap(GameState state, GridPos pos) {
    if (!state.inBounds(pos)) {
      return SimulationStepResult(state: state);
    }

    final resolved = _decideQueuedAction(state, pos);
    if (resolved == null) {
      return SimulationStepResult(state: state);
    }

    if (state.actionQueue.length >= 16) {
      return SimulationStepResult(
        state: state,
        events: const <SimEvent>[
          SimEvent(
            type: SimEventType.statusHint,
            message: 'Action queue is full (16 tasks)!',
            toast: SolvilleToast(SolvilleToastKind.actionQueueFull),
          ),
        ],
      );
    }

    final action = QueuedAction(
      id: state.nextActionId,
      target: pos,
      kind: resolved.kind,
      seedId: resolved.seedId,
      buildItem: resolved.buildItem,
    );

    return SimulationStepResult(
      state: state.copyWith(
        actionQueue: <QueuedAction>[...state.actionQueue, action],
        nextActionId: state.nextActionId + 1,
      ),
    );
  }

  /// Directly queues untilling/restoring [pos] back to lush grass regardless of
  /// the currently equipped tool (used by the Tile Inspector quick action).
  SimulationStepResult enqueueUntillAt(GameState state, GridPos pos) {
    if (!state.inBounds(pos) || pos.y == 0) {
      return SimulationStepResult(state: state);
    }
    final tile = state.tileAt(pos);
    if (!tile.canUntillOrRemove) {
      return SimulationStepResult(state: state);
    }
    final alreadyQueued = state.actionQueue.any(
      (a) => a.target == pos && a.kind == ActionKind.removeStructure,
    );
    if (alreadyQueued) {
      return SimulationStepResult(state: state);
    }
    final action = QueuedAction(
      id: state.nextActionId,
      target: pos,
      kind: ActionKind.removeStructure,
    );
    return SimulationStepResult(
      state: state.copyWith(
        actionQueue: <QueuedAction>[...state.actionQueue, action],
        nextActionId: state.nextActionId + 1,
      ),
    );
  }

  /// Batch-queues harvests on ripe crops, ready animals, lemon trees & presses
  /// using greedy nearest-neighbor routing from Sol's current position (or the
  /// last queued target when the queue is non-empty).
  SimulationStepResult queueAllReadyHarvests(GameState state) {
    return _enqueueNearestNeighborBatch(
      state,
      tileFilter: (tile) => tile.isReadyToHarvest,
      alreadyQueuedMatch: (action, pos) => action.target == pos,
      actionKindForTile: (tile) => tile.droppedCrate != null
          ? ActionKind.pickupCrate
          : ActionKind.harvest,
      buildEvents: (added) => added == 0
          ? const <SimEvent>[
              SimEvent(
                type: SimEventType.statusHint,
                message: 'No ripe crops or ready crates to harvest right now!',
                toast: SolvilleToast(SolvilleToastKind.noHarvestsReady),
              ),
            ]
          : <SimEvent>[
              SimEvent(
                type: SimEventType.statusHint,
                message: 'Queued $added harvest task${added == 1 ? '' : 's'}!',
                toast: SolvilleToast(
                  SolvilleToastKind.queuedHarvests,
                  count: added,
                ),
              ),
            ],
    );
  }

  /// Batch-queues watering on dry planted garden beds using greedy
  /// nearest-neighbor routing from Sol's current position (or the last queued
  /// target when the queue is non-empty).
  SimulationStepResult queueAllThirstyPlots(GameState state) {
    return _enqueueNearestNeighborBatch(
      state,
      tileFilter: (tile) => tile.isThirstyPlot,
      alreadyQueuedMatch: (action, pos) =>
          action.target == pos && action.kind == ActionKind.water,
      actionKindForTile: (_) => ActionKind.water,
      buildEvents: (added) => added == 0
          ? const <SimEvent>[
              SimEvent(
                type: SimEventType.statusHint,
                message: 'All growing crops are well hydrated!',
                toast: SolvilleToast(SolvilleToastKind.allCropsHydrated),
              ),
            ]
          : <SimEvent>[
              SimEvent(
                type: SimEventType.statusHint,
                message:
                    'Queued watering for $added garden bed${added == 1 ? '' : 's'}!',
                toast: SolvilleToast(
                  SolvilleToastKind.queuedWatering,
                  count: added,
                ),
              ),
            ],
    );
  }

  SimulationStepResult _enqueueNearestNeighborBatch(
    GameState state, {
    required bool Function(TileState tile) tileFilter,
    required bool Function(QueuedAction action, GridPos pos) alreadyQueuedMatch,
    required ActionKind Function(TileState tile) actionKindForTile,
    required List<SimEvent> Function(int addedCount) buildEvents,
  }) {
    final remainingCapacity = 48 - state.actionQueue.length;
    if (remainingCapacity <= 0) {
      return SimulationStepResult(state: state, events: buildEvents(0));
    }

    final candidates = <GridPos>[];
    for (var y = 1; y < state.gridSize; y++) {
      for (var x = 0; x < state.gridSize; x++) {
        final pos = GridPos(x, y);
        if (!tileFilter(state.tileAt(pos))) continue;
        final alreadyQueued = state.actionQueue.any(
          (a) => alreadyQueuedMatch(a, pos),
        );
        if (!alreadyQueued) {
          candidates.add(pos);
        }
      }
    }

    if (candidates.isEmpty) {
      return SimulationStepResult(state: state, events: buildEvents(0));
    }

    final ordered = _orderTargetsNearestNeighbor(state, candidates);
    final toAddCount = math.min(remainingCapacity, ordered.length);
    final newActions = <QueuedAction>[];
    var nextId = state.nextActionId;
    for (var i = 0; i < toAddCount; i++) {
      final pos = ordered[i];
      final tile = state.tileAt(pos);
      newActions.add(
        QueuedAction(
          id: nextId++,
          target: pos,
          kind: actionKindForTile(tile),
        ),
      );
    }

    return SimulationStepResult(
      state: state.copyWith(
        actionQueue: <QueuedAction>[...state.actionQueue, ...newActions],
        nextActionId: nextId,
      ),
      events: buildEvents(toAddCount),
    );
  }

  List<GridPos> _orderTargetsNearestNeighbor(
    GameState state,
    List<GridPos> candidates,
  ) {
    final remaining = List<GridPos>.from(candidates);
    final ordered = <GridPos>[];
    var anchorX = state.actionQueue.isNotEmpty
        ? state.actionQueue.last.target.x.toDouble()
        : state.farmer.x;
    var anchorY = state.actionQueue.isNotEmpty
        ? state.actionQueue.last.target.y.toDouble()
        : state.farmer.y;

    while (remaining.isNotEmpty) {
      var bestIdx = 0;
      var bestDistSq = double.infinity;
      for (var i = 0; i < remaining.length; i++) {
        final p = remaining[i];
        final dx = p.x - anchorX;
        final dy = p.y - anchorY;
        final distSq = dx * dx + dy * dy;
        if (distSq < bestDistSq) {
          bestDistSq = distSq;
          bestIdx = i;
        }
      }
      final chosen = remaining.removeAt(bestIdx);
      ordered.add(chosen);
      anchorX = chosen.x.toDouble();
      anchorY = chosen.y.toDouble();
    }
    return ordered;
  }

  /// Cancels only the most recently queued task cleanly without wiping the queue.
  GameState undoLastAction(GameState state) {
    if (state.actionQueue.isEmpty) return state;
    final remaining = state.actionQueue.sublist(0, state.actionQueue.length - 1);
    return state.copyWith(
      actionQueue: remaining,
      farmer: remaining.isEmpty
          ? state.farmer.copyWith(activePath: const <GridPos>[])
          : state.farmer,
    );
  }

  /// Cancels any queued tasks targeting [pos] (Right-click on PC or badge tap).
  GameState cancelActionsAt(GameState state, GridPos pos) {
    final remaining = state.actionQueue.where((a) => a.target != pos).toList();
    if (remaining.length == state.actionQueue.length) {
      return state;
    }
    final clearedFirst =
        state.actionQueue.isNotEmpty && state.actionQueue.first.target == pos;
    return state.copyWith(
      actionQueue: remaining,
      farmer: clearedFirst
          ? state.farmer.copyWith(activePath: const <GridPos>[])
          : state.farmer,
    );
  }

  /// Clears all pending queued actions.
  GameState clearQueue(GameState state) {
    return state.copyWith(
      actionQueue: const <QueuedAction>[],
      farmer: state.farmer.copyWith(activePath: const <GridPos>[]),
    );
  }

  GameState selectTool(GameState state, ToolMode tool) =>
      state.copyWith(activeTool: tool);

  GameState selectSeed(GameState state, ProductId seed) {
    if (!state.hasSeedAccess(seed)) return state;
    return state.copyWith(selectedSeed: seed, activeTool: ToolMode.seed);
  }

  /// Cycles the active craft recipe on an idle Artisan Kettle at [pos].
  SimulationStepResult toggleKettleRecipe(GameState state, GridPos pos) {
    if (!state.inBounds(pos)) return SimulationStepResult(state: state);
    final tile = state.tileAt(pos);
    if (tile.structure != StructureType.artisanPress ||
        tile.producerActive ||
        tile.producerCrates > 0) {
      return SimulationStepResult(state: state);
    }
    final nextRecipe = tile.kettleRecipe.next;
    final updatedTiles = List<TileState>.from(state.tiles);
    updatedTiles[pos.y * state.gridSize + pos.x] = tile.copyWith(
      kettleRecipe: nextRecipe,
    );
    return SimulationStepResult(
      state: state.copyWith(tiles: updatedTiles),
      events: <SimEvent>[
        SimEvent(
          type: SimEventType.kettleRecipeChanged,
          tile: pos,
          message: nextRecipe.formulaEmoji,
        ),
      ],
    );
  }

  /// Rewards +3☀️ and sparkles when the player taps an ambient butterfly.
  SimulationStepResult boopButterfly(GameState state, GridPos nearPos) {
    return SimulationStepResult(
      state: state.copyWith(
        coins: state.coins + 3,
        lifetimeCoinsEarned: state.lifetimeCoinsEarned + 3,
      ),
      events: <SimEvent>[
        SimEvent(
          type: SimEventType.butterflyBoop,
          tile: nearPos,
          amount: 3,
          message: '+3☀️',
        ),
      ],
    );
  }

  GameState selectBuildItem(GameState state, BuildItemType item) =>
      state.copyWith(selectedBuildItem: item, activeTool: ToolMode.build);

  GameState setPricingStance(GameState state, PricingStance stance) =>
      state.copyWith(market: state.market.copyWith(pricing: stance));

  /// Moves a crate directly from Barn storage onto the Market Stall display.
  SimulationStepResult moveBarnCrateToStall(
    GameState state,
    ProductId product,
  ) {
    final inBarn = state.barnStock[product] ?? 0;
    if (inBarn <= 0) return SimulationStepResult(state: state);
    if (state.market.stallCrates.length >= MarketState.maxStallSlots) {
      return SimulationStepResult(
        state: state,
        events: const <SimEvent>[
          SimEvent(
            type: SimEventType.statusHint,
            message: 'Market Stall display is full (8 crates)!',
            toast: SolvilleToast(SolvilleToastKind.stallFull),
          ),
        ],
      );
    }

    final updatedBarn = Map<ProductId, int>.from(state.barnStock);
    updatedBarn[product] = inBarn - 1;
    if (updatedBarn[product] == 0) updatedBarn.remove(product);

    final updatedStall = <ProductId>[...state.market.stallCrates, product];
    return SimulationStepResult(
      state: state.copyWith(
        barnStock: updatedBarn,
        market: state.market.copyWith(stallCrates: updatedStall),
      ),
    );
  }

  /// Unlocks a new crop seed license in the Town Shop.
  SimulationStepResult unlockSeedLicense(GameState state, ProductId cropId) {
    final def = SolvilleCatalog.crops[cropId];
    if (def == null || state.unlockedSeeds.contains(cropId)) {
      return SimulationStepResult(state: state);
    }
    if (state.coins < def.licenseCost) {
      return SimulationStepResult(
        state: state,
        events: const <SimEvent>[
          SimEvent(
            type: SimEventType.statusHint,
            message: 'Need more Sols for this seed license!',
            toast: SolvilleToast(SolvilleToastKind.needCoinsSeedLicense),
          ),
        ],
      );
    }

    final unlocked = <ProductId>{...state.unlockedSeeds, cropId};
    return SimulationStepResult(
      state: state.copyWith(
        coins: state.coins - def.licenseCost,
        unlockedSeeds: unlocked,
        selectedSeed: cropId,
        activeTool: ToolMode.seed,
      ),
      events: <SimEvent>[
        SimEvent(
          type: SimEventType.shopPurchase,
          message: 'Unlocked ${def.name} seeds!',
          toast: SolvilleToast(
            SolvilleToastKind.unlockedSeeds,
            product: cropId,
          ),
        ),
      ],
    );
  }

  /// Purchases the next tier of a permanent character or farm upgrade.
  SimulationStepResult purchaseUpgrade(GameState state, UpgradeTrack track) {
    final currentTier = state.upgradeTier(track);
    final upgradeDef = SolvilleCatalog.nextUpgradeFor(track, currentTier);
    if (upgradeDef == null) {
      return SimulationStepResult(state: state);
    }
    if (state.coins < upgradeDef.cost) {
      return SimulationStepResult(
        state: state,
        events: <SimEvent>[
          SimEvent(
            type: SimEventType.statusHint,
            message:
                'Need ${upgradeDef.cost}☀️ for ${upgradeDef.name} (you have ${state.coins}☀️)!',
            toast: SolvilleToast(
              SolvilleToastKind.needCoinsForUpgrade,
              upgradeTrack: track,
              tier: upgradeDef.tier,
              cost: upgradeDef.cost,
              coins: state.coins,
            ),
          ),
        ],
      );
    }

    final nextTier = currentTier + 1;
    final updatedTiers = Map<UpgradeTrack, int>.from(state.upgradeTiers)
      ..[track] = nextTier;
    var nextState = state.copyWith(
      coins: state.coins - upgradeDef.cost,
      upgradeTiers: updatedTiers,
    );

    if (track == UpgradeTrack.wateringCan) {
      nextState = nextState.copyWith(
        farmer: nextState.farmer.copyWith(
          waterCharges: SolvilleCatalog.maxWaterForTier(nextTier),
        ),
      );
    } else if (track == UpgradeTrack.farmExpansion) {
      nextState = FarmMapGenerator.expandFarmGrid(
        nextState,
        SolvilleCatalog.gridSizeForExpansionTier(nextTier),
      );
    }

    final purchaseMsg = track == UpgradeTrack.farmExpansion
        ? '🏝️ ${upgradeDef.name}! Isle expanded to ${nextState.gridSize}×${nextState.gridSize}!'
        : 'Purchased ${upgradeDef.name}!';
    final purchaseToast = track == UpgradeTrack.farmExpansion
        ? SolvilleToast(
            SolvilleToastKind.expandedIsle,
            upgradeTrack: track,
            tier: upgradeDef.tier,
            gridSize: nextState.gridSize,
          )
        : SolvilleToast(
            SolvilleToastKind.purchasedUpgrade,
            upgradeTrack: track,
            tier: upgradeDef.tier,
          );
    final events = <SimEvent>[
      SimEvent(
        type: SimEventType.shopPurchase,
        message: purchaseMsg,
        toast: purchaseToast,
      ),
    ];
    nextState = TrophyEvaluator.evaluateTrophies(nextState, events);
    return SimulationStepResult(state: nextState, events: events);
  }

  /// Peaceful transition to the next morning with fresh Market Trends & weather.
  SimulationStepResult advanceToNextMorning(GameState state) {
    final nextDay = state.day + 1;
    final roll = _rng.nextDouble();
    final nextWeather = roll < 0.22
        ? WeatherType.gentleRain
        : (roll < 0.52 ? WeatherType.goldenBreeze : WeatherType.sunny);

    final extraAccessible = <ProductId>{};
    final updatedTiles = List<TileState>.from(state.tiles);
    for (var i = 0; i < updatedTiles.length; i++) {
      final t = updatedTiles[i];
      if (t.structure == StructureType.henhouse) {
        extraAccessible.add(ProductId.eggs);
      } else if (t.structure == StructureType.beehive) {
        extraAccessible.add(ProductId.honey);
      } else if (t.structure == StructureType.cowPaddock) {
        extraAccessible.add(ProductId.milk);
      } else if (t.structure == StructureType.lemonTree) {
        extraAccessible.add(ProductId.lemon);
      } else if (t.structure == StructureType.artisanPress) {
        extraAccessible.add(ProductId.preserves);
      }
      if (nextWeather == WeatherType.gentleRain &&
          t.ground == GroundType.soil) {
        updatedTiles[i] = t.copyWith(moisture: 1.0);
      }
    }

    final nextMarket = MarketSimulator.generateMorningMarket(
      rng: _rng,
      unlockedSeeds: state.unlockedSeeds,
      existingStallCrates: state.market.stallCrates,
      pricing: state.market.pricing,
      extraAccessible: extraAccessible.toList(),
    );

    final nextState = state.copyWith(
      day: nextDay,
      dayProgress: 0.08,
      weather: nextWeather,
      tiles: updatedTiles,
      market: nextMarket,
    );

    final boomEmojis = nextMarket.boomProducts
        .map(SolvilleCatalog.productEmoji)
        .join(' ');
    final req = nextMarket.dailyRequest;
    final forecastParts = <String>[
      if (boomEmojis.isNotEmpty) '🔥 $boomEmojis +45%',
      if (req != null)
        '💌 ${SolvilleCatalog.productEmoji(req.product)}×${req.requiredCount}',
    ];
    final forecastSummary = forecastParts.isNotEmpty
        ? forecastParts.join(' • ')
        : null;

    return SimulationStepResult(
      state: nextState,
      events: <SimEvent>[
        SimEvent(
          type: SimEventType.newDay,
          message: forecastSummary != null
              ? 'Day $nextDay dawned in Solville! (${nextWeather.label}) • $forecastSummary'
              : 'Day $nextDay dawned in Solville! (${nextWeather.label})',
          toast: SolvilleToast(
            SolvilleToastKind.newDay,
            day: nextDay,
            weather: nextWeather,
            forecastSummary: forecastSummary,
          ),
        ),
      ],
    );
  }

  /// Claims Mayor Sunny's active Homestead Journal quest reward when complete.
  SimulationStepResult claimActiveQuestReward(GameState state) {
    final quest = state.activeQuest;
    if (quest == null || !state.activeQuestProgress.isReadyToClaim) {
      return SimulationStepResult(state: state);
    }
    var nextTrials = state.trialSeeds;
    if (quest.rewardTrialSeed != null) {
      nextTrials = Map<ProductId, int>.from(nextTrials);
      nextTrials[quest.rewardTrialSeed!] =
          (nextTrials[quest.rewardTrialSeed!] ?? 0) + 1;
    }
    var nextState = state.copyWith(
      claimedQuestsCount: state.claimedQuestsCount + 1,
      coins: state.coins + quest.rewardCoins,
      lifetimeCoinsEarned: state.lifetimeCoinsEarned + quest.rewardCoins,
      trialSeeds: nextTrials,
    );
    final seedBonusSuffix = quest.rewardTrialSeed != null
        ? ' +1 ${SolvilleCatalog.productEmoji(quest.rewardTrialSeed!)}'
        : '';
    final events = <SimEvent>[
      SimEvent(
        type: SimEventType.questCompleted,
        tile: state.farmer.currentTile,
        amount: quest.rewardCoins,
        message:
            '${quest.emoji} Goal ${quest.stepNumber}/${SolvilleCatalog.quests.length} complete! +${quest.rewardCoins}☀️$seedBonusSuffix',
        toast: SolvilleToast(
          SolvilleToastKind.questRewardClaimed,
          questIndex: quest.stepNumber,
          coins: quest.rewardCoins,
          product: quest.rewardTrialSeed,
        ),
      ),
    ];
    nextState = TrophyEvaluator.evaluateTrophies(nextState, events);
    return SimulationStepResult(state: nextState, events: events);
  }

  /// Describes [pos] and predicts the exact effect of the next tap/click.
  TileInspectionInfo describeTileAt(
    GameState state,
    GridPos pos, {
    bool isSunPassActive = true,
  }) {
    final tile = state.tileAt(pos);
    final willHaveCrates =
        state.farmer.carriedCrates.isNotEmpty ||
        state.actionQueue.any(
          (a) =>
              a.kind == ActionKind.harvest || a.kind == ActionKind.pickupCrate,
        );
    final resolved = _decideQueuedAction(state, pos);

    final String nextTapHint;
    if (tile.structure == StructureType.farmhouse) {
      nextTapHint = 'Tap: Soundscape & Settings';
    } else if (tile.structure == StructureType.marketStall && !willHaveCrates) {
      nextTapHint = 'Tap: Open Market & Barn 📈';
    } else if (tile.structure == StructureType.barn &&
        !willHaveCrates &&
        state.totalBarnCrates == 0) {
      nextTapHint = 'Tap: Open Market & Barn 📦';
    } else if (tile.structure.requiresSunPass &&
        !isSunPassActive &&
        !tile.isReadyToHarvest &&
        state.activeTool != ToolMode.remove) {
      nextTapHint = 'Tap: Unlock Cozy Version ☀️';
    } else if (resolved != null) {
      nextTapHint = switch (resolved.kind) {
        ActionKind.refillWater => 'Tap: Refill Water Can 🪣',
        ActionKind.claimLandmark => 'Tap: Claim Discovery! 🗺️',
        ActionKind.sellAtStall =>
          state.farmer.carriedCrates.isNotEmpty
              ? 'Tap: Stock ${state.farmer.carriedCrates.length} crate(s) on Stall 🪙'
              : 'Tap: Deliver queued crate(s) to Stall 🪙',
        ActionKind.storeInBarn =>
          state.farmer.carriedCrates.isNotEmpty
              ? 'Tap: Store ${state.farmer.carriedCrates.length} crate(s) in Barn'
              : 'Tap: Pick up crates from Barn 📦',
        ActionKind.harvest =>
          tile.crop != null
              ? 'Tap: Harvest ${SolvilleCatalog.productEmoji(tile.crop!.cropId)} Crate'
              : (tile.animal != null
                    ? 'Tap: Collect ${SolvilleCatalog.productEmoji(SolvilleCatalog.animals[tile.animal!.type]!.product)} Crate'
                    : (tile.structure == StructureType.lemonTree
                          ? 'Tap: Pick 🍋 Lemons'
                          : 'Tap: Collect ${SolvilleCatalog.productEmoji(tile.kettleRecipe.outputProduct)}')),
        ActionKind.pickupCrate =>
          'Tap: Pick up ${SolvilleCatalog.productEmoji(tile.droppedCrate!)} Crate',
        ActionKind.tendAnimal =>
          'Tap: Feed ${SolvilleCatalog.animals[tile.animal!.type]!.name} (${SolvilleCatalog.animals[tile.animal!.type]!.tendCost}☀️)',
        ActionKind.loadArtisan => 'Tap: Load Kettle Ingredients 🫙',
        ActionKind.dig =>
          state.activeTool == ToolMode.smart
              ? 'Tap 3×: Dig → Sow ${SolvilleCatalog.productEmoji(state.selectedSeed)} → Water'
              : (tile.ground == GroundType.weeds
                    ? 'Tap: Clear Weeds (+1☀️ & treasure)'
                    : 'Tap: Dig Soil Bed ⛏️'),
        ActionKind.plant => () {
          final seed = resolved.seedId ?? state.selectedSeed;
          final def = SolvilleCatalog.crops[seed]!;
          final isFree =
              !state.unlockedSeeds.contains(seed) &&
              (state.trialSeeds[seed] ?? 0) > 0;
          final costText = isFree ? 'Free Gift 🎁' : '${def.seedCost}☀️';
          final prefix =
              'Tap: Sow ${SolvilleCatalog.productEmoji(seed)} ($costText)';
          return state.activeTool == ToolMode.smart
              ? '$prefix — tap again to Water'
              : prefix;
        }(),
        ActionKind.water => 'Tap: Water Plot 💧',
        ActionKind.compost =>
          'Tap: Rich Compost (${SolvilleCatalog.compostCost}☀️, +35% speed)',
        ActionKind.placeBuild => () {
          final item = resolved.buildItem ?? state.selectedBuildItem;
          final b = SolvilleCatalog.buildItems[item]!;
          return 'Tap: Build ${b.name} (${b.cost}☀️)';
        }(),
        ActionKind.removeStructure => 'Tap: Clear / Untill to Grass 🌿',
        ActionKind.smart => 'Tap to interact',
      };
    } else if (tile.structure == StructureType.artisanPress &&
        isSunPassActive &&
        !tile.producerActive &&
        tile.producerCrates == 0) {
      nextTapHint = 'Tap: Switch Recipe 🔄';
    } else if (tile.crop != null && !tile.crop!.isRipe) {
      nextTapHint = 'Growing — check back soon 🌱';
    } else if (pos.y == 0 && tile.structure != StructureType.marketStall) {
      nextTapHint = 'Village lane (villagers stroll here)';
    } else if (state.activeTool == ToolMode.build) {
      nextTapHint = 'Clear tile first to build here';
    } else if (state.activeTool == ToolMode.dig) {
      nextTapHint = 'Switch to Smart (1) or Seeds (3)';
    } else if (state.activeTool == ToolMode.water) {
      nextTapHint = 'Only tilled soil needs watering';
    } else if (state.activeTool == ToolMode.compost) {
      nextTapHint = 'Select uncomposted tilled soil';
    } else if (state.activeTool == ToolMode.remove) {
      nextTapHint = 'Already lush meadow grass';
    } else {
      nextTapHint = 'Tap to interact';
    }

    late final String emoji;
    late final String title;
    late String statusSummary;
    var beeBonusPct = 0;

    if (tile.structure != StructureType.none) {
      switch (tile.structure) {
        case StructureType.farmhouse:
          emoji = '🏡';
          title = 'Sunlit Farmhouse';
          statusSummary = 'Soundscape, Language & Save';
        case StructureType.well:
          emoji = '🪣';
          title = 'Stone Well';
          statusSummary =
              'Water Can: ${state.farmer.waterCharges}/${state.maxWaterCharges}';
        case StructureType.barn:
          emoji = '🏠';
          title = 'Storage Barn';
          statusSummary = '${state.totalBarnCrates} crate(s) stored safely';
        case StructureType.marketStall:
          emoji = '🏪';
          title = 'Market Stall';
          statusSummary =
              '${state.market.stallCrates.length}/${MarketState.maxStallSlots} stocked • Villagers buy auto';
        case StructureType.sprinklerRotary:
          emoji = '💦';
          title = 'Rotary Sprinkler';
          statusSummary = 'Auto-waters 3×3 garden beds';
        case StructureType.sprinklerSolar:
          emoji = '⛲';
          title = 'Solar Mist Tower';
          statusSummary = 'Auto-waters 5×5 garden beds';
        case StructureType.lemonTree:
          emoji = '🍋';
          title = 'Sunburst Lemon Tree';
          if (tile.producerCrates > 0) {
            statusSummary = '${tile.producerCrates} crate(s) ready! • 🌸 +2%';
          } else {
            final pct = (tile.producerProgress * 100).round();
            final secs =
                ((1.0 - tile.producerProgress).clamp(0.0, 1.0) *
                        SolvilleCatalog.lemonTreeCycleSeconds)
                    .ceil();
            statusSummary = '$pct% (~${secs}s) • 🌸 +2% Charm';
          }
        case StructureType.artisanPress:
          emoji = '🫙';
          title = 'Artisan Kettle';
          if (tile.producerCrates > 0) {
            statusSummary =
                '${tile.producerCrates} ${SolvilleCatalog.productEmoji(tile.kettleRecipe.outputProduct)} ready!';
          } else if (tile.producerActive) {
            final pct = (tile.producerProgress * 100).round();
            final secs =
                ((1.0 - tile.producerProgress).clamp(0.0, 1.0) *
                        SolvilleCatalog.artisanPressCycleSeconds)
                    .ceil();
            statusSummary =
                'Cooking ${tile.kettleRecipe.formulaEmoji} ($pct%, ~${secs}s)';
          } else {
            statusSummary =
                'Recipe: ${tile.kettleRecipe.formulaEmoji} (auto-pulls from Barn)';
          }
        case StructureType.henhouse:
        case StructureType.beehive:
        case StructureType.cowPaddock:
          final animal = tile.animal;
          final def = animal != null ? SolvilleCatalog.animals[animal.type] : null;
          emoji = def?.emoji ?? '🐾';
          title = def?.name ?? 'Animal Enclosure';
          if (animal == null || def == null) {
            statusSummary = 'Producing farm goods';
          } else if (animal.readyCrates > 0) {
            statusSummary = '${animal.readyCrates} crate(s) ready!';
          } else if (animal.needsTending) {
            statusSummary = 'Hungry — tap to feed (${def.tendCost}☀️)';
          } else if (animal.type == AnimalType.bee) {
            beeBonusPct =
                (_computeBeeFlowerBonus(state.tiles, state.gridSize, pos.x, pos.y) *
                        100)
                    .round();
            statusSummary =
                '${(animal.progress * 100).round()}% • 🌸+$beeBonusPct% speed';
          } else {
            statusSummary =
                '${(animal.progress * 100).round()}% • Feed ${(animal.feedLevel * 100).round()}%';
          }
        case StructureType.lantern:
          emoji = '🏮';
          title = 'Solar Lantern';
          statusSummary = 'Dusk glow • +3% Market Charm';
        case StructureType.flowerArch:
          emoji = '🌸';
          title = 'Blossom Arch';
          statusSummary = 'Walkable • +6% Charm & +18% Bees';
        case StructureType.none:
          emoji = '🌱';
          title = 'Plot';
          statusSummary = '';
      }
    } else if (tile.landmark != LandmarkKind.none) {
      switch (tile.landmark) {
        case LandmarkKind.treasureCache:
          emoji = '💎';
          title = 'Hidden Treasure Cache';
          statusSummary = 'Unclaimed reward (+35☀️ + rare seed)';
        case LandmarkKind.wildflowerShrine:
          emoji = '🌸';
          title = 'Wildflower Shrine';
          statusSummary = 'Enriches 3×3 soil & awards +25☀️';
        case LandmarkKind.oasisFountain:
          emoji = '⛲';
          title = 'Oasis Fountain';
          statusSummary = tile.landmarkClaimed
              ? 'Refills Water Can & hydrates 3×3'
              : 'Claim +20☀️ & infinite water source';
        case LandmarkKind.none:
          emoji = '🌱';
          title = 'Plot';
          statusSummary = '';
      }
    } else if (tile.crop != null) {
      final crop = tile.crop!;
      final def = SolvilleCatalog.crops[crop.cropId]!;
      emoji = def.emoji;
      title = def.name;
      final moisturePct = (tile.moisture * 100).round();
      if (crop.isRipe) {
        final goldenTag = crop.isGolden ? '✨ Golden 2×! ' : '';
        final harvestsTag =
            '${crop.harvestsLeft} harvest${crop.harvestsLeft == 1 ? '' : 's'} left';
        statusSummary = '${goldenTag}Ripe! • $harvestsTag';
      } else {
        final pct = (crop.growth * 100).round();
        final compostMult = tile.fertilized ? 1.35 : 1.0;
        final hydMult = tile.moisture > 0.35
            ? 1.0
            : (tile.moisture > 0.02 ? 0.65 : 0.12);
        final secPerProg = def.growthSeconds / (compostMult * hydMult);
        final secsLeft =
            ((1.0 - crop.growth).clamp(0.0, 1.0) * secPerProg).ceil();
        final compostTag = tile.fertilized ? ' • ✨Compost' : '';
        statusSummary = '$pct% (~${secsLeft}s) • 💧$moisturePct%$compostTag';
      }
      if (tile.droppedCrate != null) {
        statusSummary = '$statusSummary • 📦 Crate';
      }
    } else if (tile.droppedCrate != null) {
      emoji = '📦';
      title = '${SolvilleCatalog.productName(tile.droppedCrate!)} Crate';
      statusSummary = 'Ready to pick up for Stall or Barn';
    } else {
      switch (tile.ground) {
        case GroundType.soil:
          emoji = '🟫';
          title = 'Tilled Garden Bed';
          final moisturePct = (tile.moisture * 100).round();
          statusSummary = tile.fertilized
              ? '💧$moisturePct% • ✨Compost (+35%)'
              : '💧$moisturePct% • Ready for seeds';
        case GroundType.weeds:
          emoji = '🌿';
          title = 'Wildflower Weeds';
          statusSummary = 'Dig for +1☀️ & treasure chance';
        case GroundType.stonePath:
          emoji = '🧱';
          title = 'Sunstone Path';
          statusSummary = '+40% walking speed';
        case GroundType.cobbleLane:
          emoji = '🏘️';
          title = 'Village Cobble Lane';
          statusSummary = 'Townsfolk stroll here (+40% speed)';
        case GroundType.grass:
          emoji = '🌱';
          title = 'Sunny Meadow Grass';
          statusSummary = 'Open ground for crops or builds';
      }
    }

    return TileInspectionInfo(
      pos: pos,
      emoji: emoji,
      title: title,
      statusSummary: statusSummary,
      nextTapHint: nextTapHint,
      canQuickUntill: pos.y > 0 && tile.canUntillOrRemove,
      canCycleKettleRecipe:
          tile.structure == StructureType.artisanPress &&
          isSunPassActive &&
          !tile.producerActive &&
          tile.producerCrates == 0,
      nextActionKind: resolved?.kind,
      nextSeedId: resolved?.seedId,
      nextBuildItem: resolved?.buildItem,
      beeBonusPct: beeBonusPct,
      willHaveCrates: willHaveCrates,
    );
  }

  // ---------------------------------------------------------------------------
  // Internal Decision & Simulation Helpers
  // ---------------------------------------------------------------------------

  ({ActionKind kind, ProductId? seedId, BuildItemType? buildItem})?
  _decideQueuedAction(GameState state, GridPos pos) {
    final tile = state.tileAt(pos);
    if (pos.y == 0 && tile.structure != StructureType.marketStall) {
      return null;
    }

    // Landmark interactions always take priority regardless of selected tool.
    if (tile.structure == StructureType.well) {
      return (kind: ActionKind.refillWater, seedId: null, buildItem: null);
    }
    if (tile.landmark != LandmarkKind.none && !tile.landmarkClaimed) {
      return (kind: ActionKind.claimLandmark, seedId: null, buildItem: null);
    }
    if (tile.landmark == LandmarkKind.oasisFountain && tile.landmarkClaimed) {
      return (kind: ActionKind.refillWater, seedId: null, buildItem: null);
    }
    if (tile.structure == StructureType.marketStall) {
      return (kind: ActionKind.sellAtStall, seedId: null, buildItem: null);
    }
    if (tile.structure == StructureType.barn) {
      return (kind: ActionKind.storeInBarn, seedId: null, buildItem: null);
    }
    if (tile.structure == StructureType.farmhouse) {
      return null;
    }

    // Explicit non-smart tool modes
    switch (state.activeTool) {
      case ToolMode.dig:
        if (tile.structure == StructureType.none &&
            (tile.ground == GroundType.weeds ||
                tile.ground == GroundType.grass ||
                tile.crop != null ||
                tile.ground == GroundType.stonePath)) {
          return (kind: ActionKind.dig, seedId: null, buildItem: null);
        }
        return null;

      case ToolMode.seed:
        if (tile.structure != StructureType.none) return null;
        return (
          kind: ActionKind.plant,
          seedId: state.selectedSeed,
          buildItem: null,
        );

      case ToolMode.water:
        if (tile.ground == GroundType.soil ||
            state.actionQueue.any(
              (a) =>
                  a.target == pos &&
                  (a.kind == ActionKind.dig || a.kind == ActionKind.plant),
            )) {
          return (kind: ActionKind.water, seedId: null, buildItem: null);
        }
        return null;

      case ToolMode.compost:
        if (tile.ground == GroundType.soil && !tile.fertilized) {
          return (kind: ActionKind.compost, seedId: null, buildItem: null);
        }
        return null;

      case ToolMode.build:
        if (tile.structure == StructureType.none &&
            tile.crop == null &&
            tile.droppedCrate == null &&
            pos.y > 0) {
          return (
            kind: ActionKind.placeBuild,
            seedId: null,
            buildItem: state.selectedBuildItem,
          );
        }
        return null;

      case ToolMode.remove:
        if (pos.y > 0 && tile.canUntillOrRemove) {
          return (
            kind: ActionKind.removeStructure,
            seedId: null,
            buildItem: null,
          );
        }
        return null;

      case ToolMode.smart:
        break;
    }

    // Smart contextual mode + multi-tap combo inspection!
    final queue = state.actionQueue;
    bool hasQueuedKindAtPos(ActionKind kind) {
      for (var i = 0; i < queue.length; i++) {
        final a = queue[i];
        if (a.target == pos && a.kind == kind) return true;
      }
      return false;
    }

    if (tile.droppedCrate != null &&
        !hasQueuedKindAtPos(ActionKind.pickupCrate)) {
      return (kind: ActionKind.pickupCrate, seedId: null, buildItem: null);
    }

    // Orchard Lemon Tree & Artisan Kettle interactions
    if (tile.structure == StructureType.lemonTree) {
      if (tile.producerCrates > 0 && !hasQueuedKindAtPos(ActionKind.harvest)) {
        return (kind: ActionKind.harvest, seedId: null, buildItem: null);
      }
      return null;
    }
    if (tile.structure == StructureType.artisanPress) {
      if (tile.producerCrates > 0 && !hasQueuedKindAtPos(ActionKind.harvest)) {
        return (kind: ActionKind.harvest, seedId: null, buildItem: null);
      }
      if (!tile.producerActive &&
          _canLoadKettle(state, tile) &&
          !hasQueuedKindAtPos(ActionKind.loadArtisan)) {
        return (kind: ActionKind.loadArtisan, seedId: null, buildItem: null);
      }
      return null;
    }

    if (tile.animal != null) {
      if (tile.animal!.readyCrates > 0 &&
          !hasQueuedKindAtPos(ActionKind.harvest)) {
        return (kind: ActionKind.harvest, seedId: null, buildItem: null);
      }
      if (tile.animal!.type != AnimalType.bee &&
          tile.animal!.feedLevel < 0.80 &&
          !hasQueuedKindAtPos(ActionKind.tendAnimal)) {
        return (kind: ActionKind.tendAnimal, seedId: null, buildItem: null);
      }
      return null;
    }

    if (tile.structure != StructureType.none &&
        tile.structure != StructureType.flowerArch) {
      return null;
    }

    if (tile.crop != null) {
      if (tile.crop!.isRipe && !hasQueuedKindAtPos(ActionKind.harvest)) {
        return (kind: ActionKind.harvest, seedId: null, buildItem: null);
      }
      if (tile.moisture < 0.85 && !hasQueuedKindAtPos(ActionKind.water)) {
        return (kind: ActionKind.water, seedId: null, buildItem: null);
      }
      return null;
    }

    // Multi-click combo on empty weeds / grass / soil!
    final hasQueuedDig = hasQueuedKindAtPos(ActionKind.dig);
    final hasQueuedPlant = hasQueuedKindAtPos(ActionKind.plant);
    final hasQueuedWater = hasQueuedKindAtPos(ActionKind.water);

    if ((tile.ground == GroundType.weeds || tile.ground == GroundType.grass) &&
        !hasQueuedDig) {
      return (kind: ActionKind.dig, seedId: null, buildItem: null);
    }

    if ((tile.ground == GroundType.soil || hasQueuedDig) && !hasQueuedPlant) {
      return (
        kind: ActionKind.plant,
        seedId: state.selectedSeed,
        buildItem: null,
      );
    }

    if ((tile.ground == GroundType.soil || hasQueuedPlant) && !hasQueuedWater) {
      return (kind: ActionKind.water, seedId: null, buildItem: null);
    }

    return null;
  }

  GameState _tickTilesAndAutomation(
    GameState state,
    double dt,
    List<SimEvent> events, {
    required bool isSunPassActive,
    required bool familyMode,
  }) {
    final size = state.gridSize;
    final totalCells = size * size;
    final sourceTiles = state.tiles;
    List<TileState>? updated;
    Map<ProductId, int>? updatedBarn;
    final isRaining = state.weather == WeatherType.gentleRain;

    TileState readTile(int idx) => (updated ?? sourceTiles)[idx];
    void writeTile(int idx, TileState nextTile) {
      (updated ??= List<TileState>.from(sourceTiles))[idx] = nextTile;
    }

    // First pass: trigger sprinklers & claimed oasis fountains
    Uint8List? sprinklerMask;
    Uint8List? oasisMask;
    for (var y = 0; y < size; y++) {
      final rowOffset = y * size;
      for (var x = 0; x < size; x++) {
        final idx = rowOffset + x;
        final tile = sourceTiles[idx];
        if (tile.landmark == LandmarkKind.oasisFountain &&
            tile.landmarkClaimed) {
          final mask = oasisMask ??= Uint8List(totalCells);
          for (var dy = -1; dy <= 1; dy++) {
            final ny = y + dy;
            if (ny < 0 || ny >= size) continue;
            for (var dx = -1; dx <= 1; dx++) {
              final nx = x + dx;
              if (nx < 0 || nx >= size) continue;
              mask[ny * size + nx] = 1;
            }
          }
        }
        final radius = tile.structure.sprinklerRadius;
        if (radius > 0 &&
            (isSunPassActive || !tile.structure.requiresSunPass)) {
          final nextCd = tile.sprinklerCooldown - dt;
          if (nextCd <= 0.0) {
            writeTile(
              idx,
              tile.copyWith(sprinklerCooldown: radius == 2 ? 8.0 : 10.0),
            );
            events.add(
              SimEvent(
                type: SimEventType.sprinklerPulse,
                tile: GridPos(x, y),
                radius: radius,
              ),
            );
            final mask = sprinklerMask ??= Uint8List(totalCells);
            final minY = math.max(0, y - radius);
            final maxY = math.min(size - 1, y + radius);
            final minX = math.max(0, x - radius);
            final maxX = math.min(size - 1, x + radius);
            for (var ny = minY; ny <= maxY; ny++) {
              final nRow = ny * size;
              for (var nx = minX; nx <= maxX; nx++) {
                mask[nRow + nx] = 1;
              }
            }
          } else {
            writeTile(idx, tile.copyWith(sprinklerCooldown: nextCd));
          }
        }
      }
    }

    // Second pass: crops, moisture, orchard trees, artisan kettles & animals
    for (var y = 0; y < size; y++) {
      final rowOffset = y * size;
      for (var x = 0; x < size; x++) {
        final idx = rowOffset + x;
        var tile = readTile(idx);
        var tileChanged = false;

        if (tile.ground == GroundType.soil) {
          var moisture = tile.moisture;
          if (isRaining || (sprinklerMask != null && sprinklerMask[idx] == 1)) {
            moisture = 1.0;
          } else if (oasisMask != null && oasisMask[idx] == 1) {
            moisture = (moisture + 0.08 * dt).clamp(0.0, 1.0);
          } else if (moisture > 0.0) {
            final cropDef = tile.crop != null
                ? SolvilleCatalog.crops[tile.crop!.cropId]
                : null;
            final baseDrain = cropDef?.waterDrainPerSec ?? 0.003;
            final drainFactor =
                (tile.fertilized ? 0.70 : 1.0) * (familyMode ? 0.55 : 1.0);
            moisture = (moisture - baseDrain * drainFactor * dt).clamp(
              0.0,
              1.0,
            );
          }

          var crop = tile.crop;
          if (crop != null && !crop.isRipe) {
            final def = SolvilleCatalog.crops[crop.cropId]!;
            if (moisture > 0.02) {
              final compostMult = tile.fertilized ? 1.35 : 1.0;
              final hydrationMult = moisture > 0.35 ? 1.0 : 0.65;
              final delta =
                  (dt / def.growthSeconds) * compostMult * hydrationMult;
              final nextGrowth = (crop.growth + delta).clamp(0.0, 1.0);
              var becomeGolden = crop.isGolden;
              if (!becomeGolden &&
                  nextGrowth >= 1.0 &&
                  state.totalCratesHarvested >= 1) {
                final goldenChance =
                    (tile.fertilized ? 0.14 : 0.08) +
                    (state.market.sunnySurgeActive ? 0.06 : 0.0);
                if (_rng.nextDouble() < goldenChance) {
                  becomeGolden = true;
                }
              }
              crop = crop.copyWith(
                growth: nextGrowth,
                thirstySeconds: 0.0,
                isGolden: becomeGolden,
              );
            } else {
              final trickle = (dt / def.growthSeconds) * 0.12;
              crop = crop.copyWith(
                growth: (crop.growth + trickle).clamp(0.0, 0.96),
                thirstySeconds: crop.thirstySeconds + dt,
              );
            }
          }
          if (moisture != tile.moisture || !identical(crop, tile.crop)) {
            tile = tile.copyWith(moisture: moisture, crop: crop);
            tileChanged = true;
          }
        }

        // Sunburst Lemon Tree passive orchard cycle
        if (isSunPassActive &&
            tile.structure == StructureType.lemonTree &&
            tile.producerCrates < 2) {
          final rainBonus = isRaining ? 1.25 : 1.0;
          var nextProg =
              tile.producerProgress +
              (dt / SolvilleCatalog.lemonTreeCycleSeconds) * rainBonus;
          var crates = tile.producerCrates;
          if (nextProg >= 1.0) {
            nextProg -= 1.0;
            crates = (crates + 1).clamp(0, 2);
          }
          tile = tile.copyWith(
            producerProgress: nextProg,
            producerCrates: crates,
          );
          tileChanged = true;
        }

        // Artisan Preserves Kettle cycle (auto-pulls raw produce from Barn if idle!)
        if (isSunPassActive && tile.structure == StructureType.artisanPress) {
          var active = tile.producerActive;
          var prog = tile.producerProgress;
          var crates = tile.producerCrates;

          if (!active && crates < 2) {
            final barnSource = updatedBarn ?? state.barnStock;
            final pulled = _tryPullKettleIngredientsFromBarn(
              tile.kettleRecipe,
              barnSource,
            );
            if (pulled != null) {
              updatedBarn = pulled;
              active = true;
              prog = 0.0;
            }
          }

          if (active) {
            prog += dt / SolvilleCatalog.artisanPressCycleSeconds;
            if (prog >= 1.0) {
              prog = 0.0;
              active = false;
              crates = (crates + 1).clamp(0, 2);
            }
          }

          if (active != tile.producerActive ||
              prog != tile.producerProgress ||
              crates != tile.producerCrates) {
            tile = tile.copyWith(
              producerActive: active,
              producerProgress: prog,
              producerCrates: crates,
            );
            tileChanged = true;
          }
        }

        if (tile.animal != null &&
            (isSunPassActive || !tile.structure.requiresSunPass)) {
          final animal = tile.animal!;
          final def = SolvilleCatalog.animals[animal.type]!;
          if (animal.readyCrates < 3) {
            final canProduce =
                animal.type == AnimalType.bee || animal.feedLevel > 0.02;
            if (canProduce) {
              var speedMult = 1.0;
              if (animal.type == AnimalType.bee) {
                speedMult += _computeBeeFlowerBonus(
                  updated ?? sourceTiles,
                  size,
                  x,
                  y,
                );
              }
              var nextProg =
                  animal.progress + (dt / def.cycleSeconds) * speedMult;
              var nextCrates = animal.readyCrates;
              var nextFeed = animal.feedLevel;
              if (animal.type != AnimalType.bee) {
                nextFeed = (nextFeed - (dt / (def.cycleSeconds * 2.5))).clamp(
                  0.0,
                  1.0,
                );
              }
              if (nextProg >= 1.0) {
                nextProg -= 1.0;
                nextCrates = (nextCrates + 1).clamp(0, 3);
              }
              tile = tile.copyWith(
                animal: animal.copyWith(
                  progress: nextProg,
                  readyCrates: nextCrates,
                  feedLevel: nextFeed,
                ),
              );
              tileChanged = true;
            }
          }
        }

        if (tileChanged) {
          writeTile(idx, tile);
        }
      }
    }

    if (updated == null && updatedBarn == null) {
      return state;
    }

    return state.copyWith(
      tiles: updated ?? state.tiles,
      barnStock: updatedBarn ?? state.barnStock,
    );
  }

  double _computeBeeFlowerBonus(
    List<TileState> tiles,
    int size,
    int cx,
    int cy,
  ) {
    var bonus = 0.0;
    for (var dy = -2; dy <= 2; dy++) {
      for (var dx = -2; dx <= 2; dx++) {
        if (dx == 0 && dy == 0) continue;
        final nx = cx + dx;
        final ny = cy + dy;
        if (nx < 0 || ny < 0 || nx >= size || ny >= size) continue;
        final neighbor = tiles[ny * size + nx];
        final crop = neighbor.crop;
        if (crop != null && crop.growth >= 0.45) {
          bonus += crop.cropId == ProductId.lavender ? 0.35 : 0.10;
        } else if (neighbor.structure == StructureType.flowerArch ||
            neighbor.structure == StructureType.lemonTree) {
          bonus += 0.18;
        }
      }
    }
    return bonus.clamp(0.0, 1.05);
  }

  GameState _tickFarmerAndQueue(
    GameState state,
    double dt,
    List<SimEvent> events,
  ) {
    var farmer = state.farmer;

    if (farmer.workTimer > 0.0) {
      final remainingWork = (farmer.workTimer - dt).clamp(0.0, 10.0);
      return state.copyWith(farmer: farmer.copyWith(workTimer: remainingWork));
    }

    if (state.actionQueue.isEmpty) {
      return state;
    }

    final currentAction = state.actionQueue.first;

    // Auto-refill detour: if next action is watering and watering can is empty,
    // prepend a trip to the Stone Well automatically!
    if (currentAction.kind == ActionKind.water && farmer.waterCharges <= 0) {
      final refillAction = QueuedAction(
        id: state.nextActionId,
        target: wellPos,
        kind: ActionKind.refillWater,
      );
      final updatedQueue = <QueuedAction>[refillAction, ...state.actionQueue];
      return state.copyWith(
        actionQueue: updatedQueue,
        nextActionId: state.nextActionId + 1,
        farmer: farmer.copyWith(activePath: const <GridPos>[]),
      );
    }

    if (_isInRangeForAction(state, farmer, currentAction.target)) {
      final dx = currentAction.target.x - farmer.x;
      final dy = currentAction.target.y - farmer.y;
      final stateFacing = state.copyWith(
        farmer: farmer.copyWith(
          facingX: dx == 0 && dy == 0 ? farmer.facingX : dx,
          facingY: dx == 0 && dy == 0 ? farmer.facingY : dy,
          activePath: const <GridPos>[],
        ),
      );
      return _executeFrontAction(stateFacing, currentAction, events);
    }

    var path = farmer.activePath;
    if (path.isEmpty) {
      final computed = pathfinder.findPath(
        start: farmer.currentTile,
        goal: currentAction.target,
        gridSize: state.gridSize,
        isWalkable: (p) => state.tileAt(p).isWalkable,
        stepCost: (_, to) => state.tileAt(to).walkCost,
      );
      if (computed.isEmpty) {
        events.add(
          const SimEvent(
            type: SimEventType.statusHint,
            message: 'Path blocked! Adjust garden layout.',
            toast: SolvilleToast(SolvilleToastKind.pathBlocked),
          ),
        );
        return state.copyWith(actionQueue: state.actionQueue.sublist(1));
      }
      path =
          computed.length > 1 &&
              (farmer.x - computed.first.x).abs() < 0.15 &&
              (farmer.y - computed.first.y).abs() < 0.15
          ? computed.sublist(1)
          : computed;
    }

    final currentGround = state.tileAt(farmer.currentTile).ground;
    final pathSpeedBonus =
        (currentGround == GroundType.stonePath ||
            currentGround == GroundType.cobbleLane)
        ? 1.20
        : 1.0;
    final moveSpeed = 1.65 * state.speedMultiplier * pathSpeedBonus;
    var stepBudget = moveSpeed * dt;
    var fx = farmer.x;
    var fy = farmer.y;
    var facingX = farmer.facingX;
    var facingY = farmer.facingY;
    var pathCursor = 0;

    while (stepBudget > 0.0 && pathCursor < path.length) {
      final wp = path[pathCursor];
      final vx = wp.x - fx;
      final vy = wp.y - fy;
      final dist = math.sqrt(vx * vx + vy * vy);
      if (dist <= 0.001) {
        fx = wp.x.toDouble();
        fy = wp.y.toDouble();
        pathCursor++;
        continue;
      }
      facingX = vx / dist;
      facingY = vy / dist;
      if (stepBudget >= dist) {
        fx = wp.x.toDouble();
        fy = wp.y.toDouble();
        stepBudget -= dist;
        pathCursor++;
      } else {
        fx += facingX * stepBudget;
        fy += facingY * stepBudget;
        stepBudget = 0.0;
      }
    }

    final nextActivePath = pathCursor == 0
        ? path
        : (pathCursor >= path.length
              ? const <GridPos>[]
              : path.sublist(pathCursor));

    return state.copyWith(
      farmer: farmer.copyWith(
        x: fx,
        y: fy,
        facingX: facingX,
        facingY: facingY,
        activePath: nextActivePath,
        walkBobPhase: (farmer.walkBobPhase + dt * 4.5) % (math.pi * 2),
      ),
    );
  }

  bool _isInRangeForAction(
    GameState state,
    FarmerState farmer,
    GridPos target,
  ) {
    final targetTile = state.tileAt(target);
    final dx = (farmer.x - target.x).abs();
    final dy = (farmer.y - target.y).abs();
    if (targetTile.isWalkable) {
      return dx <= 0.32 && dy <= 0.32;
    }
    return dx <= 1.18 && dy <= 1.18 && (dx + dy) <= 1.45;
  }

  GameState _executeFrontAction(
    GameState state,
    QueuedAction action,
    List<SimEvent> events,
  ) {
    final remainingQueue = state.actionQueue.sublist(1);
    final pos = action.target;
    final tileIndex = pos.y * state.gridSize + pos.x;
    final tile = state.tiles[tileIndex];
    final updatedTiles = List<TileState>.from(state.tiles);
    final actionEmoji = switch (action.kind) {
      ActionKind.dig => '⛏️',
      ActionKind.removeStructure => '🌿',
      ActionKind.plant => '🌱',
      ActionKind.water || ActionKind.refillWater => '💧',
      ActionKind.compost => '✨',
      ActionKind.harvest || ActionKind.pickupCrate => '📦',
      ActionKind.tendAnimal => '🌾',
      ActionKind.loadArtisan => '🫙',
      ActionKind.placeBuild => '🔨',
      _ => '☀️',
    };
    final workDuration = switch (action.kind) {
      ActionKind.plant ||
      ActionKind.pickupCrate ||
      ActionKind.sellAtStall ||
      ActionKind.storeInBarn => 0.22,
      ActionKind.water ||
      ActionKind.harvest ||
      ActionKind.compost ||
      ActionKind.tendAnimal => 0.25,
      ActionKind.dig ||
      ActionKind.removeStructure ||
      ActionKind.refillWater ||
      ActionKind.loadArtisan => 0.28,
      ActionKind.placeBuild ||
      ActionKind.claimLandmark ||
      ActionKind.smart => 0.30,
    };
    var nextState = state.copyWith(
      actionQueue: remainingQueue,
      farmer: state.farmer.copyWith(
        workTimer: workDuration,
        lastActionEmoji: actionEmoji,
      ),
    );

    switch (action.kind) {
      case ActionKind.refillWater:
        nextState = nextState.copyWith(
          farmer: nextState.farmer.copyWith(
            waterCharges: nextState.maxWaterCharges,
          ),
        );
        events.add(
          SimEvent(
            type: SimEventType.refill,
            tile: pos,
            message: 'Watering can refilled!',
            toast: const SolvilleToast(SolvilleToastKind.waterRefilled),
          ),
        );
        return nextState;

      case ActionKind.dig:
        if (tile.structure == StructureType.none &&
            tile.landmark == LandmarkKind.none) {
          final wasWeeds = tile.ground == GroundType.weeds;
          updatedTiles[tileIndex] = tile.copyWith(
            ground: GroundType.soil,
            crop: null,
            moisture: math.max(tile.moisture, 0.25),
          );
          nextState = nextState.copyWith(
            tiles: updatedTiles,
            coins: nextState.coins + (wasWeeds ? 1 : 0),
            weedsClearedCount:
                nextState.weedsClearedCount + (wasWeeds ? 1 : 0),
          );
          events.add(SimEvent(type: SimEventType.dig, tile: pos));
          if (wasWeeds) {
            nextState = _rollWeedTreasure(nextState, pos, tileIndex, events);
          }
        }
        return nextState;

      case ActionKind.plant:
        final seed = action.seedId ?? nextState.selectedSeed;
        final def = SolvilleCatalog.crops[seed];
        final isUnlocked = nextState.unlockedSeeds.contains(seed);
        final trialCount = nextState.trialSeeds[seed] ?? 0;
        if (def != null &&
            (isUnlocked || trialCount > 0) &&
            tile.structure == StructureType.none &&
            tile.landmark == LandmarkKind.none &&
            tile.crop == null) {
          final seedCost = isUnlocked ? def.seedCost : 0;
          if (nextState.coins < seedCost) {
            events.add(
              SimEvent(
                type: SimEventType.statusHint,
                tile: pos,
                message: 'Need ${def.seedCost}☀️ for ${def.name} seeds!',
                toast: SolvilleToast(
                  SolvilleToastKind.needCoinsForSeed,
                  product: seed,
                  cost: def.seedCost,
                ),
              ),
            );
            return nextState;
          }
          var updatedTrials = nextState.trialSeeds;
          var nextSelectedSeed = nextState.selectedSeed;
          if (!isUnlocked && trialCount > 0) {
            updatedTrials = Map<ProductId, int>.from(updatedTrials);
            if (trialCount <= 1) {
              updatedTrials.remove(seed);
              if (nextSelectedSeed == seed) {
                nextSelectedSeed = ProductId.tomato;
              }
            } else {
              updatedTrials[seed] = trialCount - 1;
            }
          }
          updatedTiles[tileIndex] = tile.copyWith(
            ground: GroundType.soil,
            moisture: math.max(tile.moisture, 0.35),
            crop: PlantedCrop(
              cropId: seed,
              growth: 0.04,
              harvestsLeft: def.maxHarvests,
            ),
          );
          final wasOnboardingStep2 = nextState.onboardingStep == 2;
          nextState = nextState.copyWith(
            tiles: updatedTiles,
            coins: nextState.coins - seedCost,
            trialSeeds: updatedTrials,
            selectedSeed: nextSelectedSeed,
            onboardingStep: wasOnboardingStep2 ? 3 : nextState.onboardingStep,
          );
          events.add(SimEvent(type: SimEventType.plant, tile: pos));
          if (wasOnboardingStep2) {
            events.add(
              SimEvent(
                type: SimEventType.questCompleted,
                tile: pos,
                message: '🎉 Tutorial complete!',
                toast: const SolvilleToast(SolvilleToastKind.tutorialComplete),
              ),
            );
          }
        }
        return nextState;

      case ActionKind.water:
        if (tile.ground == GroundType.soil &&
            nextState.farmer.waterCharges > 0) {
          updatedTiles[tileIndex] = tile.copyWith(
            moisture: 1.0,
            crop: tile.crop?.copyWith(thirstySeconds: 0.0),
          );
          if (nextState.upgradeTier(UpgradeTrack.wateringCan) >= 2) {
            for (final adj in pos.cardinalNeighbors) {
              if (nextState.inBounds(adj)) {
                final adjIdx = adj.y * nextState.gridSize + adj.x;
                final adjTile = updatedTiles[adjIdx];
                if (adjTile.ground == GroundType.soil) {
                  updatedTiles[adjIdx] = adjTile.copyWith(
                    moisture: math.max(adjTile.moisture, 0.85),
                  );
                }
              }
            }
          }
          nextState = nextState.copyWith(
            tiles: updatedTiles,
            farmer: nextState.farmer.copyWith(
              waterCharges: nextState.farmer.waterCharges - 1,
            ),
          );
          events.add(SimEvent(type: SimEventType.water, tile: pos));
        }
        return nextState;

      case ActionKind.compost:
        if (tile.ground == GroundType.soil && !tile.fertilized) {
          if (nextState.coins < SolvilleCatalog.compostCost) {
            events.add(
              const SimEvent(
                type: SimEventType.statusHint,
                message:
                    'Need ${SolvilleCatalog.compostCost}☀️ for Rich Compost!',
                toast: SolvilleToast(
                  SolvilleToastKind.needCoinsForCompost,
                  cost: SolvilleCatalog.compostCost,
                ),
              ),
            );
            return nextState;
          }
          updatedTiles[tileIndex] = tile.copyWith(fertilized: true);
          nextState = nextState.copyWith(
            tiles: updatedTiles,
            coins: nextState.coins - SolvilleCatalog.compostCost,
            compostedPlotsCount: nextState.compostedPlotsCount + 1,
          );
          events.add(SimEvent(type: SimEventType.compost, tile: pos));
        }
        return nextState;

      case ActionKind.harvest:
        ProductId? harvestedProduct;
        var harvestedGolden = false;
        if (tile.crop != null && tile.crop!.isRipe) {
          final crop = tile.crop!;
          harvestedProduct = crop.cropId;
          harvestedGolden = crop.isGolden;
          final remainingHarvests = crop.harvestsLeft - 1;
          updatedTiles[tileIndex] = tile.copyWith(
            crop: remainingHarvests > 0
                ? crop.copyWith(
                    growth: 0.35,
                    harvestsLeft: remainingHarvests,
                    isGolden: false,
                  )
                : null,
          );
        } else if (tile.animal != null && tile.animal!.readyCrates > 0) {
          final animal = tile.animal!;
          harvestedProduct = SolvilleCatalog.animals[animal.type]!.product;
          updatedTiles[tileIndex] = tile.copyWith(
            animal: animal.copyWith(readyCrates: animal.readyCrates - 1),
          );
        } else if (tile.structure == StructureType.lemonTree &&
            tile.producerCrates > 0) {
          harvestedProduct = ProductId.lemon;
          updatedTiles[tileIndex] = tile.copyWith(
            producerCrates: tile.producerCrates - 1,
          );
        } else if (tile.structure == StructureType.artisanPress &&
            tile.producerCrates > 0) {
          harvestedProduct = tile.kettleRecipe.outputProduct;
          updatedTiles[tileIndex] = tile.copyWith(
            producerCrates: tile.producerCrates - 1,
          );
        }

        if (harvestedProduct != null) {
          final nextCombo = nextState.comboTimer > 0.0
              ? (nextState.comboStreak + 1).clamp(1, 20)
              : 1;
          final comboBonus = nextCombo >= 2 ? nextCombo : 0;
          final goldenBonus = harvestedGolden
              ? (SolvilleCatalog.productBaseValues[harvestedProduct] ?? 20)
              : 0;
          final extraCoins = comboBonus + goldenBonus;
          nextState = nextState.copyWith(
            tiles: updatedTiles,
            totalCratesHarvested: nextState.totalCratesHarvested + 1,
            coins: nextState.coins + extraCoins,
            lifetimeCoinsEarned: nextState.lifetimeCoinsEarned + extraCoins,
            comboStreak: nextCombo,
            comboTimer: 8.5,
            onboardingStep: nextState.onboardingStep == 0
                ? 1
                : nextState.onboardingStep,
          );
          nextState = _giveOrDropCrate(nextState, pos, harvestedProduct);
          events.add(
            SimEvent(
              type: harvestedGolden
                  ? SimEventType.goldenHarvest
                  : SimEventType.harvest,
              tile: pos,
              amount: nextCombo,
              message: harvestedGolden ? '✨ 2× +$goldenBonus☀️' : null,
              toast: harvestedGolden
                  ? SolvilleToast(
                      SolvilleToastKind.goldenHarvest,
                      product: harvestedProduct,
                      coins: goldenBonus,
                    )
                  : null,
            ),
          );
        }
        return nextState;

      case ActionKind.loadArtisan:
        if (tile.structure == StructureType.artisanPress &&
            !tile.producerActive &&
            tile.producerCrates < 2) {
          final loaded = _tryConsumeKettleFromHandAndBarn(
            nextState,
            tile.kettleRecipe,
          );
          if (loaded != null) {
            updatedTiles[tileIndex] = tile.copyWith(
              producerActive: true,
              producerProgress: 0.0,
            );
            nextState = nextState.copyWith(
              tiles: updatedTiles,
              farmer: nextState.farmer.copyWith(carriedCrates: loaded.carried),
              barnStock: loaded.barn,
            );
            events.add(
              SimEvent(
                type: SimEventType.compost,
                tile: pos,
                message: 'Simmering Gourmet Preserves! 🫙',
                toast: const SolvilleToast(
                  SolvilleToastKind.simmeringPreserves,
                ),
              ),
            );
          }
        }
        return nextState;

      case ActionKind.pickupCrate:
        final crate = tile.droppedCrate;
        if (crate != null) {
          if (nextState.farmer.carriedCrates.length <
              nextState.maxCarryCrates) {
            updatedTiles[tileIndex] = tile.copyWith(droppedCrate: null);
            nextState = nextState.copyWith(
              tiles: updatedTiles,
              farmer: nextState.farmer.copyWith(
                carriedCrates: <ProductId>[
                  ...nextState.farmer.carriedCrates,
                  crate,
                ],
              ),
            );
            events.add(SimEvent(type: SimEventType.harvest, tile: pos));
          } else {
            events.add(
              const SimEvent(
                type: SimEventType.statusHint,
                message: 'Hands full! Deliver crates or upgrade Crate Stacker.',
                toast: SolvilleToast(SolvilleToastKind.handsFull),
              ),
            );
          }
        }
        return nextState;

      case ActionKind.sellAtStall:
        final carried = List<ProductId>.from(nextState.farmer.carriedCrates);
        if (carried.isEmpty) {
          events.add(
            const SimEvent(
              type: SimEventType.statusHint,
              message: 'Harvest crops into crates first, then bring them here!',
              toast: SolvilleToast(SolvilleToastKind.harvestCratesFirst),
            ),
          );
          return nextState;
        }
        final stall = List<ProductId>.from(nextState.market.stallCrates);
        var movedToStall = 0;
        while (carried.isNotEmpty && stall.length < MarketState.maxStallSlots) {
          stall.add(carried.removeAt(0));
          movedToStall++;
        }
        final updatedBarn = Map<ProductId, int>.from(nextState.barnStock);
        var movedToBarn = 0;
        while (carried.isNotEmpty) {
          final item = carried.removeAt(0);
          updatedBarn[item] = (updatedBarn[item] ?? 0) + 1;
          movedToBarn++;
        }
        if (movedToStall > 0) {
          events.add(
            SimEvent(
              type: SimEventType.statusHint,
              tile: pos,
              amount: movedToStall,
              toast: const SolvilleToast(SolvilleToastKind.soldCrate),
            ),
          );
        } else if (movedToBarn > 0) {
          events.add(
            const SimEvent(
              type: SimEventType.statusHint,
              tile: barnPos,
              message: 'Crates stored safely in the Barn!',
              toast: SolvilleToast(SolvilleToastKind.storedInBarn),
            ),
          );
        }
        return nextState.copyWith(
          farmer: nextState.farmer.copyWith(carriedCrates: carried),
          barnStock: updatedBarn,
          market: nextState.market.copyWith(stallCrates: stall),
          onboardingStep: movedToStall > 0 && nextState.onboardingStep == 1
              ? 2
              : nextState.onboardingStep,
        );

      case ActionKind.storeInBarn:
        final carried = List<ProductId>.from(nextState.farmer.carriedCrates);
        final updatedBarn = Map<ProductId, int>.from(nextState.barnStock);
        if (carried.isNotEmpty) {
          for (final item in carried) {
            updatedBarn[item] = (updatedBarn[item] ?? 0) + 1;
          }
          events.add(
            const SimEvent(
              type: SimEventType.statusHint,
              tile: barnPos,
              message: 'Crates stored safely in the Barn!',
              toast: SolvilleToast(SolvilleToastKind.storedInBarn),
            ),
          );
          return nextState.copyWith(
            barnStock: updatedBarn,
            farmer: nextState.farmer.copyWith(
              carriedCrates: const <ProductId>[],
            ),
          );
        } else if (updatedBarn.isNotEmpty &&
            nextState.farmer.carriedCrates.length < nextState.maxCarryCrates) {
          final sortedKeys = updatedBarn.keys.toList()
            ..sort(
              (a, b) => nextState.market
                  .unitPriceFor(b)
                  .compareTo(nextState.market.unitPriceFor(a)),
            );
          final picked = <ProductId>[];
          for (final key in sortedKeys) {
            while ((updatedBarn[key] ?? 0) > 0 &&
                picked.length < nextState.maxCarryCrates) {
              updatedBarn[key] = updatedBarn[key]! - 1;
              if (updatedBarn[key] == 0) updatedBarn.remove(key);
              picked.add(key);
            }
          }
          return nextState.copyWith(
            barnStock: updatedBarn,
            farmer: nextState.farmer.copyWith(carriedCrates: picked),
          );
        }
        return nextState;

      case ActionKind.tendAnimal:
        if (tile.animal != null) {
          final def = SolvilleCatalog.animals[tile.animal!.type]!;
          if (nextState.coins < def.tendCost) {
            events.add(
              SimEvent(
                type: SimEventType.statusHint,
                message: 'Need ${def.tendCost}☀️ for animal feed!',
                toast: SolvilleToast(
                  SolvilleToastKind.needCoinsForFeed,
                  cost: def.tendCost,
                ),
              ),
            );
            return nextState;
          }
          updatedTiles[tileIndex] = tile.copyWith(
            animal: tile.animal!.copyWith(feedLevel: 1.0),
          );
          nextState = nextState.copyWith(
            tiles: updatedTiles,
            coins: nextState.coins - def.tendCost,
          );
          events.add(
            SimEvent(
              type: SimEventType.water,
              tile: pos,
              message: 'Fed ${def.name}!',
              toast: SolvilleToast(
                SolvilleToastKind.fedAnimal,
                animal: tile.animal!.type,
              ),
            ),
          );
        }
        return nextState;

      case ActionKind.placeBuild:
        final itemType = action.buildItem ?? nextState.selectedBuildItem;
        final def = SolvilleCatalog.buildItems[itemType]!;
        if (tile.structure != StructureType.none || tile.crop != null) {
          return nextState;
        }
        if (nextState.coins < def.cost) {
          events.add(
            SimEvent(
              type: SimEventType.statusHint,
              message: 'Need ${def.cost}☀️ for ${def.name}!',
              toast: SolvilleToast(
                SolvilleToastKind.needCoinsForBuild,
                buildItem: itemType,
                cost: def.cost,
              ),
            ),
          );
          return nextState;
        }

        if (itemType == BuildItemType.stonePath) {
          updatedTiles[tileIndex] = tile.copyWith(ground: GroundType.stonePath);
        } else {
          final structure = switch (itemType) {
            BuildItemType.sprinklerRotary => StructureType.sprinklerRotary,
            BuildItemType.sprinklerSolar => StructureType.sprinklerSolar,
            BuildItemType.lemonTree => StructureType.lemonTree,
            BuildItemType.artisanPress => StructureType.artisanPress,
            BuildItemType.henhouse => StructureType.henhouse,
            BuildItemType.beehive => StructureType.beehive,
            BuildItemType.cowPaddock => StructureType.cowPaddock,
            BuildItemType.lantern => StructureType.lantern,
            BuildItemType.flowerArch => StructureType.flowerArch,
            BuildItemType.stonePath => StructureType.none,
          };
          final animalState = switch (itemType) {
            BuildItemType.henhouse => const AnimalUnitState(
              type: AnimalType.chicken,
            ),
            BuildItemType.beehive => const AnimalUnitState(
              type: AnimalType.bee,
            ),
            BuildItemType.cowPaddock => const AnimalUnitState(
              type: AnimalType.cow,
            ),
            _ => null,
          };
          var updatedFarmer = nextState.farmer;
          if (!structure.isWalkable && updatedFarmer.currentTile == pos) {
            for (final adj in pos.cardinalNeighbors) {
              if (nextState.inBounds(adj) && nextState.tileAt(adj).isWalkable) {
                updatedFarmer = updatedFarmer.copyWith(
                  x: adj.x.toDouble(),
                  y: adj.y.toDouble(),
                );
                break;
              }
            }
          }
          updatedTiles[tileIndex] = tile.copyWith(
            ground: GroundType.grass,
            structure: structure,
            animal: animalState,
            sprinklerCooldown: 1.0,
            producerProgress: 0.0,
            producerCrates: 0,
            producerActive: false,
          );
          nextState = nextState.copyWith(farmer: updatedFarmer);
        }

        nextState = nextState.copyWith(
          tiles: updatedTiles,
          coins: nextState.coins - def.cost,
        );
        events.add(
          SimEvent(
            type: SimEventType.shopPurchase,
            tile: pos,
            message: 'Placed ${def.name}!',
            toast: SolvilleToast(
              SolvilleToastKind.placedBuild,
              buildItem: itemType,
            ),
          ),
        );
        return nextState;

      case ActionKind.removeStructure:
        if (tile.structure.isRemovable) {
          updatedTiles[tileIndex] = tile.copyWith(
            ground: tile.crop == null ? GroundType.grass : tile.ground,
            moisture: tile.crop == null ? 0.0 : tile.moisture,
            fertilized: tile.crop == null ? false : tile.fertilized,
            structure: StructureType.none,
            animal: null,
            producerProgress: 0.0,
            producerCrates: 0,
            producerActive: false,
          );
          nextState = nextState.copyWith(tiles: updatedTiles);
          events.add(SimEvent(type: SimEventType.dig, tile: pos));
        } else if (tile.structure == StructureType.none &&
            (tile.ground == GroundType.soil ||
                tile.ground == GroundType.stonePath ||
                tile.ground == GroundType.weeds ||
                tile.crop != null)) {
          updatedTiles[tileIndex] = tile.copyWith(
            ground: GroundType.grass,
            moisture: 0.0,
            fertilized: false,
            crop: null,
          );
          nextState = nextState.copyWith(tiles: updatedTiles);
          events.add(SimEvent(type: SimEventType.dig, tile: pos));
        }
        return nextState;

      case ActionKind.claimLandmark:
        return _claimLandmarkAt(nextState, pos, tileIndex, events);

      case ActionKind.smart:
        return nextState;
    }
  }

  bool _canLoadKettle(GameState state, TileState tile) {
    final carried = state.farmer.carriedCrates;
    if (carried.isEmpty) return false;
    final req = tile.kettleRecipe.requiredIngredients;
    if (req.isEmpty) {
      return carried.any((c) => c.canMakePreserves);
    }
    if (!carried.any((c) => req.contains(c))) return false;
    for (final ingredient in req) {
      final count =
          carried.where((c) => c == ingredient).length +
          (state.barnStock[ingredient] ?? 0);
      if (count < 1) return false;
    }
    return true;
  }

  Map<ProductId, int>? _tryPullKettleIngredientsFromBarn(
    KettleRecipeId recipe,
    Map<ProductId, int> barnSource,
  ) {
    final req = recipe.requiredIngredients;
    if (req.isEmpty) {
      for (final entry in barnSource.entries) {
        if (entry.key.canMakePreserves && entry.value > 0) {
          final map = Map<ProductId, int>.from(barnSource);
          final remaining = entry.value - 1;
          if (remaining <= 0) {
            map.remove(entry.key);
          } else {
            map[entry.key] = remaining;
          }
          return map;
        }
      }
      return null;
    }
    for (final ingredient in req) {
      if ((barnSource[ingredient] ?? 0) < 1) return null;
    }
    final map = Map<ProductId, int>.from(barnSource);
    for (final ingredient in req) {
      final remaining = (map[ingredient] ?? 1) - 1;
      if (remaining <= 0) {
        map.remove(ingredient);
      } else {
        map[ingredient] = remaining;
      }
    }
    return map;
  }

  ({List<ProductId> carried, Map<ProductId, int> barn})?
  _tryConsumeKettleFromHandAndBarn(GameState state, KettleRecipeId recipe) {
    final carried = List<ProductId>.from(state.farmer.carriedCrates);
    final barn = Map<ProductId, int>.from(state.barnStock);
    final req = recipe.requiredIngredients;
    if (req.isEmpty) {
      final idx = carried.indexWhere((c) => c.canMakePreserves);
      if (idx < 0) return null;
      carried.removeAt(idx);
      return (carried: carried, barn: barn);
    }
    for (final ingredient in req) {
      final handIdx = carried.indexOf(ingredient);
      if (handIdx >= 0) {
        carried.removeAt(handIdx);
      } else if ((barn[ingredient] ?? 0) > 0) {
        final nextCount = barn[ingredient]! - 1;
        if (nextCount <= 0) {
          barn.remove(ingredient);
        } else {
          barn[ingredient] = nextCount;
        }
      } else {
        return null;
      }
    }
    return (carried: carried, barn: barn);
  }

  GameState _rollWeedTreasure(
    GameState state,
    GridPos pos,
    int tileIndex,
    List<SimEvent> events,
  ) {
    final roll = _rng.nextDouble();
    if (roll < 0.18) {
      // Hidden coin pouch (+5☀️ extra)
      events.add(
        SimEvent(
          type: SimEventType.weedTreasure,
          tile: pos,
          amount: 5,
          message: '+5☀️',
        ),
      );
      return state.copyWith(
        coins: state.coins + 5,
        lifetimeCoinsEarned: state.lifetimeCoinsEarned + 5,
      );
    }
    if (roll < 0.27) {
      // Natural free compost enrichment
      final tiles = List<TileState>.from(state.tiles);
      tiles[tileIndex] = tiles[tileIndex].copyWith(fertilized: true);
      events.add(
        SimEvent(
          type: SimEventType.weedTreasure,
          tile: pos,
          message: '✨🌱',
        ),
      );
      return state.copyWith(
        tiles: tiles,
        compostedPlotsCount: state.compostedPlotsCount + 1,
      );
    }
    if (roll < 0.36 && state.totalCratesHarvested >= 1) {
      final seed = _pickLockedGourmetTrialSeed(state);
      if (seed != null) {
        final trials = Map<ProductId, int>.from(state.trialSeeds);
        trials[seed] = (trials[seed] ?? 0) + 1;
        events.add(
          SimEvent(
            type: SimEventType.weedTreasure,
            tile: pos,
            message: '+1 ${SolvilleCatalog.productEmoji(seed)}',
          ),
        );
        return state.copyWith(trialSeeds: trials);
      }
    }
    return state;
  }

  ProductId? _pickLockedGourmetTrialSeed(GameState state) {
    const gourmet = <ProductId>[
      ProductId.corn,
      ProductId.lavender,
      ProductId.pumpkin,
    ];
    final locked = gourmet
        .where((s) => !state.unlockedSeeds.contains(s))
        .toList();
    if (locked.isEmpty) return null;
    return locked[_rng.nextInt(locked.length)];
  }

  GameState _claimLandmarkAt(
    GameState state,
    GridPos pos,
    int tileIndex,
    List<SimEvent> events,
  ) {
    final tile = state.tileAt(pos);
    if (tile.landmark == LandmarkKind.none || tile.landmarkClaimed) {
      return state;
    }
    final updatedTiles = List<TileState>.from(state.tiles);
    var coinReward = 25;
    var updatedTrials = state.trialSeeds;
    var updatedWater = state.farmer.waterCharges;
    var addedCompost = 0;

    switch (tile.landmark) {
      case LandmarkKind.treasureCache:
        coinReward = 35;
        updatedTiles[tileIndex] = tile.copyWith(
          landmark: LandmarkKind.none,
          landmarkClaimed: false,
        );
        final bonusSeed = _pickLockedGourmetTrialSeed(state);
        if (bonusSeed != null) {
          updatedTrials = Map<ProductId, int>.from(updatedTrials);
          updatedTrials[bonusSeed] = (updatedTrials[bonusSeed] ?? 0) + 1;
        }
      case LandmarkKind.wildflowerShrine:
        coinReward = 25;
        updatedTiles[tileIndex] = tile.copyWith(
          landmark: LandmarkKind.none,
          landmarkClaimed: false,
          ground: GroundType.stonePath,
        );
        for (final adj in pos.allNeighbors) {
          if (!state.inBounds(adj)) continue;
          final idx = adj.y * state.gridSize + adj.x;
          final nTile = updatedTiles[idx];
          if (nTile.ground == GroundType.soil && !nTile.fertilized) {
            updatedTiles[idx] = nTile.copyWith(fertilized: true);
            addedCompost++;
          }
        }
      case LandmarkKind.oasisFountain:
        coinReward = 20;
        updatedWater = state.maxWaterCharges;
        updatedTiles[tileIndex] = tile.copyWith(landmarkClaimed: true);
      case LandmarkKind.none:
        return state;
    }

    events.add(
      SimEvent(
        type: SimEventType.landmarkDiscovered,
        tile: pos,
        amount: coinReward,
        message: '🗺️ +$coinReward☀️',
        toast: SolvilleToast(
          SolvilleToastKind.landmarkDiscovered,
          coins: coinReward,
        ),
      ),
    );

    return state.copyWith(
      tiles: updatedTiles,
      coins: state.coins + coinReward,
      lifetimeCoinsEarned: state.lifetimeCoinsEarned + coinReward,
      trialSeeds: updatedTrials,
      farmer: state.farmer.copyWith(waterCharges: updatedWater),
      compostedPlotsCount: state.compostedPlotsCount + addedCompost,
    );
  }

  GameState _giveOrDropCrate(
    GameState state,
    GridPos sourcePos,
    ProductId product,
  ) {
    if (state.farmer.carriedCrates.length < state.maxCarryCrates) {
      return state.copyWith(
        farmer: state.farmer.copyWith(
          carriedCrates: <ProductId>[...state.farmer.carriedCrates, product],
        ),
      );
    }

    final candidates = <GridPos>[sourcePos, ...sourcePos.allNeighbors];
    final updatedTiles = List<TileState>.from(state.tiles);
    for (final candidate in candidates) {
      if (!state.inBounds(candidate) || candidate.y == 0) continue;
      final idx = candidate.y * state.gridSize + candidate.x;
      final t = updatedTiles[idx];
      if (t.isWalkable && t.droppedCrate == null) {
        updatedTiles[idx] = t.copyWith(droppedCrate: product);
        return state.copyWith(tiles: updatedTiles);
      }
    }

    final updatedBarn = Map<ProductId, int>.from(state.barnStock);
    updatedBarn[product] = (updatedBarn[product] ?? 0) + 1;
    return state.copyWith(barnStock: updatedBarn);
  }

  GameState _ensureNoSoftLock(GameState state, List<SimEvent> events) {
    if (state.coins >= 6) return state;
    if (state.farmer.carriedCrates.isNotEmpty ||
        state.market.stallCrates.isNotEmpty ||
        state.totalBarnCrates > 0) {
      return state;
    }
    final hasAnyActiveFarmAsset = state.tiles.any(
      (t) =>
          t.crop != null ||
          t.droppedCrate != null ||
          t.animal != null ||
          t.structure == StructureType.lemonTree ||
          t.producerCrates > 0,
    );
    if (hasAnyActiveFarmAsset) return state;

    events.add(
      const SimEvent(
        type: SimEventType.coinsEarned,
        amount: 25,
        message: 'Mayor Sunny gifted a 25☀️ Village Seed Grant!',
        toast: SolvilleToast(SolvilleToastKind.villageGrant),
      ),
    );
    return state.copyWith(coins: state.coins + 25);
  }
}
