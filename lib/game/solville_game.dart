import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show KeyEventResult;

import '../domain/iso/iso_projection.dart';
import '../domain/models/catalog.dart';
import '../domain/models/game_state.dart';
import '../domain/models/grid_pos.dart';
import '../domain/models/tile_state.dart';
import '../domain/simulation/farm_simulation_engine.dart';
import '../ui/view_models/solville_controller.dart';
import 'components/isometric_diorama_world.dart';
import 'painters/atmosphere_painter.dart';
import 'painters/characters_and_fx_painter.dart';

/// Flame 2.5D Isometric Game hosting the Solville diorama world, responsive
/// PC/Steam + Android camera controls, Shift+Drag row painting, and atmosphere.
class SolvilleGame extends FlameGame with KeyboardEvents {
  SolvilleGame({required this.controller});

  final SolvilleController controller;
  final IsoProjection iso = const IsoProjection();

  late final IsometricDioramaWorldComponent _diorama;
  final Set<LogicalKeyboardKey> _heldKeys = <LogicalKeyboardKey>{};
  final Vector2 _scratchScreenVec = Vector2.zero();
  final Vector2 _scratchWorldVec = Vector2.zero();
  final Vector2 _scratchCamPos = Vector2.zero();

  static const double minZoom = 0.28;
  static const double maxZoom = 2.05;
  double _pinchBaseZoom = 0.92;
  double? _cameraTargetX;
  double? _cameraTargetY;
  double? _zoomTarget;
  Offset? _lastPointerScreenPos;
  Offset? _zoomAnchorScreen;
  double? _zoomAnchorWorldX;
  double? _zoomAnchorWorldY;

  double _panVelocityX = 0.0;
  double _panVelocityY = 0.0;
  double _pendingPanVx = 0.0;
  double _pendingPanVy = 0.0;
  double _dragActiveTimer = 0.0;
  double _elapsedTime = 0.0;
  double _lastDragSampleTime = -1.0;

  static const double _cameraJuiceDuration = 0.28;
  double _cameraJuiceTimer = 0.0;
  double _appliedJuiceZoomMult = 1.0;
  double _appliedJuiceOffsetY = 0.0;

  final AtmospherePainter _atmospherePainter = AtmospherePainter();
  bool _dioramaLoaded = false;

  @override
  void onRemove() {
    _atmospherePainter.dispose();
    super.onRemove();
  }

  @override
  void render(ui.Canvas canvas) {
    final state = controller.state;
    final animT = _dioramaLoaded ? _diorama.animTime : 0.0;
    _atmospherePainter.drawSkyDome(
      canvas,
      ui.Size(size.x, size.y),
      state.dayProgress,
      state.weather,
      animT,
    );
    final camPos = camera.viewfinder.position;
    _atmospherePainter.drawSkyArchipelago(
      canvas,
      ui.Size(size.x, size.y),
      camPos.x,
      camPos.y,
      state.dayProgress,
      state.weather,
      animT,
    );
    super.render(canvas);
    _atmospherePainter.drawAtmosphericOverlay(
      canvas,
      ui.Size(size.x, size.y),
      state.dayProgress,
      state.weather,
      animT,
    );
  }

  @override
  Color backgroundColor() {
    final p = controller.state.dayProgress;
    if (controller.state.weather == WeatherType.gentleRain) {
      return const Color(0xFF78909C);
    }
    if (p < 0.55) {
      return Color.lerp(
        const Color(0xFF81D4FA),
        const Color(0xFF4FC3F7),
        (p / 0.55).clamp(0.0, 1.0),
      )!;
    }
    return Color.lerp(
      const Color(0xFF4FC3F7),
      const Color(0xFF5C6BC0),
      ((p - 0.55) / 0.45).clamp(0.0, 1.0),
    )!;
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    unawaited(_atmospherePainter.loadShaders());
    _diorama = IsometricDioramaWorldComponent(
      controller: controller,
      iso: iso,
      atmospherePainter: _atmospherePainter,
    );
    _dioramaLoaded = true;
    await world.add(_diorama);

    camera.viewfinder.anchor = Anchor.center;
    camera.viewfinder.zoom = 0.92;
    centerCameraOnFarm();

    controller.onVisualSimEvent = _handleVisualSimEvent;
    controller.onRequestCenterCamera = centerCameraOnFarmer;
    controller.onRequestFocusTile = focusCameraOnTile;
  }

