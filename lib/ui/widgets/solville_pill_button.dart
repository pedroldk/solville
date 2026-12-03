import 'package:flutter/material.dart';

import '../theme/solville_theme.dart';

/// Tactile 3D bordered storybook pill with glossy top sheen, bevel lip, hover
/// lift, focus ring, and press spring used across the Top Status Bar & Dock trays.
class SolvillePillButton extends StatefulWidget {
  const SolvillePillButton({
    super.key,
    required this.emoji,
    required this.label,
    required this.backgroundColor,
    required this.onTap,
    this.leadingIcon,
    this.customContent,
    this.tooltip,
    this.semanticsLabel,
    this.badgeEmoji,
    this.highlighted = false,
    this.isMeter = false,
    this.borderRadius = 14,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    this.fontSize = 12.5,
    this.emojiSize = 14,
    this.borderColor,
    this.progressValue,
    this.progressColor,
  });

  final String emoji;
  final Widget? leadingIcon;
  final Widget? customContent;
  final String label;
  final Color backgroundColor;
  final VoidCallback onTap;
  final String? tooltip;
  final String? semanticsLabel;
  final String? badgeEmoji;
  final bool highlighted;
  final bool isMeter;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final double fontSize;
  final double emojiSize;
  final Color? borderColor;
  final double? progressValue;
  final Color? progressColor;

  @override
  State<SolvillePillButton> createState() => _SolvillePillButtonState();
}

class _SolvillePillButtonState extends State<SolvillePillButton> {
  bool _pressed = false;
  bool _hovered = false;
  bool _focused = false;

  void _setPressed(bool value) {
    if (_pressed != value && mounted) {
      setState(() => _pressed = value);
    }
  }

  void _setHovered(bool value) {
    if (_hovered != value && mounted) {
      setState(() {
        _hovered = value;
        if (!value) _pressed = false;
      });
    }
  }

