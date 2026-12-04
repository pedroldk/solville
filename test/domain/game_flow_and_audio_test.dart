import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solville/data/repositories/save_game_repository.dart';
import 'package:solville/data/services/cozy_sound_service.dart';
import 'package:solville/domain/models/catalog.dart';
import 'package:solville/domain/models/game_state.dart';
import 'package:solville/domain/models/grid_pos.dart';
import 'package:solville/domain/models/market_state.dart';
import 'package:solville/domain/models/solville_toast.dart';
import 'package:solville/domain/models/tile_state.dart';
import 'package:solville/domain/simulation/farm_simulation_engine.dart';
import 'package:solville/ui/view_models/solville_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Smart Nearest-Neighbor Batch Routing & Snappy Flow', () {
    test('queueAllReadyHarvests orders targets via greedy nearest-neighbor from Sol', () {
      final engine = FarmSimulationEngine(random: math.Random(1));
      var state = engine.createNewGame();

      // Create 3 ripe plots: (4,3) starter tomato, plus far (9,9) and near (8,8),
      // while placing Sol at (9,8) so nearest-neighbor visits (9,9)/(8,8) before (4,3).
      final tiles = List<TileState>.from(state.tiles);
      for (final pos in const <GridPos>[GridPos(8, 8), GridPos(9, 9)]) {
        tiles[pos.y * state.gridSize + pos.x] = const TileState(
          ground: GroundType.soil,
          moisture: 1.0,
          crop: PlantedCrop(
            cropId: ProductId.carrot,
            growth: 1.0,
            harvestsLeft: 1,
          ),
        );
      }
      state = state.copyWith(
        tiles: tiles,
        farmer: state.farmer.copyWith(x: 9.0, y: 8.5),
      );

      final batched = engine.queueAllReadyHarvests(state).state;
      expect(
        batched.actionQueue.map((a) => a.target).toList(),
        equals(const <GridPos>[
          GridPos(9, 9),
          GridPos(8, 8),
          GridPos(4, 3),
        ]),
      );
    });

    test('queueAllThirstyPlots continues nearest-neighbor from last queued target', () {
      final engine = FarmSimulationEngine(random: math.Random(2));
      var state = engine.createNewGame();

      // Clear starter crops and place dry soil beds at (2,2), (8,2), and (8,3).
      final tiles = List<TileState>.from(state.tiles);
      for (var i = 0; i < tiles.length; i++) {
        if (tiles[i].ground == GroundType.soil) {
          tiles[i] = const TileState(ground: GroundType.grass);
        }
      }
      for (final pos in const <GridPos>[
        GridPos(2, 2),
        GridPos(8, 2),
        GridPos(8, 3),
      ]) {
        tiles[pos.y * state.gridSize + pos.x] = const TileState(
          ground: GroundType.soil,
          moisture: 0.1,
          crop: PlantedCrop(
            cropId: ProductId.tomato,
            growth: 0.2,
            harvestsLeft: 2,
          ),
        );
      }
      // Sol stands near (2,2), but the existing queued action ends at (8,2) ->
      // next nearest thirsty plot should be (8,3), then (2,2).
      state = state.copyWith(
        tiles: tiles,
        farmer: state.farmer.copyWith(x: 2.0, y: 2.0),
        actionQueue: const <QueuedAction>[
          QueuedAction(
            id: 1,
            target: GridPos(8, 2),
            kind: ActionKind.water,
          ),
        ],
        nextActionId: 2,
      );

      final batched = engine.queueAllThirstyPlots(state).state;
      expect(
        batched.actionQueue.map((a) => a.target).toList(),
        equals(const <GridPos>[
          GridPos(8, 2),
          GridPos(8, 3),
          GridPos(2, 2),
        ]),
      );
    });

    test('action-specific workTimers (0.22-0.30s) and 8.5s comboTimer apply cleanly', () {
      final engine = FarmSimulationEngine(random: math.Random(3));
      var state = engine.createNewGame();

      // Standing right on (4,3) ripe starter tomato -> harvest sets workTimer 0.25 & comboTimer 8.5
      state = state.copyWith(
        farmer: state.farmer.copyWith(x: 4.0, y: 3.0),
      );
      state = engine.enqueueTileTap(state, const GridPos(4, 3)).state;
      state = engine.tick(state, 0.05).state;

      expect(state.farmer.workTimer, closeTo(0.25, 1e-6));
      expect(state.comboTimer, closeTo(8.5, 1e-6));

      // Wait out workTimer, move to (7,4) and dig -> dig sets workTimer 0.28
      for (var i = 0; i < 4; i++) {
        state = engine.tick(state, 0.1).state;
      }
      state = state.copyWith(
        farmer: state.farmer.copyWith(x: 7.0, y: 4.0),
        activeTool: ToolMode.dig,
      );
      state = engine.enqueueTileTap(state, const GridPos(7, 4)).state;
      state = engine.tick(state, 0.05).state;
      expect(state.farmer.workTimer, closeTo(0.28, 1e-6));
    });

    test('sellAtStall emits soldCrate when stocking stall and storedInBarn when stall is full', () {
      final engine = FarmSimulationEngine(random: math.Random(4));
      var state = engine.createNewGame().copyWith(
        farmer: const FarmerState(
          x: 5.0,
          y: 1.0,
          carriedCrates: <ProductId>[ProductId.tomato],
        ),
      );
      state = engine
          .enqueueTileTap(state, FarmSimulationEngine.marketStallPos)
          .state;

      final events = <SimEvent>[];
      for (var i = 0; i < 20 && state.actionQueue.isNotEmpty; i++) {
        final step = engine.tick(state, 0.1);
        state = step.state;
        events.addAll(step.events);
      }
      expect(
        events.any((e) => e.toast?.kind == SolvilleToastKind.soldCrate),
        isTrue,
      );

      // Fill stall to capacity and sell another crate -> storedInBarn toast
      state = state.copyWith(
        farmer: state.farmer.copyWith(
          x: 5.0,
          y: 1.0,
          carriedCrates: const <ProductId>[ProductId.carrot],
        ),
        market: state.market.copyWith(
          stallCrates: List<ProductId>.filled(
            MarketState.maxStallSlots,
            ProductId.tomato,
          ),
        ),
      );
      state = engine
          .enqueueTileTap(state, FarmSimulationEngine.marketStallPos)
          .state;
      final barnEvents = <SimEvent>[];
      for (var i = 0; i < 20 && state.actionQueue.isNotEmpty; i++) {
        final step = engine.tick(state, 0.1);
        state = step.state;
        barnEvents.addAll(step.events);
      }
      expect(
        barnEvents.any((e) => e.toast?.kind == SolvilleToastKind.storedInBarn),
        isTrue,
      );
    });
  });

  group('SolvilleController ergonomics & coin delta tracking', () {
    test('undoLastQueuedAction, deliverCarriedCratesToStall, and coinDeltaEpoch', () async {
      final controller = SolvilleController(
        soundService: CozySoundService(silentPlatformOutput: true),
      );
      await controller.initialize();
      addTearDown(controller.dispose);

      expect(controller.lastCoinDelta, equals(0));
      expect(controller.coinDeltaEpoch, equals(0));

      // Queue two taps on (7,4), then undo only the second one
      controller.handleTileTap(const GridPos(7, 4));
      controller.handleTileTap(const GridPos(7, 4));
      expect(controller.state.actionQueue.length, equals(2));

      controller.undoLastQueuedAction();
      expect(controller.state.actionQueue.length, equals(1));
      expect(controller.state.actionQueue.single.kind, equals(ActionKind.dig));

      // deliverCarriedCratesToStall opens Market when carrying 0 crates
      var marketOpened = false;
      controller.onRequestOpenMarketModal = () => marketOpened = true;
      controller.deliverCarriedCratesToStall();
      expect(marketOpened, isTrue);

      // After harvesting starter tomato (carrying 1 crate), deliverCarriedCratesToStall
      // focuses Market Stall and queues sellAtStall.
      controller.clearActionQueue();
      controller.handleTileTap(const GridPos(4, 3));
      for (var i = 0; i < 30; i++) {
        controller.advanceFrame(0.1);
      }
      expect(controller.state.farmer.carriedCrates, isNotEmpty);

      GridPos? focused;
      controller.onRequestFocusTile = (p) => focused = p;
      controller.deliverCarriedCratesToStall();
      expect(focused, equals(FarmSimulationEngine.marketStallPos));
      expect(
        controller.state.actionQueue.any(
          (a) =>
              a.target == FarmSimulationEngine.marketStallPos &&
              a.kind == ActionKind.sellAtStall,
        ),
        isTrue,
      );

      // Claiming Quest 1 (+15 coins) updates lastCoinDelta and coinDeltaEpoch
      final epochBefore = controller.coinDeltaEpoch;
      controller.claimActiveQuestReward();
      expect(controller.lastCoinDelta, equals(15));
      expect(controller.coinDeltaEpoch, equals(epochBefore + 1));

      // Purchasing Gloves (-90 coins) updates lastCoinDelta and coinDeltaEpoch
      controller.purchaseUpgrade(UpgradeTrack.crateStacker);
      expect(controller.lastCoinDelta, equals(-90));
      expect(controller.coinDeltaEpoch, equals(epochBefore + 2));

      // Public audio bridge helpers execute cleanly under silentPlatformOutput
      controller.playUiTap();
      controller.playModalChime(opening: true);
      controller.playModalChime(opening: false);
    });

    test('stockAllForActiveOrders prioritizes Express -> Daily -> Boom -> High from Barn', () async {
      final seeded = FarmSimulationEngine(random: math.Random(9))
          .createNewGame()
          .copyWith(
            barnStock: const <ProductId, int>{
              ProductId.strawberry: 2, // Express needs 1 (1 already on stall)
              ProductId.carrot: 2, // Daily needs 2
              ProductId.pumpkin: 2, // Boom
              ProductId.corn: 2, // High
              ProductId.tomato: 3, // Steady (should NOT be stocked)
            },
            market: MarketState(
              trends: const <ProductId, MarketTrend>{
                ProductId.strawberry: MarketTrend.steady,
                ProductId.carrot: MarketTrend.steady,
                ProductId.pumpkin: MarketTrend.boom,
                ProductId.corn: MarketTrend.high,
                ProductId.tomato: MarketTrend.steady,
              },
              stallCrates: const <ProductId>[ProductId.strawberry],
              expressOrder: const ExpressOrder(
                villagerName: 'Baker Mateo',
                villagerVariant: 0,
                product: ProductId.strawberry,
                requiredCount: 2,
                deliveredCount: 0,
                remainingSeconds: 40,
                totalSeconds: 60,
                bonusCoins: 35,
              ),
              dailyRequest: const VillageRequest(
                villagerName: 'Chef Lin',
                product: ProductId.carrot,
                requiredCount: 2,
                deliveredCount: 0,
                bonusReward: 20,
              ),
            ),
          );

      await SaveGameRepository().saveGame(seeded);

      final controller = SolvilleController(
        soundService: CozySoundService(silentPlatformOutput: true),
      );
      await controller.initialize();
      addTearDown(controller.dispose);

      expect(controller.state.barnStock[ProductId.pumpkin], equals(2));

      controller.stockAllForActiveOrders();

      // Stall started with 1 strawberry (max 8 slots -> 7 slots filled in priority order):
      // 1 strawberry (for Express 2-1=1), 2 carrots (Daily), 2 pumpkins (Boom), 2 corn (High) = 8 total.
      expect(
        controller.state.market.stallCrates,
        equals(const <ProductId>[
          ProductId.strawberry,
          ProductId.strawberry,
          ProductId.carrot,
          ProductId.carrot,
          ProductId.pumpkin,
          ProductId.pumpkin,
          ProductId.corn,
          ProductId.corn,
        ]),
      );
      // 1 strawberry & 3 steady tomatoes stay safely in the Barn
      expect(controller.state.barnStock[ProductId.strawberry], equals(1));
      expect(controller.state.barnStock[ProductId.tomato], equals(3));
      expect(controller.state.barnStock.containsKey(ProductId.carrot), isFalse);
      expect(controller.state.barnStock.containsKey(ProductId.pumpkin), isFalse);
      expect(controller.state.barnStock.containsKey(ProductId.corn), isFalse);
    });
  });

  group('CozySoundService procedural UI & pitch-variant SFX', () {
    void expectValidRiffWav(Uint8List bytes) {
      expect(bytes.length, greaterThan(44));
      expect(String.fromCharCodes(bytes.sublist(0, 4)), equals('RIFF'));
      expect(String.fromCharCodes(bytes.sublist(8, 12)), equals('WAVE'));
    }

    test('synthesizes 3 distinct pitch variants for repetitive farm SFX', () {
      final sound = CozySoundService(silentPlatformOutput: true);
      for (final type in const <SimEventType>[
        SimEventType.dig,
        SimEventType.plant,
        SimEventType.water,
        SimEventType.harvest,
        SimEventType.coinsEarned,
      ]) {
        final variants = sound.sfxVariantsForTest(type);
        expect(variants.length, equals(3));
        for (final v in variants) {
          expectValidRiffWav(v);
        }
        expect(variants[0], isNot(equals(variants[1])));
        expect(variants[1], isNot(equals(variants[2])));
      }
    });

    test('synthesizes UI tap, ascending queue ticks, gentle error, crate stock & modal chimes', () {
      final sound = CozySoundService(silentPlatformOutput: true);
      expectValidRiffWav(sound.uiTapWavForTest());
      expectValidRiffWav(sound.gentleErrorWavForTest());
      expectValidRiffWav(sound.crateStockWavForTest());

      final tick1 = sound.queueTickWavForTest(1);
      final tick4 = sound.queueTickWavForTest(4);
      expectValidRiffWav(tick1);
      expectValidRiffWav(tick4);
      expect(tick1, isNot(equals(tick4)));

      final open = sound.modalChimeWavForTest(opening: true);
      final close = sound.modalChimeWavForTest(opening: false);
      expectValidRiffWav(open);
      expectValidRiffWav(close);
      expect(open, isNot(equals(close)));
    });
  });
}
