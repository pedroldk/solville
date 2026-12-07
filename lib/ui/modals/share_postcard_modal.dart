import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../data/services/community_bridge_service.dart';
import '../../domain/models/catalog.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/community_l10n.dart';
import '../../l10n/solville_l10n_extensions.dart';
import '../theme/solville_theme.dart';
import '../view_models/solville_controller.dart';
import '../widgets/parental_gate_dialog.dart';
import '../widgets/solville_buttons.dart';
import '../widgets/solville_dialog_shell.dart';
import '../widgets/solville_icons.dart';

/// Display mode for [SharePostcardModal].
enum SharePostcardMode { farmRecap, trophyShowcase }

/// Storybook Shareable Farm Postcard & Achievement Card modal.
///
/// Renders an illustrated [RepaintBoundary] postcard with the kid-safe Family
/// Farm Name, Day, Weather, Sols, Harvests, and Trophy badges, and supports
/// Grown-Up Check gated native sharing, clipboard copy, and optional PNG export.
class SharePostcardModal extends StatefulWidget {
  const SharePostcardModal({
    super.key,
    required this.controller,
    this.initialMode = SharePostcardMode.farmRecap,
    this.bridge,
  });

  final SolvilleController controller;
  final SharePostcardMode initialMode;
  final CommunityBridgeService? bridge;

  @override
  State<SharePostcardModal> createState() => _SharePostcardModalState();
}