  void _handleVisualSimEvent(SimEvent event) {
    _diorama.handleSimEvent(event);
    final triggerJuice =
        event.type == SimEventType.goldenHarvest ||
        event.type == SimEventType.trophyUnlocked ||
        event.type == SimEventType.questCompleted ||
        event.type == SimEventType.landmarkDiscovered ||
        event.type == SimEventType.expressOrderFulfilled ||
        (event.type == SimEventType.harvest && event.amount >= 4);
    if (triggerJuice) {
      _cameraJuiceTimer = _cameraJuiceDuration;
    }
  }

  void _stripCameraJuice() {
    if (_appliedJuiceZoomMult != 1.0) {
      camera.viewfinder.zoom = camera.viewfinder.zoom / _appliedJuiceZoomMult;
      _appliedJuiceZoomMult = 1.0;
    }
    if (_appliedJuiceOffsetY != 0.0) {
      final pos = camera.viewfinder.position;
      _scratchCamPos.setValues(pos.x, pos.y - _appliedJuiceOffsetY);
      camera.viewfinder.position = _scratchCamPos;
      _appliedJuiceOffsetY = 0.0;
    }
  }

  void _applyCameraJuice(double dt) {
    if (_cameraJuiceTimer <= 0.0) return;
    _cameraJuiceTimer = math.max(0.0, _cameraJuiceTimer - dt);
    if (_cameraJuiceTimer <= 0.0) {
      _appliedJuiceZoomMult = 1.0;
      _appliedJuiceOffsetY = 0.0;
      return;
    }
    final p = (1.0 - _cameraJuiceTimer / _cameraJuiceDuration).clamp(0.0, 1.0);
    final envelope = math.sin(p * math.pi) * math.exp(-3.2 * p);
    final normalized = (envelope / 0.355).clamp(0.0, 1.0);
    final nextZoomMult = 1.0 + 0.015 * normalized;
    final nextOffsetY = -2.2 * math.sin(p * math.pi * 2.0) * (1.0 - p);

    camera.viewfinder.zoom = camera.viewfinder.zoom * nextZoomMult;
    _appliedJuiceZoomMult = nextZoomMult;

    final pos = camera.viewfinder.position;
    _scratchCamPos.setValues(pos.x, pos.y + nextOffsetY);
    camera.viewfinder.position = _scratchCamPos;
    _appliedJuiceOffsetY = nextOffsetY;
  }

  void _clearPanInertia() {
    _panVelocityX = 0.0;
    _panVelocityY = 0.0;
    _pendingPanVx = 0.0;
    _pendingPanVy = 0.0;
    _dragActiveTimer = 0.0;
    _lastDragSampleTime = -1.0;
  }

  void _clearZoomAnchor() {
    _zoomAnchorScreen = null;
    _zoomAnchorWorldX = null;
    _zoomAnchorWorldY = null;
  }

  void focusCameraOnTile(GridPos pos) {
    _stripCameraJuice();
    _clearPanInertia();
    _clearZoomAnchor();
    final w = iso.tileCenterToWorld(pos);
    final clamped = _clampCameraCoords(w.x, w.y - 12);
    _cameraTargetX = clamped.x;
    _cameraTargetY = clamped.y;
    final currentPos = camera.viewfinder.position;
    _setCameraPosition(
      currentPos.x + (clamped.x - currentPos.x) * 0.35,
      currentPos.y + (clamped.y - currentPos.y) * 0.35,
      clamp: false,
    );
  }

  void centerCameraOnFarm() {
    _stripCameraJuice();
    _clearPanInertia();
    _clearZoomAnchor();
    final focus = math.min(6.0, (controller.state.gridSize - 1) * 0.45);
    final w = iso.gridToWorld(focus, focus);
    _cameraTargetX = null;
    _cameraTargetY = null;
    _setCameraPosition(w.x, w.y, clamp: false);
  }

