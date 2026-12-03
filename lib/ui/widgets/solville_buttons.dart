import 'package:flutter/material.dart';

import '../theme/solville_theme.dart';

/// Color themes for tactile 3D storybook buttons in Solville.
enum SolvilleButtonTone { primary, emerald, amber, cream, coral, sky }

class _TonePalette {
  const _TonePalette({
    required this.top,
    required this.bottom,
    required this.lip,
    required this.border,
    required this.foreground,
    required this.hasTextShadow,
    required this.glow,
  });

  final Color top;
  final Color bottom;
  final Color lip;
  final Color border;
  final Color foreground;
  final bool hasTextShadow;
  final Color glow;
}

_TonePalette _paletteFor(SolvilleButtonTone tone, {required bool enabled}) {
  if (!enabled) {
    return const _TonePalette(
      top: Color(0xFFEFE8D8),
      bottom: Color(0xFFDDD2BC),
      lip: Color(0xFFB8AC94),
      border: Color(0xFF8C7E6A),
      foreground: Color(0xFF706250),
      hasTextShadow: false,
      glow: Color(0x00000000),
    );
  }
  return switch (tone) {
    SolvilleButtonTone.primary => const _TonePalette(
      top: Color(0xFFFFA726),
      bottom: Color(0xFFE65100),
      lip: Color(0xFFA83800),
      border: Color(0xFF5A2605),
      foreground: Colors.white,
      hasTextShadow: true,
      glow: Color(0x55FF9800),
    ),
    SolvilleButtonTone.emerald => const _TonePalette(
      top: Color(0xFF52B856),
      bottom: Color(0xFF2B7A30),
      lip: Color(0xFF19561D),
      border: Color(0xFF123F16),
      foreground: Colors.white,
      hasTextShadow: true,
      glow: Color(0x4D43A047),
    ),
    SolvilleButtonTone.amber => const _TonePalette(
      top: Color(0xFFFFE57F),
      bottom: Color(0xFFFFB300),
      lip: Color(0xFFC47B00),
      border: Color(0xFF5E3A00),
      foreground: SolvilleTheme.timberDark,
      hasTextShadow: false,
      glow: Color(0x55FFCA28),
    ),
    SolvilleButtonTone.cream => const _TonePalette(
      top: Color(0xFFFFFFFB),
      bottom: Color(0xFFF6E6C5),
      lip: Color(0xFFC4AA80),
      border: Color(0xFF6D4C41),
      foreground: SolvilleTheme.timberDark,
      hasTextShadow: false,
      glow: Color(0x28795548),
    ),
    SolvilleButtonTone.coral => const _TonePalette(
      top: Color(0xFFFF7A52),
      bottom: Color(0xFFD84315),
      lip: Color(0xFF9C2507),
      border: Color(0xFF5D1B09),
      foreground: Colors.white,
      hasTextShadow: true,
      glow: Color(0x4DFF5722),
    ),
    SolvilleButtonTone.sky => const _TonePalette(
      top: Color(0xFF39BEF8),
      bottom: Color(0xFF0277BD),
      lip: Color(0xFF014F8A),
      border: Color(0xFF08355C),
      foreground: Colors.white,
      hasTextShadow: true,
      glow: Color(0x4D039BE5),
    ),
  };
}

/// Shared tactile interaction shell providing press-spring animation, hover lift,
/// keyboard FocusableActionDetector activation, and semantic labels.
class _SolvilleTactileFrame extends StatefulWidget {
  const _SolvilleTactileFrame({
    required this.enabled,
    required this.maxLip,
    required this.hoverLift,
    required this.onTap,
    required this.builder,
    this.selected,
    this.semanticLabel,
    this.tooltip,
  });

  final bool enabled;
  final double maxLip;
  final double hoverLift;
  final VoidCallback? onTap;
  final bool? selected;
  final String? semanticLabel;
  final String? tooltip;
  final Widget Function(
    BuildContext context,
    bool isDown,
    bool isHovered,
    bool isFocused,
    double currentLip,
  )
  builder;