  void _setFocused(bool value) {
    if (_focused != value && mounted) {
      setState(() => _focused = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final topSheen = Color.lerp(widget.backgroundColor, Colors.white, 0.56)!;
    final topColor = Color.lerp(widget.backgroundColor, Colors.white, 0.30)!;
    final lipColor = widget.highlighted
        ? const Color(0xFFA84200)
        : (widget.isMeter
              ? const Color(0x556D4C41)
              : Color.lerp(
                  widget.backgroundColor,
                  const Color(0xFF4E342E),
                  0.38,
                )!);

    final maxLip = widget.isMeter ? 1.2 : 2.2;
    final currentLip = _pressed ? 0.8 : maxLip;
    final topPad = _pressed ? (maxLip - 0.8) : 0.0;
    final hoverOffset = (!widget.isMeter && _hovered && !_pressed) ? -0.7 : 0.0;
    final scale = _pressed
        ? 0.975
        : ((!widget.isMeter && _hovered) ? 1.015 : 1.0);

    final borderColor = _focused
        ? SolvilleTheme.focusRing
        : (widget.borderColor ??
              (widget.highlighted
                  ? const Color(0xFFE65100)
                  : (widget.isMeter
                        ? const Color(0x886D4C41)
                        : const Color(0x996D442B))));
    final borderWidth = _focused
        ? 2.0
        : (widget.highlighted ? 1.9 : (widget.isMeter ? 1.3 : 1.4));

    final decoration = widget.isMeter
        ? BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const <double>[0.0, 0.25, 1.0],
              colors: <Color>[
                Color.lerp(
                  widget.backgroundColor,
                  const Color(0xFFD2B48C),
                  0.22,
                )!,
                widget.backgroundColor,
                Color.lerp(widget.backgroundColor, Colors.white, 0.24)!,
              ],
            ),
            borderRadius: BorderRadius.circular(widget.borderRadius),
            border: Border.all(color: borderColor, width: borderWidth),
            boxShadow: <BoxShadow>[
              if (_focused)
                const BoxShadow(
                  color: SolvilleTheme.focusGlow,
                  blurRadius: 4,
                  spreadRadius: 1.5,
                )
              else if (widget.highlighted)
                const BoxShadow(
                  color: Color(0x66FFCA28),
                  blurRadius: 3.5,
                  spreadRadius: 0.5,
                ),
            ],
          )
        : BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const <double>[0.0, 0.16, 0.26, 1.0],
              colors: <Color>[
                topSheen,
                topColor,
                Color.lerp(topColor, widget.backgroundColor, 0.30)!,
                widget.backgroundColor,
              ],
            ),
            borderRadius: BorderRadius.circular(widget.borderRadius),
            border: Border.all(color: borderColor, width: borderWidth),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: lipColor,
                offset: Offset(0, currentLip),
                blurRadius: 0,
              ),
              if (_focused)
                const BoxShadow(
                  color: SolvilleTheme.focusGlow,
                  blurRadius: 4,
                  spreadRadius: 1.5,
                )
              else if (widget.highlighted)
                const BoxShadow(
                  color: Color(0x66FFCA28),
                  blurRadius: 4,
                  spreadRadius: 0.5,
                )
              else if (_hovered && !_pressed)
                const BoxShadow(
                  color: Color(0x33FFCA28),
                  offset: Offset(0, 2),
                  blurRadius: 3.5,
                )
              else
                const BoxShadow(
                  color: Color(0x183E2723),
                  offset: Offset(0, 2),
                  blurRadius: 2.5,
                ),
            ],
          );

    final effectiveLabel = (widget.semanticsLabel?.isNotEmpty ?? false)
        ? widget.semanticsLabel!
        : ((widget.tooltip?.isNotEmpty ?? false)
              ? widget.tooltip!
              : widget.label);

    final button = Semantics(
      button: true,
      label: effectiveLabel,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: _setHovered,
        onShowFocusHighlight: _setFocused,
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _setPressed(true),
          onTapUp: (_) => _setPressed(false),
          onTapCancel: () => _setPressed(false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: scale,
            duration: const Duration(milliseconds: 95),
            curve: Curves.easeOutBack,
            child: Transform.translate(
              offset: Offset(0, hoverOffset),
              child: Padding(
                padding: EdgeInsets.only(top: topPad, bottom: currentLip),
                child: Container(
                  padding: widget.progressValue == null ? widget.padding : null,
                  decoration: decoration,
                  child: _buildBody(context),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      return Tooltip(message: widget.tooltip!, child: button);
    }
    return button;
  }

  Widget _buildBody(BuildContext context) {
    final row =
        widget.customContent ??
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (widget.leadingIcon != null || widget.emoji.isNotEmpty)
              widget.leadingIcon ??
                  Text(
                    widget.emoji,
                    style: TextStyle(fontSize: widget.emojiSize),
                  ),
            if (widget.label.isNotEmpty) ...<Widget>[
              if (widget.leadingIcon != null || widget.emoji.isNotEmpty)
                const SizedBox(width: 4),
              Flexible(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: SolvilleTheme.timberDark,
                    fontWeight: FontWeight.w800,
                    fontSize: widget.fontSize,
                  ),
                ),
              ),
            ],
            if (widget.badgeEmoji != null &&
                widget.badgeEmoji!.isNotEmpty) ...<Widget>[
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[Color(0xFFFFF176), Color(0xFFFFB300)],
                  ),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: const Color(0x888C5320),
                    width: 1.0,
                  ),
                ),
                child: Text(
                  widget.badgeEmoji!,
                  style: TextStyle(
                    fontSize: (widget.emojiSize - 1).clamp(10, 14),
                  ),
                ),
              ),
            ],
          ],
        );

    final progress = widget.progressValue;
    if (progress == null) return row;

    return ClipRRect(
      borderRadius: BorderRadius.circular(
        (widget.borderRadius - 1.2).clamp(0.0, 100.0),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Padding(padding: widget.padding, child: row),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SizedBox(
              height: 2.5,
              child: LinearProgressIndicator(
                value: progress.clamp(0.0, 1.0),
                backgroundColor: const Color(0x286D442B),
                valueColor: AlwaysStoppedAnimation<Color>(
                  widget.progressColor ?? SolvilleTheme.sunGold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
