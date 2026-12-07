import 'package:flutter/material.dart';

import '../../data/services/community_bridge_service.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/community_l10n.dart';
import '../theme/solville_theme.dart';
import '../view_models/solville_controller.dart';
import '../widgets/parental_gate_dialog.dart';
import '../widgets/solville_buttons.dart';
import '../widgets/solville_dialog_shell.dart';

/// Tactile storybook Feedback & Suggestions modal.
///
/// Respects Solville's strict zero-tracking privacy policy: nothing is ever
/// transmitted silently in the background. Users explicitly review the text
/// and pass a Grown-Up Check before opening their local email app or copying
/// their feedback draft to the clipboard.
class FeedbackModal extends StatefulWidget {
  const FeedbackModal({
    super.key,
    required this.controller,
    this.bridge,
  });

  final SolvilleController controller;
  final CommunityBridgeService? bridge;

  @override
  State<FeedbackModal> createState() => _FeedbackModalState();
}

class _FeedbackModalState extends State<FeedbackModal> {
  FeedbackMood _mood = FeedbackMood.idea;
  FeedbackTopic _topic = FeedbackTopic.gameplay;
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  late final CommunityBridgeService _bridge;

  String? _statusMessage;
  bool _statusIsWarning = false;

  @override
  void initState() {
    super.initState();
    _bridge = widget.bridge ?? CommunityBridgeService();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  void _setStatus(String message, {required bool isWarning}) {
    setState(() {
      _statusMessage = message;
      _statusIsWarning = isWarning;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  String _diagnosticsSummary(AppLocalizations l10n) {
    final day = widget.controller.state.day;
    final familyTag = widget.controller.familyModeEnabled ? ' | Family Mode' : '';
    return 'v${CommunityBridgeService.appVersionLabel} | ${_bridge.platformSummary} | ${l10n.postcardDayLabel(day)}$familyTag';
  }

  String _buildEmailSubject(AppLocalizations l10n) {
    final moodText = l10n.feedbackMoodLabel(_mood);
    final topicText = l10n.feedbackTopicLabel(_topic);
    return '[Solville Feedback] $moodText - $topicText';
  }

  String _buildFormattedBody(AppLocalizations l10n) {
    final message = _messageController.text.trim();
    return [
      'Type: ${l10n.feedbackMoodLabel(_mood)}',
      'Topic: ${l10n.feedbackTopicLabel(_topic)}',
      'Snapshot: ${_diagnosticsSummary(l10n)}',
      '',
      message,
    ].join('\n');
  }

  Future<void> _copyFeedback(AppLocalizations l10n) async {
    if (_messageController.text.trim().isEmpty) {
      _setStatus(l10n.feedbackEmptyWarning, isWarning: true);
      return;
    }
    widget.controller.playUiTap();
    await _bridge.copyToClipboard(
      '${_buildEmailSubject(l10n)}\n\n${_buildFormattedBody(l10n)}',
    );
    if (!mounted) return;
    _setStatus(l10n.feedbackCopiedStatus, isWarning: false);
  }

  Future<void> _sendViaEmail(AppLocalizations l10n) async {
    if (_messageController.text.trim().isEmpty) {
      _setStatus(l10n.feedbackEmptyWarning, isWarning: true);
      return;
    }
    widget.controller.playUiTap();
    await runWithParentalGate(context, () async {
      final res = await _bridge.sendFeedbackEmail(
        subject: _buildEmailSubject(l10n),
        body: _buildFormattedBody(l10n),
      );
      if (!mounted) return;
      _setStatus(
        res.method == CommunityDeliveryMethod.emailApp
            ? l10n.feedbackEmailLaunchedStatus
            : l10n.feedbackEmailFallbackStatus,
        isWarning: false,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isMobile = MediaQuery.sizeOf(context).shortestSide < 600;
    final hPad = isMobile ? 14.0 : 18.0;

    return SolvilleDialogShell(
      emoji: '💌',
      title: l10n.feedbackTitle,
      maxWidth: 540,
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
              label: l10n.feedbackCopyBtn,
              onPressed: () => _copyFeedback(l10n),
            ),
            SolvilleButton(
              tone: SolvilleButtonTone.emerald,
              compact: true,
              icon: Icons.mail_outline_rounded,
              label: l10n.feedbackSendEmailBtn,
              onPressed: () => _sendViaEmail(l10n),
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
          Text(
            l10n.feedbackSubtitle,
            style: TextStyle(
              fontSize: 12.2,
              fontWeight: FontWeight.w600,
              color: SolvilleTheme.timberDark.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 10),
          SolvilleMenuCard(
            color: SolvilleTheme.warmCream,
            radius: 15,
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  l10n.feedbackMoodHeading,
                  style: const TextStyle(
                    color: SolvilleTheme.timberDark,
                    fontWeight: FontWeight.w900,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final mood in FeedbackMood.values)
                      SolvilleChip(
                        selected: _mood == mood,
                        label: l10n.feedbackMoodLabel(mood),
                        fontSize: 12,
                        onTap: () {
                          widget.controller.playUiTap();
                          setState(() => _mood = mood);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.feedbackTopicHeading,
                  style: const TextStyle(
                    color: SolvilleTheme.timberDark,
                    fontWeight: FontWeight.w900,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final topic in FeedbackTopic.values)
                      SolvilleChip(
                        selected: _topic == topic,
                        selectedTone: SolvilleButtonTone.emerald,
                        label: l10n.feedbackTopicLabel(topic),
                        fontSize: 12,
                        onTap: () {
                          widget.controller.playUiTap();
                          setState(() => _topic = topic);
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            l10n.feedbackMessageLabel,
            style: const TextStyle(
              color: SolvilleTheme.timberDark,
              fontWeight: FontWeight.w900,
              fontSize: 13.5,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            key: const Key('feedback_message_input'),
            controller: _messageController,
            minLines: 2,
            maxLines: 4,
            maxLength: 600,
            onChanged: (_) {
              if (_statusIsWarning && _statusMessage != null) {
                setState(() {
                  _statusMessage = null;
                  _statusIsWarning = false;
                });
              }
            },
            decoration: InputDecoration(
              hintText: l10n.feedbackMessageHint,
              isDense: true,
              counterStyle: TextStyle(
                fontSize: 11,
                color: SolvilleTheme.timberDark.withValues(alpha: 0.65),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: SolvilleTheme.recessedSlotDecoration(
              radius: 12,
              color: const Color(0xFFF5E9D0),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  l10n.feedbackDiagnosticsHeading,
                  style: const TextStyle(
                    color: SolvilleTheme.timberDark,
                    fontWeight: FontWeight.w800,
                    fontSize: 11.5,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _diagnosticsSummary(l10n),
                  style: TextStyle(
                    color: SolvilleTheme.timberDark.withValues(alpha: 0.8),
                    fontWeight: FontWeight.w700,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          if (_statusMessage != null) ...<Widget>[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _statusIsWarning
                    ? const Color(0xFFFFEBEE)
                    : const Color(0xFFE8F5E9),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _statusIsWarning
                      ? const Color(0xFFD84315)
                      : const Color(0xFF43A047),
                  width: 1.4,
                ),
              ),
              child: Text(
                _statusMessage!,
                style: TextStyle(
                  color: _statusIsWarning
                      ? const Color(0xFFBF360C)
                      : const Color(0xFF1B5E20),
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
  }
}