  @override
  State<_SolvilleTactileFrame> createState() => _SolvilleTactileFrameState();
}

class _SolvilleTactileFrameState extends State<_SolvilleTactileFrame> {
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
    final enabled = widget.enabled;
    final isDown = enabled && _pressed;
    final currentLip = isDown ? 0.9 : widget.maxLip;
    final topPad = isDown ? (widget.maxLip - 0.9) : 0.0;
    final hoverOffset = (enabled && _hovered && !isDown)
        ? -widget.hoverLift
        : 0.0;
    final scale = isDown ? 0.975 : ((enabled && _hovered) ? 1.012 : 1.0);

    Widget node = Semantics(
      button: true,
      enabled: enabled,
      selected: widget.selected,
      label: (widget.semanticLabel != null && widget.semanticLabel!.isNotEmpty)
          ? widget.semanticLabel
          : widget.tooltip,
      child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor: enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowHoverHighlight: _setHovered,
        onShowFocusHighlight: _setFocused,
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              if (enabled) widget.onTap?.call();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? (_) => _setPressed(true) : null,
          onTapUp: enabled ? (_) => _setPressed(false) : null,
          onTapCancel: enabled ? () => _setPressed(false) : null,
          onTap: enabled ? widget.onTap : null,
          child: AnimatedScale(
            scale: scale,
            duration: const Duration(milliseconds: 95),
            curve: Curves.easeOutBack,
            child: Transform.translate(
              offset: Offset(0, hoverOffset),
              child: Padding(
                padding: EdgeInsets.only(top: topPad, bottom: currentLip),
                child: widget.builder(
                  context,
                  isDown,
                  enabled && _hovered,
                  enabled && _focused,
                  currentLip,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      node = Tooltip(message: widget.tooltip!, child: node);
    }
    return node;
  }
}

/// Tactile 3D storybook push-button with glossy top specular sheen, dark
/// outline, physical bottom bevel lip, hover lift, focus ring, and press spring.
class SolvilleButton extends StatelessWidget {
  const SolvilleButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.tone = SolvilleButtonTone.primary,
    this.icon,
    this.leading,
    this.padding,
    this.borderRadius = 13.0,
    this.fontSize = 13.0,
    this.compact = false,
    this.expand = false,
    this.tooltip,
    this.semanticsLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final SolvilleButtonTone tone;
  final IconData? icon;
  final Widget? leading;
  final EdgeInsetsGeometry? padding;
  final double borderRadius;
  final double fontSize;
  final bool compact;
  final bool expand;
  final String? tooltip;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final palette = _paletteFor(tone, enabled: enabled);
    final maxLip = compact ? 2.5 : 3.5;

    final effectivePadding =
        padding ??
        (compact
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
            : const EdgeInsets.symmetric(horizontal: 14, vertical: 8));

    final topSheen = Color.lerp(palette.top, Colors.white, 0.45)!;
    final midTint = Color.lerp(palette.top, palette.bottom, 0.22)!;

    final textShadow = palette.hasTextShadow
        ? const <Shadow>[
            Shadow(
              color: Color(0x66261412),
              offset: Offset(0, 1),
              blurRadius: 1.5,
            ),
          ]
        : null;

    final contentRow = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        if (leading != null) ...<Widget>[
          leading!,
          if (label.isNotEmpty) SizedBox(width: compact ? 5 : 6),
        ] else if (icon != null) ...<Widget>[
          Icon(
            icon,
            size: compact ? 15 : 17,
            color: palette.foreground,
            shadows: textShadow,
          ),
          if (label.isNotEmpty) SizedBox(width: compact ? 5 : 6),
        ],
        if (label.isNotEmpty)
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: palette.foreground,
                fontWeight: FontWeight.w900,
                fontSize: fontSize,
                height: 1.15,
                shadows: textShadow,
              ),
            ),
          ),
      ],
    );

    return _SolvilleTactileFrame(
      enabled: enabled,
      maxLip: maxLip,
      hoverLift: 0.9,
      onTap: onPressed,
      semanticLabel: semanticsLabel ?? label,
      tooltip: tooltip,
      builder: (context, isDown, isHovered, isFocused, currentLip) {
        return Container(
          width: expand ? double.infinity : null,
          padding: effectivePadding,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const <double>[0.0, 0.16, 0.22, 1.0],
              colors: <Color>[topSheen, palette.top, midTint, palette.bottom],
            ),
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(
              color: isFocused ? SolvilleTheme.focusRing : palette.border,
              width: isFocused ? 2.0 : (compact ? 1.4 : 1.6),
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: palette.lip,
                offset: Offset(0, currentLip),
                blurRadius: 0,
              ),
              if (isFocused)
                const BoxShadow(
                  color: SolvilleTheme.focusGlow,
                  blurRadius: 4,
                  spreadRadius: 1.5,
                )
              else if (enabled)
                BoxShadow(
                  color: (isHovered && !isDown)
                      ? palette.glow
                      : const Color(0x28261412),
                  offset: Offset(0, currentLip + 1.5),
                  blurRadius: (isHovered && !isDown) ? 4 : 3,
                ),
            ],
          ),
          child: contentRow,
        );
      },
    );
  }
}