class _SharePostcardModalState extends State<SharePostcardModal> {
  final GlobalKey _postcardBoundaryKey = GlobalKey(
    debugLabel: 'postcard_repaint_boundary',
  );
  final ScrollController _scrollController = ScrollController();
  late SharePostcardMode _mode;
  late final CommunityBridgeService _bridge;
  String? _statusMessage;
  bool _isSavingPng = false;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _bridge = widget.bridge ?? CommunityBridgeService();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _setStatus(String message) {
    setState(() => _statusMessage = message);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  String _buildShareText(AppLocalizations l10n) {
    final state = widget.controller.state;
    final farmName = l10n.familyFarmNamePreset(
      widget.controller.familyFarmNameIndex,
    );
    final unlockedDefs = SolvilleCatalog.trophies
        .where((t) => state.unlockedTrophies.contains(t.id))
        .toList();
    final totalTrophies = SolvilleCatalog.trophies.length;
    final badgesLine = unlockedDefs.isEmpty
        ? l10n.postcardNoTrophiesYet
        : unlockedDefs.take(6).map((t) => '${t.emoji} ${l10n.trophyTitle(t.id)}').join(' • ');

    final header = _mode == SharePostcardMode.trophyShowcase
        ? '🏆 $farmName — ${l10n.postcardTitle(trophyMode: true)}'
        : '🌻 $farmName — ${l10n.postcardTitle(trophyMode: false)}';

    return [
      header,
      '${l10n.postcardDayLabel(state.day)} • ${l10n.weatherLabel(state.weather)}',
      '☀️ ${state.coins} ${l10n.postcardSolsLabel} • 🧺 ${state.totalCratesHarvested} ${l10n.postcardHarvestsLabel} • 🏆 ${unlockedDefs.length}/$totalTrophies ${l10n.postcardTrophiesLabel}',
      badgesLine,
      '#Solville',
    ].join('\n');
  }

  Future<void> _copyText(AppLocalizations l10n) async {
    widget.controller.playUiTap();
    await _bridge.copyToClipboard(_buildShareText(l10n));
    if (!mounted) return;
    _setStatus(l10n.postcardCopiedStatus);
  }

  Future<void> _sharePostcard(AppLocalizations l10n) async {
    widget.controller.playUiTap();
    final text = _buildShareText(l10n);
    final farmName = l10n.familyFarmNamePreset(
      widget.controller.familyFarmNameIndex,
    );
    await runWithParentalGate(context, () async {
      final res = await _bridge.shareText(
        text: text,
        subject: 'Solville — $farmName',
      );
      if (!mounted) return;
      _setStatus(
        res.method == CommunityDeliveryMethod.nativeShare
            ? l10n.postcardSharedNativeStatus
            : l10n.postcardCopiedStatus,
      );
    });
  }

  Future<void> _savePng(AppLocalizations l10n) async {
    if (_isSavingPng) return;
    widget.controller.playUiTap();
    setState(() => _isSavingPng = true);
    try {
      Uint8List pngBytes = Uint8List(0);
      final renderObject =
          _postcardBoundaryKey.currentContext?.findRenderObject();
      if (renderObject is RenderRepaintBoundary) {
        final image = await renderObject.toImage(pixelRatio: 2.0);
        try {
          final byteData = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          if (byteData != null) {
            pngBytes = byteData.buffer.asUint8List();
          }
        } finally {
          image.dispose();
        }
      }

      final day = widget.controller.state.day;
      final res = await _bridge.savePostcardPng(
        pngBytes: pngBytes,
        fileName: 'solville_postcard_day_$day.png',
        fallbackText: _buildShareText(l10n),
      );
      if (!mounted) return;
      if (res.method == CommunityDeliveryMethod.savedFile &&
          res.savedFilePath != null) {
        _setStatus(l10n.postcardSavedPngStatus(res.savedFilePath!));
      } else {
        _setStatus(l10n.postcardSaveUnavailableStatus);
      }
    } finally {
      if (mounted) {
        setState(() => _isSavingPng = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context);
        final isMobile = MediaQuery.sizeOf(context).shortestSide < 600;
        final hPad = isMobile ? 14.0 : 18.0;
        final isTrophy = _mode == SharePostcardMode.trophyShowcase;

        return SolvilleDialogShell(
          emoji: isTrophy ? '🏆' : '📮',
          leadingIcon: isTrophy
              ? const SolvilleIcon(kind: SolvilleIconKind.trophy, size: 22)
              : null,
          title: l10n.postcardTitle(trophyMode: isTrophy),
          maxWidth: 520,
          maxHeight: 620,
          shrinkWrap: true,
          footer: Padding(
            padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: <Widget>[
                SolvilleButton(
                  tone: SolvilleButtonTone.cream,
                  compact: true,
                  icon: Icons.copy_rounded,
                  label: l10n.postcardCopyTextBtn,
                  onPressed: () => _copyText(l10n),
                ),
                if (_bridge.supportsPngExport || !kIsWeb)
                  SolvilleButton(
                    tone: SolvilleButtonTone.sky,
                    compact: true,
                    icon: Icons.download_rounded,
                    label: l10n.postcardSavePngBtn,
                    onPressed: _isSavingPng ? null : () => _savePng(l10n),
                  ),
                SolvilleButton(
                  tone: SolvilleButtonTone.primary,
                  compact: true,
                  icon: Icons.share_rounded,
                  label: l10n.postcardShareBtn,
                  onPressed: () => _sharePostcard(l10n),
                ),
              ],
            ),
          ),
          child: SingleChildScrollView(
            controller: _scrollController,
            padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: <Widget>[
                  SolvilleChip(
                    selected: _mode == SharePostcardMode.farmRecap,
                    label: l10n.postcardModeFarmLabel,
                    fontSize: 12,
                    onTap: () {
                      widget.controller.playUiTap();
                      setState(() => _mode = SharePostcardMode.farmRecap);
                    },
                  ),
                  SolvilleChip(
                    selected: _mode == SharePostcardMode.trophyShowcase,
                    label: l10n.postcardModeTrophyLabel,
                    fontSize: 12,
                    onTap: () {
                      widget.controller.playUiTap();
                      setState(() => _mode = SharePostcardMode.trophyShowcase);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
              RepaintBoundary(
                key: _postcardBoundaryKey,
                child: _PostcardArtwork(
                  controller: widget.controller,
                  mode: _mode,
                ),
              ),
              if (_statusMessage != null) ...<Widget>[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F5E9),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFF43A047),
                      width: 1.4,
                    ),
                  ),
                  child: Text(
                    _statusMessage!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFF1B5E20),
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ],
            ),
          ),
        );
      },
    );
  }
}

class _PostcardArtwork extends StatelessWidget {
  const _PostcardArtwork({
    required this.controller,
    required this.mode,
  });