  void centerCameraOnFarmer() {
    _stripCameraJuice();
    _clearPanInertia();
    _clearZoomAnchor();
    final f = controller.state.farmer;
    final w = iso.gridToWorld(f.x, f.y);
    final clamped = _clampCameraCoords(w.x, w.y - 12);
    _cameraTargetX = clamped.x;
    _cameraTargetY = clamped.y;
    // Apply an immediate initial step so responsiveness is instant and
    // synchronous callers observe progress on the same frame.
    final pos = camera.viewfinder.position;
    _setCameraPosition(
      pos.x + (clamped.x - pos.x) * 0.35,
      pos.y + (clamped.y - pos.y) * 0.35,
      clamp: false,
    );
  }

  @override
  void update(double dt) {
    _stripCameraJuice();
    super.update(dt);
    _elapsedTime += dt;
    if (_dragActiveTimer > 0.0) {
      _dragActiveTimer -= dt;
      if (_dragActiveTimer <= 0.0) {
        _panVelocityX = _pendingPanVx;
        _panVelocityY = _pendingPanVy;
        _pendingPanVx = 0.0;
        _pendingPanVy = 0.0;
      }
    }
    controller.advanceFrame(dt);
    _updateKeyboardPan(dt);
    _updateSmoothCamera(dt);
    _applyCameraJuice(dt);
  }

  void _updateSmoothCamera(double dt) {
    final posLerp = 1.0 - math.exp(-11.5 * dt);
    final zoomLerp = 1.0 - math.exp(-16.0 * dt);

    if (_cameraTargetX != null && _cameraTargetY != null) {
      final pos = camera.viewfinder.position;
      final dx = _cameraTargetX! - pos.x;
      final dy = _cameraTargetY! - pos.y;
      if (dx * dx + dy * dy < 0.5) {
        _setCameraPosition(_cameraTargetX!, _cameraTargetY!, clamp: false);
        _cameraTargetX = null;
        _cameraTargetY = null;
      } else {
        _setCameraPosition(
          pos.x + dx * posLerp,
          pos.y + dy * posLerp,
          clamp: false,
        );
      }
    } else if (_heldKeys.isEmpty &&
        (_panVelocityX.abs() > 1.5 || _panVelocityY.abs() > 1.5)) {
      final pos = camera.viewfinder.position;
      final nextX = pos.x + _panVelocityX * dt;
      final nextY = pos.y + _panVelocityY * dt;
      final clamped = _clampCameraCoords(nextX, nextY);
      _setCameraPosition(clamped.x, clamped.y, clamp: false);
      if ((clamped.x - nextX).abs() > 0.01) _panVelocityX = 0.0;
      if ((clamped.y - nextY).abs() > 0.01) _panVelocityY = 0.0;
      final decay = math.exp(-7.8 * dt);
      _panVelocityX *= decay;
      _panVelocityY *= decay;
    } else if (_panVelocityX != 0.0 || _panVelocityY != 0.0) {
      _panVelocityX = 0.0;
      _panVelocityY = 0.0;
    }

    if (_zoomTarget != null) {
      final z = camera.viewfinder.zoom;
      final dz = _zoomTarget! - z;
      final bool snapped = dz.abs() < 0.0015;
      final double nextZoom = snapped ? _zoomTarget! : z + dz * zoomLerp;
      camera.viewfinder.zoom = nextZoom;

      if (_zoomAnchorScreen != null &&
          _zoomAnchorWorldX != null &&
          _zoomAnchorWorldY != null &&
          size.x > 0 &&
          size.y > 0) {
        final targetCamX =
            _zoomAnchorWorldX! - (_zoomAnchorScreen!.dx - size.x * 0.5) / nextZoom;
        final targetCamY =
            _zoomAnchorWorldY! - (_zoomAnchorScreen!.dy - size.y * 0.5) / nextZoom;
        _setCameraPosition(targetCamX, targetCamY, clamp: true);
      }

      if (snapped) {
        _zoomTarget = null;
        _clearZoomAnchor();
      }
    }
  }