/// Square or circular tactile 3D icon button used across HUD controls & dialog closes.
class SolvilleIconButton extends StatelessWidget {
  const SolvilleIconButton({
    super.key,
    required this.onPressed,
    this.icon,
    this.child,
    this.tone = SolvilleButtonTone.cream,
    this.size = 34.0,
    this.iconSize = 17.0,
    this.borderRadius,
    this.tooltip,
    this.semanticsLabel,
  });

  final VoidCallback? onPressed;
  final IconData? icon;
  final Widget? child;
  final SolvilleButtonTone tone;
  final double size;
  final double iconSize;
  final double? borderRadius;
  final String? tooltip;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final palette = _paletteFor(tone, enabled: enabled);
    const maxLip = 2.5;
    final radius = borderRadius ?? 11.0;

    final topSheen = Color.lerp(palette.top, Colors.white, 0.45)!;
    final midTint = Color.lerp(palette.top, palette.bottom, 0.22)!;

    final iconContent =
        child ??
        Icon(
          icon,
          size: iconSize,
          color: palette.foreground,
          shadows: palette.hasTextShadow
              ? const <Shadow>[
                  Shadow(
                    color: Color(0x66261412),
                    offset: Offset(0, 1),
                    blurRadius: 1.5,
                  ),
                ]
              : null,
        );

    return _SolvilleTactileFrame(
      enabled: enabled,
      maxLip: maxLip,
      hoverLift: 0.7,
      onTap: onPressed,
      semanticLabel: semanticsLabel ?? tooltip,
      tooltip: tooltip,
      builder: (context, isDown, isHovered, isFocused, currentLip) {
        return Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const <double>[0.0, 0.16, 0.24, 1.0],
              colors: <Color>[topSheen, palette.top, midTint, palette.bottom],
            ),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: isFocused ? SolvilleTheme.focusRing : palette.border,
              width: isFocused ? 2.0 : 1.4,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: palette.lip,
                offset: Offset(0, currentLip),
                blurRadius: 0,
              ),
              if (isFocused)
                const BoxShadow(
                  color: SolvilleTheme.focusGlow,
                  blurRadius: 4,
                  spreadRadius: 1.5,
                )
              else if (enabled)
                BoxShadow(
                  color: (isHovered && !isDown)
                      ? palette.glow
                      : const Color(0x22261412),
                  offset: Offset(0, currentLip + 1.5),
                  blurRadius: (isHovered && !isDown) ? 4 : 2.5,
                ),
            ],
          ),
          child: iconContent,
        );
      },
    );
  }
}