  final SolvilleController controller;
  final SharePostcardMode mode;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = controller.state;
    final farmName = l10n.familyFarmNamePreset(controller.familyFarmNameIndex);
    final unlockedDefs = SolvilleCatalog.trophies
        .where((t) => state.unlockedTrophies.contains(t.id))
        .toList();
    final totalTrophies = SolvilleCatalog.trophies.length;
    final isTrophyMode = mode == SharePostcardMode.trophyShowcase;

    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color(0xFFFFD54F),
            Color(0xFFFFB300),
            Color(0xFF43A047),
            Color(0xFF0288D1),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: SolvilleTheme.cedarDark, width: 1.8),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x283E2723),
            offset: Offset(0, 4),
            blurRadius: 6,
          ),
        ],
      ),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isTrophyMode
                ? const <Color>[Color(0xFFFFFBF0), Color(0xFFFFF0C2)]
                : const <Color>[Color(0xFFFFFDF7), Color(0xFFEAF7EB)],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFD7B46A), width: 1.4),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                SolvilleIconMedallion(
                  size: 40,
                  highlighted: true,
                  backgroundColor: const Color(0xFFFFECB3),
                  child: Text(
                    isTrophyMode ? '🏆' : '🏡',
                    style: const TextStyle(fontSize: 21),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        farmName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: SolvilleTheme.timberDark,
                          fontWeight: FontWeight.w900,
                          fontSize: 16.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${l10n.postcardDayLabel(state.day)} • ${l10n.weatherLabel(state.weather)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: SolvilleTheme.timberDark.withValues(alpha: 0.78),
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                if (controller.familyModeEnabled)
                  SolvilleBadge(
                    label: l10n.familyModeActiveBadge,
                    color: const Color(0xFFE8F5E9),
                    borderColor: const Color(0xFF43A047),
                    textColor: const Color(0xFF1B5E20),
                    fontSize: 10.5,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, constraints) {
                final stats = <Widget>[
                  _PostcardStatChip(
                    emoji: '☀️',
                    value: '${state.coins}',
                    label: l10n.postcardSolsLabel,
                  ),
                  _PostcardStatChip(
                    emoji: '🧺',
                    value: '${state.totalCratesHarvested}',
                    label: l10n.postcardHarvestsLabel,
                  ),
                  _PostcardStatChip(
                    emoji: '🏆',
                    value: '${unlockedDefs.length}/$totalTrophies',
                    label: l10n.postcardTrophiesLabel,
                  ),
                ];
                if (constraints.maxWidth < 260) {
                  return Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    children: stats,
                  );
                }
                return Row(
                  children: <Widget>[
                    for (var i = 0; i < stats.length; i++) ...<Widget>[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(child: stats[i]),
                    ],
                  ],
                );
              },
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: SolvilleTheme.recessedSlotDecoration(
                radius: 12,
                color: const Color(0xFFFDF3DC),
              ),
              child: unlockedDefs.isEmpty
                  ? Text(
                      l10n.postcardNoTrophiesYet,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: SolvilleTheme.timberDark.withValues(alpha: 0.78),
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    )
                  : Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      children: <Widget>[
                        for (final t in unlockedDefs.take(isTrophyMode ? 8 : 4))
                          SolvilleBadge(
                            label: '${t.emoji} ${l10n.trophyTitle(t.id)}',
                            color: const Color(0xFFFFF8E1),
                            borderColor: const Color(0xFFD98200),
                            fontSize: 11,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                          ),
                      ],
                    ),
            ),
            const SizedBox(height: 8),
            Text(
              '🌻 Solville • ${l10n.homesteadJournalIsle(state.gridSize)}',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: SolvilleTheme.timberDark.withValues(alpha: 0.65),
                fontWeight: FontWeight.w800,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PostcardStatChip extends StatelessWidget {
  const _PostcardStatChip({
    required this.emoji,
    required this.value,
    required this.label,
  });

  final String emoji;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: SolvilleTheme.cardDecoration(
        color: SolvilleTheme.parchment,
        radius: 12,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            '$emoji $value',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: SolvilleTheme.timberDark,
              fontWeight: FontWeight.w900,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: SolvilleTheme.timberDark.withValues(alpha: 0.72),
              fontWeight: FontWeight.w700,
              fontSize: 10.5,
            ),
          ),
        ],
      ),
    );
  }
}
