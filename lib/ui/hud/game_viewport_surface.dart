import 'package:flame/game.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../game/solville_game.dart';

/// Unified pointer & touch surface around [GameWidget] providing conflict-free:
/// - Single tap / left-click to append to Action Queue
/// - Shift + Drag on PC/Steam to row-paint chores across garden beds
/// - Right-click to cancel queued task on PC/Steam
/// - Responsive mouse cursors (click, precise in sweep mode, grabbing on pan)
/// - Mouse hover diamond preview + sprinkler radius preview
/// - Cursor-anchored mouse wheel zoom on PC + two-finger pinch & drag pan
class GameViewportSurface extends StatefulWidget {
  const GameViewportSurface({super.key, required this.game});

  final SolvilleGame game;

  @override
  State<GameViewportSurface> createState() => _GameViewportSurfaceState();
}

class _GameViewportSurfaceState extends State<GameViewportSurface> {
  final ValueNotifier<MouseCursor> _cursorNotifier =
      ValueNotifier<MouseCursor>(SystemMouseCursors.basic);
  Offset? _lastHoverPosition;
  bool _isDraggingPan = false;
  bool _isShiftHeld = false;

  @override
  void initState() {
    super.initState();
    _isShiftHeld = HardwareKeyboard.instance.isShiftPressed;
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
    widget.game.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant GameViewportSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.game != widget.game) {
      oldWidget.game.controller.removeListener(_onControllerChanged);
      widget.game.controller.addListener(_onControllerChanged);
      _updateCursor();
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    widget.game.controller.removeListener(_onControllerChanged);
    _cursorNotifier.dispose();
    super.dispose();
  }

  bool _handleKeyEvent(KeyEvent event) {
    final shiftHeld = HardwareKeyboard.instance.isShiftPressed;
    if (shiftHeld != _isShiftHeld) {
      _isShiftHeld = shiftHeld;
      _updateCursor();
    }
    return false;
  }

  void _onControllerChanged() {
    _updateCursor();
  }

  MouseCursor _resolveCursor() {
    if (_isDraggingPan) {
      return SystemMouseCursors.grabbing;
    }
    if (widget.game.controller.paintSweepMode || _isShiftHeld) {
      return SystemMouseCursors.precise;
    }
    final hover = _lastHoverPosition;
    if (hover != null && widget.game.isInteractiveAt(hover)) {
      return SystemMouseCursors.click;
    }
    return SystemMouseCursors.basic;
  }

  void _updateCursor() {
    final next = _resolveCursor();
    if (_cursorNotifier.value != next) {
      _cursorNotifier.value = next;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerSignal: (PointerSignalEvent signal) {
        if (signal is PointerScrollEvent) {
          _lastHoverPosition = signal.localPosition;
          widget.game.handleMouseScroll(
            signal.scrollDelta.dy,
            focalPoint: signal.localPosition,
          );
          _updateCursor();
        }
      },
      child: ValueListenableBuilder<MouseCursor>(
        valueListenable: _cursorNotifier,
        builder: (context, cursor, child) {
          return MouseRegion(
            cursor: cursor,
            onHover: (PointerHoverEvent event) {
              _lastHoverPosition = event.localPosition;
              widget.game.handlePointerHover(event.localPosition);
              _updateCursor();
            },
            onExit: (_) {
              _lastHoverPosition = null;
              _isDraggingPan = false;
              widget.game.controller.setHoveredTile(null);
              _updateCursor();
            },
            child: child,
          );
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (TapUpDetails details) {
            _lastHoverPosition = details.localPosition;
            widget.game.handlePrimaryTap(details.localPosition);
            _updateCursor();
          },
          onSecondaryTapUp: (TapUpDetails details) {
            _lastHoverPosition = details.localPosition;
            widget.game.handleSecondaryTap(details.localPosition);
            _updateCursor();
          },
          onScaleStart: (ScaleStartDetails details) {
            widget.game.handleScaleStart();
            final isSweep =
                widget.game.controller.paintSweepMode ||
                HardwareKeyboard.instance.isShiftPressed;
            _isDraggingPan = details.pointerCount == 1 && !isSweep;
            _updateCursor();
          },
          onScaleUpdate: (ScaleUpdateDetails details) {
            widget.game.handleScaleUpdate(
              localFocalPoint: details.localFocalPoint,
              focalPointDelta: details.focalPointDelta,
              scale: details.scale,
            );
            final isSweep =
                widget.game.controller.paintSweepMode ||
                HardwareKeyboard.instance.isShiftPressed;
            final isPinch = (details.scale - 1.0).abs() > 0.01;
            final dragging = !isSweep && !isPinch;
            if (_isDraggingPan != dragging) {
              _isDraggingPan = dragging;
              _updateCursor();
            }
          },
          onScaleEnd: (_) {
            if (_isDraggingPan) {
              _isDraggingPan = false;
              _updateCursor();
            }
          },
          child: RepaintBoundary(
            child: GameWidget<SolvilleGame>(game: widget.game),
          ),
        ),
      ),
    );
  }
}