/// Tactile 3D selector chip with bevel lip and hover/focus/press feedback,
/// replacing flat Material ChoiceChip / ActionChip across dock trays & modal pickers.
class SolvilleChip extends StatelessWidget {
  const SolvilleChip({
    super.key,
    required this.label,
    required this.onTap,
    this.leading,
    this.selected = false,
    this.highlighted = false,
    this.selectedTone = SolvilleButtonTone.amber,
    this.unselectedTone = SolvilleButtonTone.cream,
    this.backgroundColor,
    this.borderRadius = 12.0,
    this.fontSize = 12.0,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    this.tooltip,
  });

  final String label;
  final Widget? leading;
  final bool selected;
  final bool highlighted;
  final VoidCallback? onTap;
  final SolvilleButtonTone selectedTone;
  final SolvilleButtonTone unselectedTone;
  final Color? backgroundColor;
  final double borderRadius;
  final double fontSize;
  final EdgeInsetsGeometry padding;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final basePalette = _paletteFor(
      selected ? selectedTone : unselectedTone,
      enabled: enabled,
    );

    final topColor = (!selected && backgroundColor != null && enabled)
        ? Color.lerp(backgroundColor!, Colors.white, 0.42)!
        : basePalette.top;
    final bottomColor = (!selected && backgroundColor != null && enabled)
        ? backgroundColor!
        : basePalette.bottom;
    final lipColor = (!selected && backgroundColor != null && enabled)
        ? Color.lerp(backgroundColor!, const Color(0xFF4E342E), 0.34)!
        : basePalette.lip;

    const maxLip = 2.5;
    final topSheen = Color.lerp(topColor, Colors.white, 0.50)!;