  void _updateKeyboardPan(double dt) {
    if (_heldKeys.isEmpty) return;
    var dx = 0.0;
    var dy = 0.0;
    if (_heldKeys.contains(LogicalKeyboardKey.keyA) ||
        _heldKeys.contains(LogicalKeyboardKey.arrowLeft)) {
      dx -= 1.0;
    }
    if (_heldKeys.contains(LogicalKeyboardKey.keyD) ||
        _heldKeys.contains(LogicalKeyboardKey.arrowRight)) {
      dx += 1.0;
    }
    if (_heldKeys.contains(LogicalKeyboardKey.keyW) ||
        _heldKeys.contains(LogicalKeyboardKey.arrowUp)) {
      dy -= 1.0;
    }
    if (_heldKeys.contains(LogicalKeyboardKey.keyS) ||
        _heldKeys.contains(LogicalKeyboardKey.arrowDown)) {
      dy += 1.0;
    }
    if (dx != 0.0 || dy != 0.0) {
      _clearPanInertia();
      _clearZoomAnchor();
      _cameraTargetX = null;
      _cameraTargetY = null;
      final invLen = (dx != 0.0 && dy != 0.0) ? math.sqrt1_2 : 1.0;
      final step = (440.0 / camera.viewfinder.zoom) * dt * invLen;
      final pos = camera.viewfinder.position;
      _setCameraPosition(pos.x + dx * step, pos.y + dy * step);
    }
  }

  // ---------------------------------------------------------------------------
  // Unified Cross-Platform Input Bridge
  // ---------------------------------------------------------------------------

  GridPos screenOffsetToTile(Offset localPosition) {
    _scratchScreenVec.setValues(localPosition.dx, localPosition.dy);
    final worldVec = camera.globalToLocal(
      _scratchScreenVec,
      output: _scratchWorldVec,
    );
    return iso.worldToTile(worldVec.x, worldVec.y);
  }

  void handlePointerHover(Offset localPosition) {
    _lastPointerScreenPos = localPosition;
    final pos = screenOffsetToTile(localPosition);
    controller.setHoveredTile(controller.state.inBounds(pos) ? pos : null);
  }

  /// Returns `true` when [localPosition] hovers over an interactive tile,
  /// landmark, world badge, or daytime butterfly.
  bool isInteractiveAt(Offset localPosition) {
    if (!_dioramaLoaded) return false;
    _scratchScreenVec.setValues(localPosition.dx, localPosition.dy);
    final worldVec = camera.globalToLocal(
      _scratchScreenVec,
      output: _scratchWorldVec,
    );
    final wx = worldVec.x;
    final wy = worldVec.y;

    final state = controller.state;
    final inspected = controller.inspectedTile;
    if (inspected != null && state.inBounds(inspected)) {
      final tile = state.tileAt(inspected);
      if (tile.canQuickUntill || tile.structure.isRemovable) {
        final tc = iso.tileCenterToWorld(inspected);
        final dx = wx - (tc.x + 26.0);
        final dy = wy - (tc.y - 34.0);
        if (dx * dx + dy * dy <= 19.0 * 19.0) return true;
      }
    }

    final stallCenter = iso.tileCenterToWorld(
      FarmSimulationEngine.marketStallPos,
    );
    final sdx = wx - (stallCenter.x - 26.0);
    final sdy = wy - (stallCenter.y - 52.0);
    if (sdx * sdx + sdy * sdy <= 18.0 * 18.0) return true;

    if (state.weather != WeatherType.gentleRain && state.dayProgress <= 0.60) {
      for (var b = 0; b < 3; b++) {
        final bPos = CharactersAndFxPainter.butterflyWorldPos(
          iso,
          b,
          _diorama.animTime,
        );
        final bdx = wx - bPos.dx;
        final bdy = wy - bPos.dy;
        if (bdx * bdx + bdy * bdy <= 20.0 * 20.0) return true;
      }
    }

    final pos = iso.worldToTile(wx, wy);
    if (!state.inBounds(pos)) return false;
    final tile = state.tileAt(pos);
    if (pos.y == 0 && tile.structure != StructureType.marketStall) {
      return false;
    }

    if (tile.structure == StructureType.farmhouse ||
        tile.structure == StructureType.well ||
        tile.structure == StructureType.barn ||
        tile.structure == StructureType.marketStall ||
        tile.landmark != LandmarkKind.none) {
      return true;
    }
    if (tile.isReadyToHarvest || tile.droppedCrate != null) {
      return true;
    }

    switch (state.activeTool) {
      case ToolMode.dig:
        return tile.structure == StructureType.none &&
            (tile.ground == GroundType.weeds ||
                tile.ground == GroundType.grass ||
                tile.crop != null ||
                tile.ground == GroundType.stonePath);
      case ToolMode.seed:
        return tile.structure == StructureType.none && tile.crop == null;
      case ToolMode.water:
        return tile.ground == GroundType.soil;
      case ToolMode.compost:
        return tile.ground == GroundType.soil && !tile.fertilized;
      case ToolMode.build:
        return (tile.ground == GroundType.grass ||
                tile.ground == GroundType.stonePath) &&
            tile.structure == StructureType.none &&
            tile.crop == null &&
            tile.droppedCrate == null;
      case ToolMode.remove:
        return tile.canUntillOrRemove;
      case ToolMode.smart:
        if (tile.structure == StructureType.artisanPress) return true;
        if (tile.animal != null) {
          return tile.animal!.readyCrates > 0 ||
              (tile.animal!.type != AnimalType.bee &&
                  tile.animal!.feedLevel < 0.80);
        }
        if (tile.structure != StructureType.none &&
            tile.structure != StructureType.flowerArch) {
          return false;
        }
        if (tile.crop != null) {
          return tile.crop!.isRipe || tile.moisture < 0.85;
        }
        return tile.ground == GroundType.weeds ||
            tile.ground == GroundType.grass ||
            tile.ground == GroundType.soil ||
            tile.ground == GroundType.stonePath;
    }
  }

