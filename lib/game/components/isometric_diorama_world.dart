import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/painting.dart' show TextStyle;

import '../../domain/iso/iso_projection.dart';
import '../../domain/models/catalog.dart';
import '../../domain/models/game_state.dart';
import '../../domain/models/grid_pos.dart';
import '../../domain/models/solville_toast.dart';
import '../../domain/models/tile_state.dart';
import '../../domain/simulation/farm_simulation_engine.dart';
import '../../ui/view_models/solville_controller.dart';
import '../painters/atmosphere_painter.dart';
import '../painters/canvas_draw_helpers.dart';
import '../painters/characters_and_fx_painter.dart';
import '../painters/iso_prism_painter.dart';
import '../painters/landmarks_and_structures_painter.dart';
import '../painters/painterly_cache.dart';
import '../solville_game.dart';

/// Depth-sorted Painter's-algorithm renderer for the entire 2.5D Solville island.
///
/// Optimized for zero closure/list allocations per frame by traversing isometric
/// diagonals directly, blitting cached 2× painterly terrain tiles, and
/// interleaving dynamic entities, elastic pop animations, and atmospheric lighting.
class IsometricDioramaWorldComponent extends Component
    with HasGameReference<SolvilleGame> {
  IsometricDioramaWorldComponent({
    required this.controller,
    required this.iso,
    AtmospherePainter? atmospherePainter,
  }) : _atmospherePainter = atmospherePainter ?? AtmospherePainter() {
    _painterlyCache = PainterlyCache(iso);
    _prismPainter = IsoPrismPainter(iso, cache: _painterlyCache);
    _structuresPainter = LandmarksAndStructuresPainter(iso);
    _fxPainter = CharactersAndFxPainter(iso);
  }

  final SolvilleController controller;
  final IsoProjection iso;
  final AtmospherePainter _atmospherePainter;

  late final PainterlyCache _painterlyCache;
  late final IsoPrismPainter _prismPainter;
  late final LandmarksAndStructuresPainter _structuresPainter;
  late final CharactersAndFxPainter _fxPainter;

  final math.Random _rng = math.Random();
  final List<FloatingVfx> _vfx = <FloatingVfx>[];
  final Map<GridPos, List<({int step, ActionKind kind})>> _queueStepsByPos =
      <GridPos, List<({int step, ActionKind kind})>>{};
  final List<List<({int step, ActionKind kind})>> _queueStepListPool =
      <List<({int step, ActionKind kind})>>[];
  final Map<GridPos, double> _tilePopTimes = <GridPos, double>{};
  final List<GridPos> _expiredPops = <GridPos>[];
  final List<bool> _villagersDrawn = List<bool>.filled(5, false);
  bool _farmerDrawn = false;
  final Paint _ghostBadgePaint = Paint();
  final Paint _ghostBorderPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8;
  final Path _ghostTilePath = Path();
  final Paint _ghostTileFillPaint = Paint();
  final Paint _ghostTileStrokePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8
    ..strokeJoin = StrokeJoin.round;
  final Paint _ghostPillShadowPaint = Paint()..color = const Color(0x33261412);
  final Paint _ghostPillFillPaint = Paint();
  final Paint _ghostPillBorderPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4;
  final Paint _sweepAuraPaint = Paint();
  final Paint _sweepAuraStrokePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round;
  final Paint _smartBadgeShadowPaint = Paint()..color = const Color(0x28261412);
  final Paint _smartBadgeFillPaint = Paint()..color = const Color(0xDCFFFDF6);
  final Paint _smartBadgeBorderPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6;
  Shader? _sweepAuraShader;

  List<GridPos> _cachedGridPos = const <GridPos>[];
  int _cachedGridSize = -1;
  double _stepDustCooldown = 0.0;
  double _farmerJoyTimer = 0.0;

  Picture? _staticTerrainPicture;
  int _staticTerrainGridSize = -1;
  int _staticTerrainDayBucket = -1;
  int _staticTerrainTileHash = -1;

  static const double _popDuration = 0.34;

  late final List<StrollingVillager> _villagers = <StrollingVillager>[
    StrollingVillager(
      name: 'Baker Mateo',
      variant: 0,
      gx: 1.5,
      speed: 0.42,
      tunicColor: const Color(0xFF26A69A),
      hairColor: const Color(0xFF4E342E),
    ),
    StrollingVillager(
      name: 'Chef Clara',
      variant: 1,
      gx: 8.2,
      speed: -0.38,
      tunicColor: const Color(0xFFAB47BC),
      hairColor: const Color(0xFFFFB300),
    ),
    StrollingVillager(
      name: 'Florist Mina',
      variant: 2,
      gx: 4.5,
      speed: 0.35,
      tunicColor: const Color(0xFFEC407A),
      hairColor: const Color(0xFF3E2723),
    ),
    StrollingVillager(
      name: 'Grandpa Leo',
      variant: 3,
      gx: 9.4,
      speed: -0.30,
      tunicColor: const Color(0xFF8D6E63),
      hairColor: const Color(0xFFECEFF1),
    ),
    StrollingVillager(
      name: 'Mayor Sunny',
      variant: 4,
      gx: 2.8,
      speed: 0.45,
      tunicColor: const Color(0xFFFFA726),
      hairColor: const Color(0xFF5D4037),
    ),
  ];

  double _animTime = 0.0;
  double get animTime => _animTime;

  void _disposeStaticTerrainPicture() {
    _staticTerrainPicture?.dispose();
    _staticTerrainPicture = null;
  }

  @override
  void onRemove() {
    _disposeStaticTerrainPicture();
    _prismPainter.dispose();
    _painterlyCache.dispose();
    super.onRemove();
  }

  void spawnTapRipple(
    GridPos pos, {
    required bool isValid,
    bool isEmerald = false,
  }) {
    _fxPainter.spawnTapRipple(
      _vfx,
      pos,
      isValid: isValid,
      isEmerald: isEmerald,
    );
  }

  void handleSimEvent(SimEvent event) {
    final state = controller.state;
    final farmerWorld = iso.gridToWorld(state.farmer.x, state.farmer.y);
    final mid = (state.gridSize - 1) * 0.5;
    final centerWorld = iso.gridToWorld(mid, mid);
    _fxPainter.spawnForSimEvent(
      _vfx,
      event,
      _rng,
      farmerWorldPos: Offset(farmerWorld.x, farmerWorld.y),
      islandCenterWorldPos: Offset(centerWorld.x, centerWorld.y),
    );
    if (event.type == SimEventType.harvest ||
        event.type == SimEventType.goldenHarvest ||
        event.type == SimEventType.landmarkDiscovered ||
        event.type == SimEventType.questCompleted ||
        event.type == SimEventType.trophyUnlocked ||
        event.type == SimEventType.weedTreasure) {
      _farmerJoyTimer = 0.42;
    }
    if (event.tile != null &&
        (event.type == SimEventType.dig ||
            event.type == SimEventType.plant ||
            event.type == SimEventType.water ||
            event.type == SimEventType.compost ||
            event.type == SimEventType.harvest ||
            event.type == SimEventType.goldenHarvest)) {
      _tilePopTimes[event.tile!] = _popDuration;
    }

    if ((event.type == SimEventType.coinsEarned ||
            event.type == SimEventType.expressOrderFulfilled) &&
        event.tile == FarmSimulationEngine.marketStallPos) {
      final stallX = FarmSimulationEngine.marketStallPos.x.toDouble();
      StrollingVillager? closest;
      var bestDist = double.infinity;
      final activeCount = controller.state.market.isRushActive ? 5 : 3;
      for (var i = 0; i < activeCount; i++) {
        final v = _villagers[i];
        final d = (v.gx - stallX).abs();
        if (d < bestDist) {
          bestDist = d;
          closest = v;
        }
      }
      if (closest != null) {
        closest.heartTimer = 3.0;
        closest.pauseTimer = math.max(closest.pauseTimer, 2.0);
        if (event.toast?.kind == SolvilleToastKind.soldCrate &&
            event.toast?.product != null) {
          closest.purchaseBubbleText =
              '💛 ${SolvilleCatalog.productEmoji(event.toast!.product!)} +${event.amount}☀️';
        } else {
          closest.purchaseBubbleText = null;
        }
      }
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (controller.isPaused) return;
    _animTime += dt;

    final state = controller.state;
    final maxGx = (state.gridSize - 1).toDouble();
    final market = state.market;
    final hasStallGoods = market.stallCrates.isNotEmpty;
    final activeCount = market.isRushActive ? 5 : 3;
    final speedMult = market.isRushActive ? 1.15 : 1.0;

    for (var i = 0; i < activeCount; i++) {
      final v = _villagers[i];
      if (v.heartTimer > 0) {
        v.heartTimer = math.max(0.0, v.heartTimer - dt);
        if (v.heartTimer == 0.0) {
          v.purchaseBubbleText = null;
        }
      }
      if (v.pauseTimer > 0) {
        v.pauseTimer -= dt;
        continue;
      }
      final prevGx = v.gx;
      v.gx += v.speed * speedMult * dt;
      final stallX = FarmSimulationEngine.marketStallPos.x.toDouble();
      if (hasStallGoods &&
          (prevGx - stallX).sign != (v.gx - stallX).sign &&
          (v.gx - stallX).abs() < 0.6) {
        v.pauseTimer = market.isRushActive ? 1.8 : 2.6;
      }
      if (v.gx > maxGx) {
        v.gx = maxGx;
        v.speed = -v.speed.abs();
      } else if (v.gx < 0.2) {
        v.gx = 0.2;
        v.speed = v.speed.abs();
      }
    }

    // Subtle footstep meadow dust puffs behind Sol while walking
    if (state.farmer.activePath.isNotEmpty) {
      _stepDustCooldown -= dt;
      if (_stepDustCooldown <= 0.0) {
        _stepDustCooldown = 0.18;
        final fw = iso.gridToWorld(state.farmer.x, state.farmer.y);
        _fxPainter.spawnFootstepDust(_vfx, fw.x, fw.y, _rng);
      }
    } else {
      _stepDustCooldown = 0.0;
    }

    // Elastic tile pop-bounce decay
    if (_tilePopTimes.isNotEmpty) {
      _expiredPops.clear();
      _tilePopTimes.updateAll((pos, rem) {
        final next = rem - dt;
        if (next <= 0.0) _expiredPops.add(pos);
        return next;
      });
      for (var i = 0; i < _expiredPops.length; i++) {
        _tilePopTimes.remove(_expiredPops[i]);
      }
    }

    if (_farmerJoyTimer > 0.0) {
      _farmerJoyTimer = math.max(0.0, _farmerJoyTimer - dt);
    }

    // Update particle physics (gravity, drag, spin)
    for (var i = _vfx.length - 1; i >= 0; i--) {
      final p = _vfx[i];
      p.life -= dt;
      if (p.life <= 0) {
        _vfx.removeAt(i);
      } else {
        p.vy += p.ay * dt;
        p.x += p.vx * dt;
        p.y += p.vy * dt;
        p.angle += p.angularVelocity * dt;
      }
    }
    if (_vfx.length > 140) {
      _vfx.removeRange(0, _vfx.length - 140);
    }
  }

  @override
  void render(Canvas canvas) {
    final state = controller.state;
    final size = state.gridSize;
    if (_cachedGridSize != size) {
      _cachedGridSize = size;
      _cachedGridPos = List<GridPos>.generate(
        size * size,
        (i) => GridPos(i % size, i ~/ size),
        growable: false,
      );
    }
    final tiles = state.tiles;
    final hovered = controller.hoveredTile;
    final totalBarn = state.totalBarnCrates;
    final booms = state.market.boomProducts;

    final rawVisible = game.camera.visibleWorldRect;
    final hasValidViewport =
        !rawVisible.isEmpty && rawVisible.width > 0 && rawVisible.height > 0;
    final halfTileW = iso.tileWidth * 0.5;
    final halfTileH = iso.tileHeight * 0.5;

    // Asymmetric generous frustum margins:
    // - Bottom extends +240 because tall buildings/trees/badges project upward
    // - Top extends -140 because sculpted cliffs & floating pebbles hang downward
    final Rect visibleRect = hasValidViewport
        ? Rect.fromLTRB(
            rawVisible.left - 180.0,
            rawVisible.top - 140.0,
            rawVisible.right + 180.0,
            rawVisible.bottom + 240.0,
          )
        : Rect.fromLTRB(
            -size * halfTileW - 240.0,
            -240.0,
            size * halfTileW + 240.0,
            (size * 2) * halfTileH + 240.0,
          );
    final minVisX = visibleRect.left;
    final maxVisX = visibleRect.right;
    final minVisY = visibleRect.top;
    final maxVisY = visibleRect.bottom;
    final double? minScreenWorldX = hasValidViewport
        ? rawVisible.left + 8.0
        : null;
    final double? maxScreenWorldX = hasValidViewport
        ? rawVisible.right - 8.0
        : null;

    // Pass 0: Multi-layer parallax cumulus clouds behind floating island
    _atmospherePainter.drawParallaxClouds(
      canvas,
      iso,
      size,
      state.dayProgress,
      state.weather,
      _animTime,
    );

    // Pass 0.5 + Pass 1: Cached static terrain ui.Picture (drop shadow,
    // sculpted cliff faces, and all static non-water tile tops)
    final dayBucket = (state.dayProgress * 40.0).round();
    final tileHash = _computeTerrainSignatureHash(tiles, size, dayBucket);
    if (_staticTerrainPicture == null ||
        _staticTerrainGridSize != size ||
        _staticTerrainDayBucket != dayBucket ||
        _staticTerrainTileHash != tileHash) {
      _disposeStaticTerrainPicture();
      final recorder = PictureRecorder();
      final cullBounds = Rect.fromLTRB(
        -size * halfTileW - 200.0,
        -120.0,
        size * halfTileW + 200.0,
        (size * 2) * halfTileH + 360.0,
      );
      final recCanvas = Canvas(recorder, cullBounds);
      _prismPainter.drawStaticIslandTerrain(
        recCanvas,
        gridSize: size,
        tiles: tiles,
        gridPositions: _cachedGridPos,
        dayProgress: state.dayProgress,
      );
      _staticTerrainPicture = recorder.endRecording();
      _staticTerrainGridSize = size;
      _staticTerrainDayBucket = dayBucket;
      _staticTerrainTileHash = tileHash;
    }
    canvas.drawPicture(_staticTerrainPicture!);

    final previewRadius = hovered != null
        ? _prismPainter.sprinklerPreviewRadius(state)
        : 0;
    final maxSum = (size - 1) * 2;
    final sumStart = math.max(0, (minVisY / halfTileH).floor());
    final sumEnd = math.min(maxSum, (maxVisY / halfTileH).ceil());
    final inspected = controller.inspectedTile;
    final hoverValid = hovered != null && state.inBounds(hovered)
        ? _isPlacementValid(state, hovered, state.tileAt(hovered))
        : true;

    // Pass 1.1: Dynamic terrain overlays (oasis water/caustics, cliff
    // waterfall, soil/foliage glints, popping tiles, sprinkler & hover rings)
    _prismPainter.drawDynamicTerrainOverlays(
      canvas,
      state: state,
      gridPositions: _cachedGridPos,
      sumStart: sumStart,
      sumEnd: sumEnd,
      minVisX: minVisX,
      maxVisX: maxVisX,
      animTime: _animTime,
      hovered: hovered,
      inspected: inspected,
      hoverValid: hoverValid,
      previewRadius: previewRadius,
      tilePopTimes: _tilePopTimes,
      popDuration: _popDuration,
    );

    // Pass 1.2: Soft drifting cloud shadows sweeping across sunlit island
    _atmospherePainter.drawCloudShadows(
      canvas,
      iso,
      size,
      state.dayProgress,
      state.weather,
      _animTime,
    );

    // Pass 1.5: Glowing A* stepping-stone route dots on ground
    _fxPainter.drawActivePathDots(canvas, state.farmer, _animTime);

    // Pass 2: Depth-sorted 2.5D entities in diagonal order
    final activeVillagerCount = state.market.isRushActive ? 5 : 3;
    _villagersDrawn.fillRange(0, activeVillagerCount, false);
    final farmer = state.farmer;
    final farmerDepth = farmer.x + farmer.y + 0.08;
    _farmerDrawn = false;
    final sunPassActive = controller.isSunPassActive;

    for (var sum = 0; sum <= maxSum; sum++) {
      _drawDynamicInBand(
        canvas,
        state: state,
        booms: booms,
        activeVillagerCount: activeVillagerCount,
        farmerDepth: farmerDepth,
        maxBandDepth: sum.toDouble() - 0.0001,
        minVisX: minVisX,
        maxVisX: maxVisX,
        minVisY: minVisY,
        maxVisY: maxVisY,
      );

      if (sum >= sumStart && sum <= sumEnd) {
        final minXBound = math.max(0, sum - (size - 1));
        final maxXBound = math.min(size - 1, sum);
        final xStart = math.max(
          minXBound,
          ((minVisX / halfTileW + sum) * 0.5).floor(),
        );
        final xEnd = math.min(
          maxXBound,
          ((maxVisX / halfTileW + sum) * 0.5).ceil(),
        );
        for (var x = xStart; x <= xEnd; x++) {
          final y = sum - x;
          final tile = tiles[y * size + x];
          if (y == 0 ||
              tile.structure != StructureType.none ||
              tile.landmark != LandmarkKind.none ||
              tile.crop != null ||
              tile.droppedCrate != null) {
            final pos = _cachedGridPos[y * size + x];
            final showMeters = pos == hovered || pos == inspected;
            final popRem = _tilePopTimes[pos];
            final popScale = popRem != null
                ? 1.0 + math.sin((popRem / _popDuration) * math.pi) * 0.22
                : 1.0;

            _structuresPainter.drawTileContents(
              canvas,
              pos: pos,
              tile: tile,
              market: state.market,
              totalBarnCrates: totalBarn,
              dayProgress: state.dayProgress,
              animTime: _animTime,
              weather: state.weather,
              isSunPassActive: sunPassActive,
              showDetailedMeters: showMeters,
              popScale: popScale,
              minScreenWorldX: minScreenWorldX,
              maxScreenWorldX: maxScreenWorldX,
              homesteadLabel: controller.landmarkHomesteadLabel,
              refillLabel: controller.landmarkRefillLabel,
              barnLabel: controller.landmarkBarnLabel,
            );
          }
        }
      }

      _drawDynamicInBand(
        canvas,
        state: state,
        booms: booms,
        activeVillagerCount: activeVillagerCount,
        farmerDepth: farmerDepth,
        maxBandDepth: sum + 0.9999,
        minVisX: minVisX,
        maxVisX: maxVisX,
        minVisY: minVisY,
        maxVisY: maxVisY,
        minScreenWorldX: minScreenWorldX,
        maxScreenWorldX: maxScreenWorldX,
      );
    }

    _drawDynamicInBand(
      canvas,
      state: state,
      booms: booms,
      activeVillagerCount: activeVillagerCount,
      farmerDepth: farmerDepth,
      maxBandDepth: double.infinity,
      minVisX: minVisX,
      maxVisX: maxVisX,
      minVisY: minVisY,
      maxVisY: maxVisY,
      minScreenWorldX: minScreenWorldX,
      maxScreenWorldX: maxScreenWorldX,
    );

    // Pass 2.5: Additive warm lantern, window & hearth light pools at dusk
    _atmospherePainter.drawDuskLightPools(
      canvas,
      iso,
      state,
      _animTime,
      visibleRect: visibleRect,
    );

    // Pass 3: Action Queue numbered badges with crisp vector action icons
    if (state.actionQueue.isNotEmpty) {
      for (final list in _queueStepsByPos.values) {
        list.clear();
        _queueStepListPool.add(list);
      }
      _queueStepsByPos.clear();
      for (var i = 0; i < state.actionQueue.length; i++) {
        final action = state.actionQueue[i];
        var stepList = _queueStepsByPos[action.target];
        if (stepList == null) {
          stepList = _queueStepListPool.isNotEmpty
              ? _queueStepListPool.removeLast()
              : <({int step, ActionKind kind})>[];
          _queueStepsByPos[action.target] = stepList;
        }
        stepList.add((step: i + 1, kind: action.kind));
      }
      for (final entry in _queueStepsByPos.entries) {
        final worldPos = iso.tileCenterToWorld(entry.key);
        if (worldPos.x < minVisX ||
            worldPos.x > maxVisX ||
            worldPos.y < minVisY ||
            worldPos.y > maxVisY) {
          continue;
        }
        _structuresPainter.drawQueueMarkers(
          canvas,
          entry.key,
          entry.value,
          _animTime,
        );
      }
    }

    // Pass 3.2: Pure on-canvas Bee Synergy links & quick Untill badge
    final inspectTarget = hovered ?? inspected;
    if (inspectTarget != null && state.inBounds(inspectTarget)) {
      final t = state.tileAt(inspectTarget);
      if (t.structure == StructureType.beehive) {
        _structuresPainter.drawBeeSynergyLinks(
          canvas,
          state,
          inspectTarget,
          controller.beeFlowerBonusAt(inspectTarget),
          _animTime,
        );
      }
    }
    if (inspected != null && state.inBounds(inspected)) {
      final inspectedTile = state.tileAt(inspected);
      if (inspectedTile.canQuickUntill || inspectedTile.structure.isRemovable) {
        _structuresPainter.drawInspectedActionPill(
          canvas,
          inspected,
          _animTime,
        );
      }
    }

    // Pass 3.4: Zero-text 3-Step Visual Onboarding Spotlight & Contextual Guidance
    if (state.onboardingStep < 3) {
      _drawOnboardingCue(
        canvas,
        state,
        minScreenWorldX: minScreenWorldX,
        maxScreenWorldX: maxScreenWorldX,
      );
    } else {
      _drawContextualGuidanceCue(
        canvas,
        state,
        minScreenWorldX: minScreenWorldX,
        maxScreenWorldX: maxScreenWorldX,
      );
    }

    // Pass 3.5: Sweep brush aura, Smart-mode hover badge & Ghost preview
    if (hovered != null && state.inBounds(hovered)) {
      if (controller.paintSweepMode) {
        _drawSweepBrushAura(canvas, hovered);
      }
      if (state.activeTool == ToolMode.smart) {
        _drawSmartHoverBadge(
          canvas,
          state,
          hovered,
          sunPassActive: sunPassActive,
          hasQueueMarker:
              state.actionQueue.isNotEmpty &&
              _queueStepsByPos.containsKey(hovered),
          minScreenWorldX: minScreenWorldX,
          maxScreenWorldX: maxScreenWorldX,
        );
      } else if (state.activeTool == ToolMode.seed ||
          state.activeTool == ToolMode.build) {
        _drawGhostPreview(canvas, state, hovered);
      }
    }

    // Pass 4: Butterflies / blossom petals / twilight fireflies / rain & VFX
    _fxPainter.drawAmbientButterfliesFirefliesAndRain(
      canvas,
      gridSize: size,
      weather: state.weather,
      dayProgress: state.dayProgress,
      animTime: _animTime,
    );
    _fxPainter.drawFloatingVfx(
      canvas,
      _vfx,
      minScreenWorldX: minScreenWorldX,
      maxScreenWorldX: maxScreenWorldX,
    );
  }

  int _computeTerrainSignatureHash(
    List<TileState> tiles,
    int gridSize,
    int dayBucket,
  ) {
    var hash = ((gridSize * 1000003) ^ dayBucket) & 0x3FFFFFFF;
    for (var i = 0; i < tiles.length; i++) {
      final t = tiles[i];
      final moistureBucket = t.ground == GroundType.soil
          ? (t.moisture.clamp(0.0, 1.0) * 4.0).round()
          : 0;
      final bits =
          t.ground.index |
          (moistureBucket << 3) |
          (t.fertilized ? 64 : 0) |
          (t.landmark == LandmarkKind.oasisFountain ? 128 : 0) |
          (t.structure == StructureType.none ? 256 : 0);
      hash = ((hash * 31) ^ bits) & 0x3FFFFFFF;
    }
    return hash;
  }

  void _drawDynamicInBand(
    Canvas canvas, {
    required GameState state,
    required List<ProductId> booms,
    required int activeVillagerCount,
    required double farmerDepth,
    required double maxBandDepth,
    required double minVisX,
    required double maxVisX,
    required double minVisY,
    required double maxVisY,
    double? minScreenWorldX,
    double? maxScreenWorldX,
  }) {
    while (true) {
      var bestId = -1;
      var bestDepth = double.infinity;
      for (var i = 0; i < activeVillagerCount; i++) {
        if (_villagersDrawn[i]) continue;
        final d = _villagers[i].gx + 0.05;
        if (d <= maxBandDepth && d < bestDepth) {
          bestDepth = d;
          bestId = i;
        }
      }
      if (!_farmerDrawn &&
          farmerDepth <= maxBandDepth &&
          farmerDepth < bestDepth) {
        bestDepth = farmerDepth;
        bestId = 99;
      }
      if (bestId == -1) break;
      if (bestId == 99) {
        _farmerDrawn = true;
        final fw = iso.gridToWorld(state.farmer.x, state.farmer.y);
        if (fw.x >= minVisX &&
            fw.x <= maxVisX &&
            fw.y >= minVisY &&
            fw.y <= maxVisY) {
          _fxPainter.drawFarmer(
            canvas,
            state.farmer,
            _animTime,
            dayProgress: state.dayProgress,
            joyTimer: _farmerJoyTimer,
          );
        }
      } else {
        _villagersDrawn[bestId] = true;
        final villager = _villagers[bestId];
        final vw = iso.gridToWorld(villager.gx, 0.0);
        if (vw.x >= minVisX &&
            vw.x <= maxVisX &&
            vw.y >= minVisY &&
            vw.y <= maxVisY) {
          final boomHighlight =
              booms.isNotEmpty ? booms[bestId % booms.length] : null;
          _fxPainter.drawVillager(
            canvas,
            villager,
            boomHighlight,
            _animTime,
            dayProgress: state.dayProgress,
            minScreenWorldX: minScreenWorldX,
            maxScreenWorldX: maxScreenWorldX,
          );
        }
      }
    }
  }

  void _drawOnboardingCue(
    Canvas canvas,
    GameState state, {
    double? minScreenWorldX,
    double? maxScreenWorldX,
  }) {
    if (state.onboardingStep == 0) {
      GridPos target = const GridPos(4, 3);
      for (var y = 1; y < state.gridSize; y++) {
        for (var x = 0; x < state.gridSize; x++) {
          final p = GridPos(x, y);
          final c = state.tileAt(p).crop;
          if (c != null && c.isRipe) {
            target = p;
            x = state.gridSize;
            y = state.gridSize;
          }
        }
      }
      _fxPainter.drawOnboardingSpotlight(
        canvas,
        target,
        controller.spotlightHarvestLabel,
        _animTime,
        minScreenWorldX: minScreenWorldX,
        maxScreenWorldX: maxScreenWorldX,
      );
    } else if (state.onboardingStep == 1) {
      _fxPainter.drawOnboardingSpotlight(
        canvas,
        FarmSimulationEngine.marketStallPos,
        controller.spotlightSellLabel,
        _animTime,
        minScreenWorldX: minScreenWorldX,
        maxScreenWorldX: maxScreenWorldX,
      );
    } else if (state.onboardingStep == 2) {
      GridPos? target;
      for (final action in state.actionQueue) {
        if (action.kind == ActionKind.dig ||
            action.kind == ActionKind.plant ||
            action.kind == ActionKind.water) {
          target = action.target;
          break;
        }
      }
      if (target == null) {
        const starterWeeds = GridPos(5, 4);
        if (state.inBounds(starterWeeds)) {
          final starterTile = state.tileAt(starterWeeds);
          if (starterTile.structure == StructureType.none &&
              starterTile.landmark == LandmarkKind.none &&
              starterTile.crop == null &&
              (starterTile.ground == GroundType.weeds ||
                  starterTile.ground == GroundType.soil)) {
            target = starterWeeds;
          }
        }
      }
      if (target == null) {
        for (var y = 1; y < state.gridSize; y++) {
          for (var x = 0; x < state.gridSize; x++) {
            final p = GridPos(x, y);
            final t = state.tileAt(p);
            if (t.structure == StructureType.none &&
                t.crop == null &&
                (t.ground == GroundType.weeds ||
                    t.ground == GroundType.soil)) {
              target = p;
              x = state.gridSize;
              y = state.gridSize;
            }
          }
        }
      }
      final resolvedTarget = target ?? const GridPos(6, 3);
      final t = state.tileAt(resolvedTarget);
      final hasDigQueued = state.actionQueue.any(
        (a) => a.target == resolvedTarget && a.kind == ActionKind.dig,
      );
      final hasPlantQueued = state.actionQueue.any(
        (a) => a.target == resolvedTarget && a.kind == ActionKind.plant,
      );
      final String stepLabel;
      if (t.ground != GroundType.soil && !hasDigQueued) {
        stepLabel = controller.spotlightStepDigLabel;
      } else if (t.crop == null && !hasPlantQueued) {
        stepLabel = controller.spotlightStepPlantLabel;
      } else {
        stepLabel = controller.spotlightStepWaterLabel;
      }
      _fxPainter.drawOnboardingSpotlight(
        canvas,
        resolvedTarget,
        stepLabel,
        _animTime,
        minScreenWorldX: minScreenWorldX,
        maxScreenWorldX: maxScreenWorldX,
      );
    }
  }

  void _drawContextualGuidanceCue(
    Canvas canvas,
    GameState state, {
    double? minScreenWorldX,
    double? maxScreenWorldX,
  }) {
    if (state.farmer.carriedCrates.length >= state.maxCarryCrates &&
        !state.actionQueue.any(
          (a) =>
              a.kind == ActionKind.sellAtStall ||
              a.kind == ActionKind.storeInBarn,
        )) {
      _fxPainter.drawOnboardingSpotlight(
        canvas,
        FarmSimulationEngine.marketStallPos,
        controller.spotlightSellLabel,
        _animTime,
        minScreenWorldX: minScreenWorldX,
        maxScreenWorldX: maxScreenWorldX,
      );
      return;
    }

    if (state.farmer.waterCharges <= 0 &&
        !state.actionQueue.any((a) => a.kind == ActionKind.refillWater)) {
      _fxPainter.drawOnboardingSpotlight(
        canvas,
        FarmSimulationEngine.wellPos,
        controller.landmarkRefillLabel,
        _animTime,
        minScreenWorldX: minScreenWorldX,
        maxScreenWorldX: maxScreenWorldX,
      );
      return;
    }

    if (state.claimedQuestsCount < 3 &&
        state.farmer.waterCharges > 0 &&
        !state.actionQueue.any((a) => a.kind == ActionKind.water)) {
      for (var y = 1; y < state.gridSize; y++) {
        for (var x = 0; x < state.gridSize; x++) {
          final p = GridPos(x, y);
          if (state.tileAt(p).isThirstyPlot) {
            _fxPainter.drawOnboardingSpotlight(
              canvas,
              p,
              controller.spotlightStepWaterLabel,
              _animTime,
              minScreenWorldX: minScreenWorldX,
              maxScreenWorldX: maxScreenWorldX,
            );
            return;
          }
        }
      }
    }
  }

  static const TextStyle _smartEmojiStyle = TextStyle(fontSize: 15.0);
  static const TextStyle _ghostEmojiStyle = TextStyle(fontSize: 18);
  static const TextStyle _ghostCostTextStyle = TextStyle(
    color: Color(0xFFFFFFFF),
    fontSize: 10.5,
    fontWeight: FontWeight.w900,
  );

  ({String? emoji, int cost, bool affordable, bool tileValid}) _placementInfo(
    GameState state,
    GridPos pos,
    TileState tile,
  ) {
    switch (state.activeTool) {
      case ToolMode.seed:
        final crop = SolvilleCatalog.crops[state.selectedSeed];
        final isFreeTrial =
            !state.unlockedSeeds.contains(state.selectedSeed) &&
            (state.trialSeeds[state.selectedSeed] ?? 0) > 0;
        final cost = isFreeTrial ? 0 : (crop?.seedCost ?? 0);
        final affordable = crop == null || isFreeTrial || state.coins >= cost;
        final tileValid =
            pos.y > 0 &&
            tile.crop == null &&
            tile.structure == StructureType.none &&
            tile.landmark == LandmarkKind.none;
        return (
          emoji: crop?.emoji,
          cost: cost,
          affordable: affordable,
          tileValid: tileValid,
        );
      case ToolMode.build:
        final def = SolvilleCatalog.buildItems[state.selectedBuildItem];
        final cost = def?.cost ?? 0;
        final affordable = def == null || state.coins >= cost;
        final tileValid =
            pos.y > 0 &&
            (tile.ground == GroundType.grass ||
                tile.ground == GroundType.stonePath) &&
            tile.structure == StructureType.none &&
            tile.landmark == LandmarkKind.none &&
            tile.crop == null;
        return (
          emoji: def?.emoji,
          cost: cost,
          affordable: affordable,
          tileValid: tileValid,
        );
      default:
        return (emoji: null, cost: 0, affordable: true, tileValid: true);
    }
  }

  bool _isPlacementValid(GameState state, GridPos pos, TileState tile) {
    final info = _placementInfo(state, pos, tile);
    return info.tileValid && info.affordable;
  }

  bool _canLoadKettleForHover(GameState state, TileState tile) {
    final carried = state.farmer.carriedCrates;
    if (carried.isEmpty) return false;
    final req = tile.kettleRecipe.requiredIngredients;
    if (req.isEmpty) {
      for (var i = 0; i < carried.length; i++) {
        if (carried[i].canMakePreserves) return true;
      }
      return false;
    }
    var hasCarriedIngredient = false;
    for (var i = 0; i < carried.length; i++) {
      if (req.contains(carried[i])) {
        hasCarriedIngredient = true;
        break;
      }
    }
    if (!hasCarriedIngredient) return false;
    for (var r = 0; r < req.length; r++) {
      final ingredient = req[r];
      var count = state.barnStock[ingredient] ?? 0;
      for (var i = 0; i < carried.length; i++) {
        if (carried[i] == ingredient) count++;
      }
      if (count < 1) return false;
    }
    return true;
  }

  ActionKind? _resolveSmartHoverAction(
    GameState state,
    GridPos pos,
    TileState tile, {
    required bool sunPassActive,
  }) {
    if (pos.y == 0 && tile.structure != StructureType.marketStall) {
      return null;
    }
    if (tile.structure.requiresSunPass &&
        !sunPassActive &&
        !tile.isReadyToHarvest) {
      return null;
    }
    if (tile.structure == StructureType.well) {
      return ActionKind.refillWater;
    }
    if (tile.landmark != LandmarkKind.none && !tile.landmarkClaimed) {
      return ActionKind.claimLandmark;
    }
    if (tile.landmark == LandmarkKind.oasisFountain && tile.landmarkClaimed) {
      return ActionKind.refillWater;
    }
    if (tile.structure == StructureType.marketStall) {
      return ActionKind.sellAtStall;
    }
    if (tile.structure == StructureType.barn) {
      return ActionKind.storeInBarn;
    }
    if (tile.structure == StructureType.farmhouse) {
      return null;
    }

    bool hasQueuedKind(ActionKind kind) {
      final q = state.actionQueue;
      for (var i = 0; i < q.length; i++) {
        final a = q[i];
        if (a.target == pos && a.kind == kind) return true;
      }
      return false;
    }

    if (tile.droppedCrate != null && !hasQueuedKind(ActionKind.pickupCrate)) {
      return ActionKind.pickupCrate;
    }
    if (tile.structure == StructureType.lemonTree) {
      return tile.producerCrates > 0 && !hasQueuedKind(ActionKind.harvest)
          ? ActionKind.harvest
          : null;
    }
    if (tile.structure == StructureType.artisanPress) {
      if (tile.producerCrates > 0 && !hasQueuedKind(ActionKind.harvest)) {
        return ActionKind.harvest;
      }
      if (!tile.producerActive &&
          _canLoadKettleForHover(state, tile) &&
          !hasQueuedKind(ActionKind.loadArtisan)) {
        return ActionKind.loadArtisan;
      }
      return null;
    }
    if (tile.animal != null) {
      if (tile.animal!.readyCrates > 0 && !hasQueuedKind(ActionKind.harvest)) {
        return ActionKind.harvest;
      }
      if (tile.animal!.type != AnimalType.bee &&
          tile.animal!.feedLevel < 0.80 &&
          !hasQueuedKind(ActionKind.tendAnimal)) {
        return ActionKind.tendAnimal;
      }
      return null;
    }
    if (tile.structure != StructureType.none &&
        tile.structure != StructureType.flowerArch) {
      return null;
    }
    if (tile.crop != null) {
      if (tile.crop!.isRipe && !hasQueuedKind(ActionKind.harvest)) {
        return ActionKind.harvest;
      }
      if (tile.moisture < 0.85 && !hasQueuedKind(ActionKind.water)) {
        return ActionKind.water;
      }
      return null;
    }
    final hasQueuedDig = hasQueuedKind(ActionKind.dig);
    final hasQueuedPlant = hasQueuedKind(ActionKind.plant);
    final hasQueuedWater = hasQueuedKind(ActionKind.water);
    if ((tile.ground == GroundType.weeds || tile.ground == GroundType.grass) &&
        !hasQueuedDig) {
      return ActionKind.dig;
    }
    if ((tile.ground == GroundType.soil || hasQueuedDig) && !hasQueuedPlant) {
      return ActionKind.plant;
    }
    if ((tile.ground == GroundType.soil || hasQueuedPlant) && !hasQueuedWater) {
      return ActionKind.water;
    }
    return null;
  }

  void _drawSmartHoverBadge(
    Canvas canvas,
    GameState state,
    GridPos hovered, {
    required bool sunPassActive,
    required bool hasQueueMarker,
    double? minScreenWorldX,
    double? maxScreenWorldX,
  }) {
    final tile = state.tileAt(hovered);
    final action = _resolveSmartHoverAction(
      state,
      hovered,
      tile,
      sunPassActive: sunPassActive,
    );
    if (action == null) return;

    final willHaveCrates =
        state.farmer.carriedCrates.isNotEmpty ||
        state.actionQueue.any(
          (a) =>
              a.kind == ActionKind.harvest || a.kind == ActionKind.pickupCrate,
        );
    if ((action == ActionKind.sellAtStall || action == ActionKind.storeInBarn) &&
        !willHaveCrates) {
      return;
    }

    final (String emoji, Color borderColor) = switch (action) {
      ActionKind.harvest || ActionKind.pickupCrate => (
        '🌾',
        const Color(0xCCFFB300),
      ),
      ActionKind.water || ActionKind.refillWater => (
        action == ActionKind.refillWater ? '🪣' : '💧',
        const Color(0xCC29B6F6),
      ),
      ActionKind.dig => ('⛏️', const Color(0xCC8D6E63)),
      ActionKind.plant => () {
        final crop = SolvilleCatalog.crops[state.selectedSeed];
        final isFree =
            !state.unlockedSeeds.contains(state.selectedSeed) &&
            (state.trialSeeds[state.selectedSeed] ?? 0) > 0;
        final affordable = crop == null || isFree || state.coins >= crop.seedCost;
        return (
          '🌱',
          affordable ? const Color(0xCC43A047) : const Color(0xCCE53935),
        );
      }(),
      ActionKind.sellAtStall => ('🪙', const Color(0xCCFFB300)),
      ActionKind.storeInBarn => ('📦', const Color(0xCC8D6E63)),
      ActionKind.tendAnimal => ('🌾', const Color(0xCC66BB6A)),
      ActionKind.loadArtisan => ('🫙', const Color(0xCCAB47BC)),
      ActionKind.claimLandmark => ('💎', const Color(0xCC26C6DA)),
      _ => ('', const Color(0xCCFFB300)),
    };
    if (emoji.isEmpty) return;

    final center = iso.tileCenterToWorld(hovered);
    final bob = math.sin(_animTime * 3.4) * 1.8;
    var desiredX = hasQueueMarker ? center.x + 20.0 : center.x;
    if (minScreenWorldX != null && maxScreenWorldX != null) {
      final minX = minScreenWorldX + 16.0;
      final maxX = maxScreenWorldX - 16.0;
      desiredX = minX <= maxX ? desiredX.clamp(minX, maxX) : (minX + maxX) * 0.5;
    }
    final badgeCenter = Offset(desiredX, center.y - 24.0 + bob);
    canvas.drawCircle(
      badgeCenter.translate(0.0, 1.5),
      12.0,
      _smartBadgeShadowPaint,
    );
    canvas.drawCircle(badgeCenter, 12.0, _smartBadgeFillPaint);
    _smartBadgeBorderPaint.color = borderColor;
    canvas.drawCircle(badgeCenter, 12.0, _smartBadgeBorderPaint);
    CanvasDrawHelpers.drawCenteredText(
      canvas,
      emoji,
      badgeCenter,
      _smartEmojiStyle,
    );
  }

  void _drawSweepBrushAura(Canvas canvas, GridPos hovered) {
    final center = iso.tileCenterToWorld(hovered);
    final pulse = 0.65 + 0.35 * math.sin(_animTime * 5.2);
    final hw = iso.tileWidth * 0.5 * (1.12 + 0.04 * pulse);
    final hh = iso.tileHeight * 0.5 * (1.12 + 0.04 * pulse);

    _sweepAuraShader ??= Gradient.radial(
      Offset.zero,
      54.0,
      const <Color>[
        Color(0x5066BB6A),
        Color(0x28FFD54F),
        Color(0x00FFD54F),
      ],
      const <double>[0.0, 0.55, 1.0],
    );

    canvas.save();
    canvas.translate(center.x, center.y);
    _sweepAuraPaint.shader = _sweepAuraShader;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset.zero,
        width: iso.tileWidth * 1.28,
        height: iso.tileHeight * 1.48,
      ),
      _sweepAuraPaint,
    );
    _sweepAuraPaint.shader = null;
    canvas.restore();

    _ghostTilePath
      ..reset()
      ..moveTo(center.x, center.y - hh)
      ..lineTo(center.x + hw, center.y)
      ..lineTo(center.x, center.y + hh)
      ..lineTo(center.x - hw, center.y)
      ..close();

    _sweepAuraStrokePaint
      ..color = Color.fromRGBO(102, 187, 106, 0.32 * pulse)
      ..strokeWidth = 6.0;
    canvas.drawPath(_ghostTilePath, _sweepAuraStrokePaint);

    _sweepAuraStrokePaint
      ..color = Color.fromRGBO(255, 224, 130, 0.88 * pulse)
      ..strokeWidth = 2.2;
    canvas.drawPath(_ghostTilePath, _sweepAuraStrokePaint);
  }

  void _drawGhostPreview(Canvas canvas, GameState state, GridPos hovered) {
    final tile = state.tileAt(hovered);
    final info = _placementInfo(state, hovered, tile);
    final emoji = info.emoji;
    if (emoji == null) return;

    final affordable = info.affordable;
    final valid = info.tileValid && affordable;
    final cost = info.cost;
    final center = iso.tileCenterToWorld(hovered);
    final hw = iso.tileWidth * 0.5;
    final hh = iso.tileHeight * 0.5;

    // Subtle isometric tile validity tint
    _ghostTilePath
      ..reset()
      ..moveTo(center.x, center.y - hh)
      ..lineTo(center.x + hw, center.y)
      ..lineTo(center.x, center.y + hh)
      ..lineTo(center.x - hw, center.y)
      ..close();
    _ghostTileFillPaint.color = valid
        ? const Color(0x3643A047)
        : const Color(0x36E53935);
    canvas.drawPath(_ghostTilePath, _ghostTileFillPaint);
    _ghostTileStrokePaint.color = valid
        ? const Color(0xB866BB6A)
        : const Color(0xB8EF5350);
    canvas.drawPath(_ghostTilePath, _ghostTileStrokePaint);

    // Ghost icon badge
    final bob = math.sin(_animTime * 2.8) * 2.0;
    final badgeCenter = Offset(center.x, center.y - 16.0 + bob);
    _ghostBadgePaint.color = valid
        ? const Color(0xEAFFFDF6)
        : const Color(0xEAFFEBEE);
    _ghostBorderPaint.color = valid
        ? const Color(0xFF43A047)
        : const Color(0xFFE53935);
    canvas.drawCircle(badgeCenter, 14.0, _ghostBadgePaint);
    canvas.drawCircle(badgeCenter, 14.0, _ghostBorderPaint);
    CanvasDrawHelpers.drawCenteredText(
      canvas,
      emoji,
      badgeCenter,
      _ghostEmojiStyle,
    );

    // Crisp affordability cost pill (6☀️, 45☀️)
    final costLabel = '$cost☀️';
    final pillW = (costLabel.length * 7.2 + 14.0).clamp(36.0, 72.0);
    final pillCenter = Offset(center.x, badgeCenter.dy - 21.5);
    final pillRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: pillCenter, width: pillW, height: 18.0),
      const Radius.circular(9.0),
    );
    canvas.drawRRect(pillRect.shift(const Offset(0, 1.5)), _ghostPillShadowPaint);
    _ghostPillFillPaint.color = affordable
        ? const Color(0xF22E7D32)
        : const Color(0xF2E53935);
    _ghostPillBorderPaint.color = affordable
        ? const Color(0xFFA5D6A7)
        : const Color(0xFFFFCDD2);
    canvas.drawRRect(pillRect, _ghostPillFillPaint);
    canvas.drawRRect(pillRect, _ghostPillBorderPaint);
    CanvasDrawHelpers.drawCenteredText(
      canvas,
      costLabel,
      pillCenter,
      _ghostCostTextStyle,
    );
  }
}