    return _SolvilleTactileFrame(
      enabled: enabled,
      maxLip: maxLip,
      hoverLift: 0.7,
      onTap: onTap,
      selected: selected,
      semanticLabel: label,
      tooltip: tooltip,
      builder: (context, isDown, isHovered, isFocused, currentLip) {
        return Container(
          padding: padding,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const <double>[0.0, 0.16, 0.24, 1.0],
              colors: <Color>[
                topSheen,
                topColor,
                Color.lerp(topColor, bottomColor, 0.24)!,
                bottomColor,
              ],
            ),
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(
              color: (selected || isFocused)
                  ? SolvilleTheme.focusRing
                  : (highlighted ? SolvilleTheme.sunGold : basePalette.border),
              width: (selected || isFocused)
                  ? 1.8
                  : (highlighted ? 1.6 : 1.3),
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: selected ? const Color(0xFFB35600) : lipColor,
                offset: Offset(0, currentLip),
                blurRadius: 0,
              ),
              if (isFocused)
                const BoxShadow(
                  color: SolvilleTheme.focusGlow,
                  blurRadius: 4,
                  spreadRadius: 1.5,
                )
              else if (selected)
                const BoxShadow(
                  color: Color(0x4DFFCA28),
                  offset: Offset(0, 2),
                  blurRadius: 3.5,
                )
              else if (highlighted)
                const BoxShadow(
                  color: Color(0x55FFCA28),
                  offset: Offset(0, 1.5),
                  blurRadius: 4.5,
                  spreadRadius: 0.6,
                )
              else if (isHovered && !isDown)
                BoxShadow(
                  color: basePalette.glow,
                  offset: const Offset(0, 2),
                  blurRadius: 3,
                ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (leading != null) ...<Widget>[
                leading!,
                const SizedBox(width: 5),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: basePalette.foreground,
                    fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                    fontSize: fontSize,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Sculpted non-interactive badge ribbon replacing stock Material Chips.
class SolvilleBadge extends StatelessWidget {
  const SolvilleBadge({
    super.key,
    required this.label,
    this.leading,
    this.color = SolvilleTheme.warmCream,
    this.borderColor = const Color(0x78795548),
    this.textColor = SolvilleTheme.timberDark,
    this.fontSize = 11.5,
    this.padding = const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    this.borderRadius = 11.0,
  });

  final String label;
  final Widget? leading;
  final Color color;
  final Color borderColor;
  final Color textColor;
  final double fontSize;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final topTint = Color.lerp(color, Colors.white, 0.45)!;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[topTint, color],
        ),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: borderColor, width: 1.3),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x163E2723),
            offset: Offset(0, 1.5),
            blurRadius: 2,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (leading != null) ...<Widget>[leading!, const SizedBox(width: 4)],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: textColor,
                fontWeight: FontWeight.w800,
                fontSize: fontSize,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sculpted recessed timber segmented tab control hooked to [DefaultTabController].
class SolvilleSegmentedTabs extends StatefulWidget {
  const SolvilleSegmentedTabs({
    super.key,
    required this.labels,
    this.icons,
    this.controller,
  });

  final List<String> labels;
  final List<Widget>? icons;
  final TabController? controller;

  @override
  State<SolvilleSegmentedTabs> createState() => _SolvilleSegmentedTabsState();
}

class _SolvilleSegmentedTabsState extends State<SolvilleSegmentedTabs> {
  TabController? _tabController;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _attachController(
      widget.controller ?? DefaultTabController.maybeOf(context),
    );
  }

  @override
  void didUpdateWidget(covariant SolvilleSegmentedTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      _attachController(
        widget.controller ?? DefaultTabController.maybeOf(context),
      );
    }
  }

  void _attachController(TabController? next) {
    if (identical(_tabController, next)) return;
    _tabController?.removeListener(_onTabChanged);
    _tabController = next;
    _tabController?.addListener(_onTabChanged);
  }

  void _onTabChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tabController?.removeListener(_onTabChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeIndex = _tabController?.index ?? 0;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: SolvilleTheme.recessedSlotDecoration(radius: 16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 360;
          final items = <Widget>[
            for (var i = 0; i < widget.labels.length; i++)
              _buildSegment(
                index: i,
                label: widget.labels[i],
                icon: (widget.icons != null && i < widget.icons!.length)
                    ? widget.icons![i]
                    : null,
                selected: i == activeIndex,
                compact: isNarrow,
              ),
          ];

          if (isNarrow) {
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (var i = 0; i < items.length; i++) ...<Widget>[
                    if (i > 0) const SizedBox(width: 4),
                    items[i],
                  ],
                ],
              ),
            );
          }

          return Row(
            children: <Widget>[
              for (var i = 0; i < items.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 4),
                Expanded(child: items[i]),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildSegment({
    required int index,
    required String label,
    required Widget? icon,
    required bool selected,
    required bool compact,
  }) {
    return _SegmentedTabItem(
      label: label,
      icon: icon,
      selected: selected,
      compact: compact,
      onTap: () => _tabController?.animateTo(index),
    );
  }
}

class _SegmentedTabItem extends StatefulWidget {
  const _SegmentedTabItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.compact,
    required this.onTap,
  });

  final String label;
  final Widget? icon;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  @override
  State<_SegmentedTabItem> createState() => _SegmentedTabItemState();
}