  void handlePrimaryTap(Offset localPosition) {
    _scratchScreenVec.setValues(localPosition.dx, localPosition.dy);
    final worldVec = camera.globalToLocal(
      _scratchScreenVec,
      output: _scratchWorldVec,
    );
    final wx = worldVec.x;
    final wy = worldVec.y;

    // 1. Check floating [🌿] quick-untill badge on the inspected tile
    final inspected = controller.inspectedTile;
    if (inspected != null && controller.state.inBounds(inspected)) {
      final tile = controller.state.tileAt(inspected);
      if (tile.canQuickUntill || tile.structure.isRemovable) {
        final tc = iso.tileCenterToWorld(inspected);
        final dx = wx - (tc.x + 26.0);
        final dy = wy - (tc.y - 34.0);
        if (dx * dx + dy * dy <= 19.0 * 19.0) {
          final prevNextId = controller.state.nextActionId;
          controller.untillTile(inspected);
          controller.clearInspectedTile();
          if (controller.state.nextActionId > prevNextId) {
            _diorama.spawnTapRipple(inspected, isValid: true, isEmerald: true);
          }
          return;
        }
      }
    }

    // 2. Check floating [📈] Market Signpost badge above the Market Stall
    final stallCenter = iso.tileCenterToWorld(
      FarmSimulationEngine.marketStallPos,
    );
    final sdx = wx - (stallCenter.x - 26.0);
    final sdy = wy - (stallCenter.y - 52.0);
    if (sdx * sdx + sdy * sdy <= 18.0 * 18.0) {
      _diorama.spawnTapRipple(
        FarmSimulationEngine.marketStallPos,
        isValid: true,
      );
      controller.openMarketModal();
      return;
    }

    // 3. Check fluttering daytime butterflies for +3☀️ boop bonus
    final state = controller.state;
    if (state.weather != WeatherType.gentleRain && state.dayProgress <= 0.60) {
      for (var b = 0; b < 3; b++) {
        final bPos = CharactersAndFxPainter.butterflyWorldPos(
          iso,
          b,
          _diorama.animTime,
        );
        final bdx = wx - bPos.dx;
        final bdy = wy - bPos.dy;
        if (bdx * bdx + bdy * bdy <= 20.0 * 20.0) {
          final tilePos = iso.worldToTile(bPos.dx, bPos.dy);
          controller.boopButterfly(
            state.inBounds(tilePos) ? tilePos : state.farmer.currentTile,
          );
          return;
        }
      }
    }

    final pos = iso.worldToTile(wx, wy);
    if (controller.state.inBounds(pos)) {
      final prevState = controller.state;
      final prevNextActionId = prevState.nextActionId;
      final prevQueueLen = prevState.actionQueue.length;
      final prevTile = prevState.tileAt(pos);

      controller.handleTileTap(pos);

      final nextState = controller.state;
      final nextTile = nextState.tileAt(pos);
      final actionQueued =
          nextState.nextActionId > prevNextActionId ||
          nextState.actionQueue.length > prevQueueLen;
      final buildingOrRecipeInteracted =
          prevTile.structure == StructureType.farmhouse ||
          prevTile.structure == StructureType.marketStall ||
          prevTile.structure == StructureType.barn ||
          nextTile.kettleRecipe != prevTile.kettleRecipe;
      final isSunPassPrompt =
          prevTile.structure.requiresSunPass &&
          !controller.isSunPassActive &&
          !prevTile.isReadyToHarvest &&
          prevState.activeTool != ToolMode.remove;

      if (actionQueued) {
        final addedKind = nextState.actionQueue.isNotEmpty
            ? nextState.actionQueue.last.kind
            : null;
        final useEmerald =
            addedKind == ActionKind.plant ||
            addedKind == ActionKind.dig ||
            addedKind == ActionKind.water ||
            addedKind == ActionKind.compost ||
            addedKind == ActionKind.placeBuild ||
            addedKind == ActionKind.removeStructure;
        _diorama.spawnTapRipple(pos, isValid: true, isEmerald: useEmerald);
      } else if (buildingOrRecipeInteracted || isSunPassPrompt) {
        _diorama.spawnTapRipple(pos, isValid: true);
      } else {
        _diorama.spawnTapRipple(pos, isValid: false);
      }
    }
  }

