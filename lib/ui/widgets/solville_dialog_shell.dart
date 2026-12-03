import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/solville_theme.dart';
import 'solville_buttons.dart';

/// Shared carved-cedar & sunlit parchment dialog frame used across all Solville modals.
class SolvilleDialogShell extends StatelessWidget {
  const SolvilleDialogShell({
    super.key,
    required this.emoji,
    required this.title,
    required this.child,
    this.leadingIcon,
    this.trailing,
    this.footer,
    this.maxWidth = 660,
    this.maxHeight = 560,
    this.shrinkWrap = false,
  });

  final String emoji;
  final String title;
  final Widget? leadingIcon;
  final Widget? trailing;
  final Widget child;
  final Widget? footer;
  final double maxWidth;
  final double maxHeight;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final isCompact = screenSize.shortestSide < 600;
    final isCompactLandscape =
        screenSize.height < 440 && screenSize.width > screenSize.height;
    final safeMaxHeight = math.min(
      maxHeight,
      math.max(
        240.0,
        screenSize.height - (isCompactLandscape ? 12 : (isCompact ? 16 : 32)),
      ),
    );
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isCompact ? 10 : 16,
        vertical: isCompactLandscape ? 6 : (isCompact ? 8 : 16),
      ),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 195),
        curve: Curves.easeOutBack,
        builder: (context, t, dialogChild) {
          final opacity = t.clamp(0.0, 1.0);
          final scale = 0.94 + 0.06 * t;
          final dy = (1.0 - t) * 7.0;
          return Opacity(
            opacity: opacity,
            child: Transform.translate(
              offset: Offset(0, dy),
              child: Transform.scale(scale: scale, child: dialogChild),
            ),
          );
        },
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: maxWidth,
            maxHeight: safeMaxHeight,
          ),
          child: Container(
            padding: EdgeInsets.all(
              isCompactLandscape ? 3.0 : (isCompact ? 3.5 : 5.0),
            ),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: <double>[0.0, 0.14, 0.65, 1.0],
                colors: <Color>[
                  Color(0xFFB37B52),
                  Color(0xFF9C6846),
                  Color(0xFF7A4E32),
                  Color(0xFF5E3922),
                ],
              ),
              borderRadius: BorderRadius.circular(isCompactLandscape ? 22 : 26),
              border: Border.all(color: SolvilleTheme.cedarDark, width: 2.0),
              boxShadow: const <BoxShadow>[
                BoxShadow(
                  color: Color(0xFF3B2113),
                  offset: Offset(0, 4.5),
                  blurRadius: 0,
                ),
                BoxShadow(
                  color: Color(0x551A0D07),
                  offset: Offset(0, 12),
                  blurRadius: 24,
                ),
              ],
            ),
            child: CustomPaint(
              foregroundPainter: const _StorybookCornerFiligreePainter(),
              child: Container(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: <double>[0.0, 0.06, 1.0],
                    colors: <Color>[
                      Color(0xFFFFFFFF),
                      Color(0xFAFFFDF8),
                      Color(0xF5FFF4DE),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(
                    isCompactLandscape ? 19 : 21,
                  ),
                  border: Border.all(
                    color: const Color(0xFFD7B46A),
                    width: 1.6,
                  ),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x33FFE082),
                      blurRadius: 6,
                      spreadRadius: -1,
                    ),
                  ],
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: Column(
                    mainAxisSize:
                        shrinkWrap ? MainAxisSize.min : MainAxisSize.max,
                    children: <Widget>[
                      Container(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: <double>[0.0, 0.25, 1.0],
                            colors: <Color>[
                              Color(0xFFFFF8E6),
                              Color(0xFFFFF4D6),
                              Color(0xFFFFFDF6),
                            ],
                          ),
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(isCompactLandscape ? 17 : 19),
                          ),
                        ),
                        padding: EdgeInsets.fromLTRB(
                          isCompact ? 12 : 18,
                          isCompactLandscape ? 6 : (isCompact ? 9 : 12),
                          isCompact ? 10 : 12,
                          isCompactLandscape ? 6 : 8,
                        ),
                        child: Row(
                          children: <Widget>[
                            SolvilleIconMedallion(
                              size: isCompactLandscape
                                  ? 32
                                  : (isCompact ? 36 : 40),
                              highlighted: true,
                              child:
                                  leadingIcon ??
                                  Text(
                                    emoji,
                                    style: TextStyle(
                                      fontSize: isCompactLandscape ? 18 : 21,
                                    ),
                                  ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Semantics(
                                header: true,
                                child: Text(
                                  title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: SolvilleTheme.timberDark,
                                    fontSize: isCompactLandscape
                                        ? 16
                                        : (isCompact ? 17 : 19),
                                    fontWeight: FontWeight.w900,
                                    height: 1.15,
                                  ),
                                ),
                              ),
                            ),
                            if (trailing != null) ...<Widget>[
                              const SizedBox(width: 6),
                              Flexible(fit: FlexFit.loose, child: trailing!),
                              const SizedBox(width: 6),
                            ],
                            SolvilleIconButton(
                              tone: SolvilleButtonTone.coral,
                              icon: Icons.close_rounded,
                              borderRadius: isCompactLandscape
                                  ? 16
                                  : (isCompact ? 17 : 19),
                              size: isCompactLandscape
                                  ? 32
                                  : (isCompact ? 34 : 38),
                              iconSize: isCompactLandscape
                                  ? 16
                                  : (isCompact ? 17 : 19),
                              tooltip: MaterialLocalizations.of(
                                context,
                              ).closeButtonTooltip,
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        height: 1.2,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: <Color>[
                              Color(0x22FFD54F),
                              Color(0xBBFFD54F),
                              Color(0x22FFD54F),
                            ],
                          ),
                        ),
                      ),
                      Container(height: 1.3, color: const Color(0x3D6D4C41)),
                      if (shrinkWrap)
                        Flexible(child: child)
                      else
                        Expanded(child: child),
                      if (footer != null)
                        Container(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: <Color>[
                                Color(0xCCFFF6DF),
                                Color(0xEEFFEFC8),
                              ],
                            ),
                            borderRadius: BorderRadius.vertical(
                              bottom: Radius.circular(
                                isCompactLandscape ? 17 : 19,
                              ),
                            ),
                            border: const Border(
                              top: BorderSide(
                                color: Color(0x33795548),
                                width: 1.2,
                              ),
                            ),
                          ),
                          child: footer!,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StorybookCornerFiligreePainter extends CustomPainter {
  const _StorybookCornerFiligreePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final bracket = Paint()
      ..color = const Color(0xAAFFE082)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    const r = 18.0;
    const inset = 5.0;
    // Four golden filigree corner arcs
    canvas.drawArc(
      const Rect.fromLTWH(inset, inset, r * 2, r * 2),
      3.14159,
      1.5708,
      false,
      bracket,
    );
    canvas.drawArc(
      Rect.fromLTWH(size.width - inset - r * 2, inset, r * 2, r * 2),
      -1.5708,
      1.5708,
      false,
      bracket,
    );
    canvas.drawArc(
      Rect.fromLTWH(inset, size.height - inset - r * 2, r * 2, r * 2),
      1.5708,
      1.5708,
      false,
      bracket,
    );
    canvas.drawArc(
      Rect.fromLTWH(
        size.width - inset - r * 2,
        size.height - inset - r * 2,
        r * 2,
        r * 2,
      ),
      0.0,
      1.5708,
      false,
      bracket,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