class _SegmentedTabItemState extends State<_SegmentedTabItem> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final compact = widget.compact;

    return Semantics(
      button: true,
      selected: selected,
      label: widget.label,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (v) {
          if (_focused != v && mounted) setState(() => _focused = v);
        },
        onShowHoverHighlight: (v) {
          if (_hovered != v && mounted) setState(() => _hovered = v);
        },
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
          onTap: widget.onTap,
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 12 : 10,
              vertical: selected ? 7 : 8,
            ),
            margin: EdgeInsets.only(bottom: selected ? 2.0 : 0.0),
            decoration: selected
                ? BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: <double>[0.0, 0.18, 1.0],
                      colors: <Color>[
                        Color(0xFFFFFDF7),
                        Color(0xFFFFECA8),
                        Color(0xFFFFD54F),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _focused
                          ? SolvilleTheme.focusRing
                          : const Color(0xFF8C5320),
                      width: _focused ? 1.9 : 1.5,
                    ),
                    boxShadow: <BoxShadow>[
                      const BoxShadow(
                        color: Color(0xFFC48814),
                        offset: Offset(0, 2.2),
                        blurRadius: 0,
                      ),
                      if (_focused)
                        const BoxShadow(
                          color: SolvilleTheme.focusGlow,
                          blurRadius: 4,
                          spreadRadius: 1.5,
                        )
                      else
                        const BoxShadow(
                          color: Color(0x283E2723),
                          offset: Offset(0, 3),
                          blurRadius: 3,
                        ),
                    ],
                  )
                : BoxDecoration(
                    color: _hovered
                        ? const Color(0x22FFF8E1)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    border: _focused
                        ? Border.all(color: SolvilleTheme.focusRing, width: 1.5)
                        : null,
                  ),
            child: Row(
              mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                if (widget.icon != null) ...<Widget>[
                  widget.icon!,
                  const SizedBox(width: 5),
                ],
                Flexible(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected
                          ? SolvilleTheme.timberDark
                          : SolvilleTheme.timberMuted,
                      fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                      fontSize: compact ? 12 : 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tactile storybook menu card with parchment gradient, outer wood border,
/// and subtle bottom bevel shadow — replacing flat Material [Card]s.
class SolvilleMenuCard extends StatelessWidget {
  const SolvilleMenuCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.margin,
    this.color = SolvilleTheme.parchment,
    this.borderColor,
    this.highlighted = false,
    this.radius = 16.0,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final Color color;
  final Color? borderColor;
  final bool highlighted;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final topCol = Color.lerp(color, Colors.white, 0.45) ?? color;
    final botCol = Color.lerp(color, const Color(0xFFF1DFC0), 0.25) ?? color;
    final effectiveBorder =
        borderColor ??
        (highlighted ? const Color(0xFFE65100) : const Color(0x88795548));
    final bevelColor = highlighted
        ? const Color(0xFFC47B00)
        : const Color(0x556D4C41);

    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[topCol, botCol],
        ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: effectiveBorder,
          width: highlighted ? 1.9 : 1.4,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: bevelColor,
            offset: const Offset(0, 2.5),
            blurRadius: 0,
          ),
          BoxShadow(
            color: highlighted
                ? const Color(0x36FFB300)
                : const Color(0x18261412),
            offset: const Offset(0, 4),
            blurRadius: highlighted ? 4 : 3,
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Embossed icon socket badge used to frame emojis or [SolvilleIcon]s in menus.
class SolvilleIconMedallion extends StatelessWidget {
  const SolvilleIconMedallion({
    super.key,
    required this.child,
    this.size = 42.0,
    this.radius,
    this.backgroundColor = SolvilleTheme.warmCream,
    this.borderColor = const Color(0x78795548),
    this.highlighted = false,
  });

  final Widget child;
  final double size;
  final double? radius;
  final Color backgroundColor;
  final Color borderColor;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final topCol = Color.lerp(backgroundColor, Colors.white, 0.55)!;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: radius == null ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: radius == null ? null : BorderRadius.circular(radius!),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[topCol, backgroundColor],
        ),
        border: Border.all(
          color: highlighted ? SolvilleTheme.sunGold : borderColor,
          width: highlighted ? 1.7 : 1.3,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: highlighted
                ? const Color(0x40FFCA28)
                : const Color(0x203E2723),
            offset: highlighted ? Offset.zero : const Offset(0, 1.5),
            blurRadius: highlighted ? 4 : 2.5,
          ),
        ],
      ),
      child: child,
    );
  }
}