  void handleSecondaryTap(Offset localPosition) {
    final pos = screenOffsetToTile(localPosition);
    if (controller.state.inBounds(pos)) {
      controller.handleTileSecondaryTap(pos);
    }
  }

  void handleScaleStart() {
    _stripCameraJuice();
    _pinchBaseZoom = camera.viewfinder.zoom;
    _clearPanInertia();
    controller.resetPaintDrag();
    controller.notifyUserGestureForAudio();
  }

  void handleScaleUpdate({
    required Offset localFocalPoint,
    required Offset focalPointDelta,
    required double scale,
  }) {
    _stripCameraJuice();
    // Shift + Drag on PC or Sweep toggle on touch sweeps across tiles!
    if ((HardwareKeyboard.instance.isShiftPressed ||
            controller.paintSweepMode) &&
        (scale - 1.0).abs() < 0.01) {
      final pos = screenOffsetToTile(localFocalPoint);
      final prevNextActionId = controller.state.nextActionId;
      controller.handlePaintDragTile(pos);
      if (controller.state.nextActionId > prevNextActionId) {
        _diorama.spawnTapRipple(pos, isValid: true, isEmerald: true);
      }
      return;
    }

    if ((scale - 1.0).abs() > 0.005) {
      _zoomTarget = null;
      _clearZoomAnchor();
      final prevZoom = camera.viewfinder.zoom;
      final nextZoom = (_pinchBaseZoom * scale).clamp(minZoom, maxZoom);
      if ((nextZoom - prevZoom).abs() > 0.0001 && size.x > 0 && size.y > 0) {
        _scratchScreenVec.setValues(localFocalPoint.dx, localFocalPoint.dy);
        final worldFocal = camera.globalToLocal(
          _scratchScreenVec,
          output: _scratchWorldVec,
        );
        camera.viewfinder.zoom = nextZoom;
        final nextCamX =
            worldFocal.x - (localFocalPoint.dx - size.x * 0.5) / nextZoom;
        final nextCamY =
            worldFocal.y - (localFocalPoint.dy - size.y * 0.5) / nextZoom;
        _setCameraPosition(nextCamX, nextCamY);
      } else {
        camera.viewfinder.zoom = nextZoom;
      }
    }
    if (focalPointDelta != Offset.zero) {
      _cameraTargetX = null;
      _cameraTargetY = null;
      _clearZoomAnchor();
      final zoom = camera.viewfinder.zoom;
      final dxWorld = -focalPointDelta.dx / zoom;
      final dyWorld = -focalPointDelta.dy / zoom;
      final pos = camera.viewfinder.position;
      _setCameraPosition(pos.x + dxWorld, pos.y + dyWorld);

      final dtSample = _lastDragSampleTime >= 0.0
          ? (_elapsedTime - _lastDragSampleTime).clamp(0.008, 0.05)
          : 0.016;
      _lastDragSampleTime = _elapsedTime;
      if (focalPointDelta.distance > 1.0 && (scale - 1.0).abs() < 0.02) {
        final instVx = (dxWorld / dtSample).clamp(-1400.0, 1400.0);
        final instVy = (dyWorld / dtSample).clamp(-1400.0, 1400.0);
        _pendingPanVx = _pendingPanVx * 0.45 + instVx * 0.55;
        _pendingPanVy = _pendingPanVy * 0.45 + instVy * 0.55;
        _dragActiveTimer = 0.055;
      } else {
        _pendingPanVx = 0.0;
        _pendingPanVy = 0.0;
      }
    }
  }

  void handleMouseScroll(double scrollDeltaY, {Offset? focalPoint}) {
    _stripCameraJuice();
    controller.notifyUserGestureForAudio();
    _clearPanInertia();
    _cameraTargetX = null;
    _cameraTargetY = null;

    final anchor = focalPoint ?? _lastPointerScreenPos;
    if (anchor != null && size.x > 0 && size.y > 0) {
      _scratchScreenVec.setValues(anchor.dx, anchor.dy);
      final worldPt = camera.globalToLocal(
        _scratchScreenVec,
        output: _scratchWorldVec,
      );
      _zoomAnchorScreen = anchor;
      _zoomAnchorWorldX = worldPt.x;
      _zoomAnchorWorldY = worldPt.y;
    } else {
      _clearZoomAnchor();
    }

    final base = _zoomTarget ?? camera.viewfinder.zoom;
    final factor = scrollDeltaY < 0 ? 1.12 : 0.89;
    _zoomTarget = (base * factor).clamp(minZoom, maxZoom);
  }

  void adjustZoom(double factor) {
    _stripCameraJuice();
    _clearZoomAnchor();
    final base = _zoomTarget ?? camera.viewfinder.zoom;
    _zoomTarget = (base * factor).clamp(minZoom, maxZoom);
  }

  ({double x, double y}) _clampCameraCoords(double x, double y) {
    final maxCoord = controller.state.gridSize.toDouble();
    final maxX = maxCoord * iso.tileWidth * 0.60;
    final maxY = maxCoord * iso.tileHeight * 1.15;
    return (x: x.clamp(-maxX, maxX), y: y.clamp(-80.0, maxY));
  }

  void _setCameraPosition(double x, double y, {bool clamp = true}) {
    if (clamp) {
      final clamped = _clampCameraCoords(x, y);
      x = clamped.x;
      y = clamped.y;
    }
    _scratchCamPos.setValues(x, y);
    camera.viewfinder.position = _scratchCamPos;
  }

  @override
  KeyEventResult onKeyEvent(
    KeyEvent event,
    Set<LogicalKeyboardKey> keysPressed,
  ) {
    _heldKeys
      ..clear()
      ..addAll(keysPressed);

    if (event is KeyDownEvent) {
      controller.notifyUserGestureForAudio();
      final key = event.logicalKey;
      if (key == LogicalKeyboardKey.digit1) {
        controller.selectTool(ToolMode.smart);
        return KeyEventResult.handled;
      } else if (key == LogicalKeyboardKey.digit2) {
        controller.selectTool(ToolMode.dig);
        return KeyEventResult.handled;
      } else if (key == LogicalKeyboardKey.digit3) {
        controller.selectTool(ToolMode.seed);
        return KeyEventResult.handled;
      } else if (key == LogicalKeyboardKey.digit4) {
        controller.selectTool(ToolMode.water);
        return KeyEventResult.handled;
      } else if (key == LogicalKeyboardKey.digit5) {
        controller.selectTool(ToolMode.compost);
        return KeyEventResult.handled;
      } else if (key == LogicalKeyboardKey.digit6) {
        controller.selectTool(ToolMode.build);
        return KeyEventResult.handled;
      } else if (key == LogicalKeyboardKey.digit7) {
        controller.selectTool(ToolMode.remove);
        return KeyEventResult.handled;
      } else if (key == LogicalKeyboardKey.keyH) {
        controller.queueAllReadyHarvests();
        return KeyEventResult.handled;
      } else if (key == LogicalKeyboardKey.keyM) {
        controller.cycleBgmTrack();
        return KeyEventResult.handled;
      } else if (key == LogicalKeyboardKey.escape ||
          key == LogicalKeyboardKey.keyX) {
        controller.clearActionQueue();
        return KeyEventResult.handled;
      } else if (key == LogicalKeyboardKey.space ||
          key == LogicalKeyboardKey.keyC) {
        centerCameraOnFarmer();
        return KeyEventResult.handled;
      } else if (key == LogicalKeyboardKey.keyP) {
        controller.togglePause();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }
}
