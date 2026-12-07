import 'package:flutter/material.dart';

import '../../data/services/walkthrough_progress_store.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/community_l10n.dart';
import '../../l10n/solville_l10n_extensions.dart';
import '../../l10n/walkthrough_l10n.dart';
import '../theme/solville_theme.dart';
import '../view_models/solville_controller.dart';
import '../widgets/mayor_sunny_guide_card.dart';
import '../widgets/solville_buttons.dart';
import '../widgets/solville_dialog_shell.dart';
import '../widgets/solville_icons.dart';
import 'feedback_modal.dart';

/// Visual quick-start loop diagram, keycap controls, and Save/New Game panel.
class HelpAndControlsModal extends StatelessWidget {
  const HelpAndControlsModal({super.key, required this.controller});

  final SolvilleController controller;

  Future<void> _confirmStartFresh(
    BuildContext context,
    AppLocalizations l10n,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => SolvilleDialogShell(
        emoji: '🌱',
        leadingIcon: const SolvilleIcon(
          kind: SolvilleIconKind.trowel,
          size: 20,
        ),
        title: l10n.helpStartFresh,
        maxWidth: 380,
        maxHeight: 280,
        shrinkWrap: true,
        footer: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              SolvilleButton(
                tone: SolvilleButtonTone.cream,
                compact: true,
                label: l10n.parentalGateCancel,
                onPressed: () => Navigator.of(dialogCtx).pop(false),
              ),
              const SizedBox(width: 8),
              SolvilleButton(
                tone: SolvilleButtonTone.coral,
                compact: true,
                icon: Icons.restart_alt_rounded,
                label: l10n.parentalGateContinue,
                onPressed: () => Navigator.of(dialogCtx).pop(true),
              ),
            ],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
          child: Text(
            l10n.helpSec5Title,
            style: const TextStyle(
              color: SolvilleTheme.timberDark,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
    if (confirmed == true) {
      await WalkthroughProgressStore().resetAll();
      await controller.resetNewFarm();
      if (context.mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isMobile = MediaQuery.sizeOf(context).shortestSide < 600;
    final hPad = isMobile ? 14.0 : 18.0;
    final keycaps =
        (isMobile ? l10n.helpTouchControls : l10n.helpPcControls).split('  •  ');
    final steps = <(SolvilleIconKind, String)>[
      (SolvilleIconKind.trowel, l10n.helpLoopStep1),
      (SolvilleIconKind.seeds, l10n.helpLoopStep2),
      (SolvilleIconKind.waterCan, l10n.helpLoopStep3),
      (SolvilleIconKind.marketStall, l10n.helpLoopStep4),
    ];

    return SolvilleDialogShell(
      emoji: '🌻',
      leadingIcon: const SolvilleIcon(
        kind: SolvilleIconKind.helpBook,
        size: 22,
      ),
      title: l10n.helpTitle,
      maxWidth: 620,
      maxHeight: 540,
      shrinkWrap: true,
      footer: Padding(
        padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 14),
        child: Wrap(
          spacing: 10,
          runSpacing: 8,
          alignment: WrapAlignment.end,
          children: <Widget>[
            SolvilleButton(
              key: const ValueKey<String>('help_send_feedback_btn'),
              tone: SolvilleButtonTone.amber,
              compact: true,
              icon: Icons.mail_outline_rounded,
              label: l10n.communitySendFeedbackBtn,
              onPressed: () {
                controller.playModalChime(opening: true);
                showDialog<void>(
                  context: context,
                  barrierColor: const Color(0x7A24160E),
                  builder: (_) => FeedbackModal(controller: controller),
                );
              },
            ),
            SolvilleButton(
              tone: SolvilleButtonTone.cream,
              compact: true,
              icon: Icons.school_rounded,
              label: l10n.helpReplayTutorial,
              onPressed: () async {
                await controller.replayTutorial();
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
            SolvilleButton(
              tone: SolvilleButtonTone.coral,
              compact: true,
              icon: Icons.restart_alt_rounded,
              label: l10n.helpStartFresh,
              onPressed: () => _confirmStartFresh(context, l10n),
            ),
            SolvilleButton(
              tone: SolvilleButtonTone.emerald,
              compact: true,
              icon: Icons.save_rounded,
              label: l10n.helpSaveNow,
              onPressed: () async {
                await controller.saveNow();
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
          ],
        ),
      ),
      child: ListView(
        shrinkWrap: true,
        padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 14),
        children: <Widget>[
          // Mayor Sunny warm welcome banner + Interactive Walkthrough launcher
          _MayorSunnyWelcomeBanner(
            l10n: l10n,
            isMobile: isMobile,
            onLaunchWalkthrough: () async {
              await controller.replayTutorial();
              if (context.mounted) Navigator.of(context).pop();
            },
          ),
          const SizedBox(height: 10),

          // Visual 4-step farm loop diagram
          SolvilleMenuCard(
            color: const Color(0xFFFFF8E1),
            radius: 16,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
            child: LayoutBuilder(
              builder: (context, constraints) {
                Widget buildStepCard(int idx) {
                  return SolvilleMenuCard(
                    color: SolvilleTheme.parchment,
                    radius: 12,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 7,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        SolvilleIconMedallion(
                          size: 32,
                          highlighted: true,
                          child: SolvilleIcon(kind: steps[idx].$1, size: 17),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          steps[idx].$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: SolvilleTheme.timberDark,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                const arrow = Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    '➜',
                    style: TextStyle(
                      color: Color(0xFFE65100),
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                    ),
                  ),
                );

                if (constraints.maxWidth >= 340) {
                  return Row(
                    children: <Widget>[
                      for (var i = 0; i < steps.length; i++) ...<Widget>[
                        Expanded(child: buildStepCard(i)),
                        if (i < steps.length - 1) arrow,
                      ],
                    ],
                  );
                }

                return Column(
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(child: buildStepCard(0)),
                        arrow,
                        Expanded(child: buildStepCard(1)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: <Widget>[
                        Expanded(child: buildStepCard(2)),
                        arrow,
                        Expanded(child: buildStepCard(3)),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),

          const SizedBox(height: 10),
          _TipBanner(
            emoji: '🍯',
            text: l10n.helpTipKettle,
            backgroundColor: const Color(0xFFE8F5E9),
            borderColor: const Color(0x6643A047),
          ),
          const SizedBox(height: 8),
          _TipBanner(
            emoji: '🎪',
            text: l10n.helpTipMarket,
            backgroundColor: const Color(0xFFE1F5FE),
            borderColor: const Color(0x660288D1),
          ),
          const SizedBox(height: 12),

          // Adaptive keycap / gesture controls strip
          Wrap(
            spacing: 7,
            runSpacing: 7,
            alignment: WrapAlignment.center,
            children: <Widget>[
              for (final cap in keycaps)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[Color(0xFFFFFFFF), Color(0xFFF6EAD0)],
                    ),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0x886D4C41),
                      width: 1.3,
                    ),
                    boxShadow: const <BoxShadow>[
                      BoxShadow(
                        color: Color(0xFFB8A98E),
                        offset: Offset(0, 2.5),
                        blurRadius: 0,
                      ),
                    ],
                  ),
                  child: Text(
                    cap,
                    style: const TextStyle(
                      color: SolvilleTheme.timberDark,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 12),
          _ProgressiveGuideSummaryCard(
            l10n: l10n,
            onboardingStep: controller.state.onboardingStep,
            claimedQuestsCount: controller.state.claimedQuestsCount,
          ),

          const SizedBox(height: 12),
          _FieldGuideExpander(
            l10n: l10n,
            isMobile: isMobile,
            onToggle: controller.playUiTap,
          ),
        ],
      ),
    );
  }
}

class _FieldGuideExpander extends StatefulWidget {
  const _FieldGuideExpander({
    required this.l10n,
    required this.isMobile,
    required this.onToggle,
  });

  final AppLocalizations l10n;
  final bool isMobile;
  final VoidCallback onToggle;

  @override
  State<_FieldGuideExpander> createState() => _FieldGuideExpanderState();
}

class _FieldGuideExpanderState extends State<_FieldGuideExpander> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    final sections = <(String, String)>[
      (l10n.helpSec1Title, l10n.helpSec1Body),
      (l10n.helpSec2Title, l10n.helpSec2Body),
      (l10n.helpSec3Title, l10n.helpSec3Body),
      (l10n.helpSec4Title, l10n.helpSec4Body),
      (l10n.helpSec5Title, l10n.helpSec5Body),
      (
        l10n.helpSec6Title,
        l10n.adaptiveHelpControlsBody(isMobile: widget.isMobile),
      ),
    ];

    return SolvilleMenuCard(
      color: SolvilleTheme.warmCream,
      radius: 14,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              widget.onToggle();
              setState(() => _expanded = !_expanded);
            },
            child: Row(
              children: <Widget>[
                const SolvilleIconMedallion(
                  size: 28,
                  child: Text('📖', style: TextStyle(fontSize: 15)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.helpSec1Title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: SolvilleTheme.timberDark,
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                SolvilleBadge(
                  label: '${sections.length}',
                  color: SolvilleTheme.parchment,
                  borderColor: const Color(0x55795548),
                  fontSize: 10.5,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  borderRadius: 7,
                ),
                const SizedBox(width: 4),
                Icon(
                  _expanded
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  color: SolvilleTheme.timberDark,
                ),
              ],
            ),
          ),
          if (_expanded) ...<Widget>[
            const Divider(height: 14),
            for (var i = 0; i < sections.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: 9),
              Text(
                sections[i].$1,
                style: const TextStyle(
                  color: SolvilleTheme.timberDark,
                  fontWeight: FontWeight.w900,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                sections[i].$2,
                style: TextStyle(
                  color: SolvilleTheme.timberDark.withValues(alpha: 0.85),
                  fontWeight: FontWeight.w600,
                  fontSize: 11.8,
                  height: 1.35,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _MayorSunnyWelcomeBanner extends StatelessWidget {
  const _MayorSunnyWelcomeBanner({
    required this.l10n,
    required this.isMobile,
    required this.onLaunchWalkthrough,
  });

  final AppLocalizations l10n;
  final bool isMobile;
  final VoidCallback onLaunchWalkthrough;

  @override
  Widget build(BuildContext context) {
    return SolvilleMenuCard(
      color: const Color(0xFFFFF8E1),
      borderColor: const Color(0xFFE65100),
      radius: 16,
      padding: EdgeInsets.symmetric(
        horizontal: isMobile ? 10 : 14,
        vertical: isMobile ? 9 : 11,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          MayorSunnyPortrait(
            size: isMobile ? 46 : 54,
            mood: MayorSunnyMood.welcoming,
          ),
          SizedBox(width: isMobile ? 10 : 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  l10n.walkthroughMayorName,
                  style: const TextStyle(
                    color: Color(0xFFE65100),
                    fontWeight: FontWeight.w900,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  l10n.walkthroughMayorGreeting,
                  style: TextStyle(
                    color: SolvilleTheme.timberDark.withValues(alpha: 0.9),
                    fontWeight: FontWeight.w600,
                    fontSize: isMobile ? 11.5 : 12.2,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 8),
                SolvilleButton(
                  key: const ValueKey<String>(
                    'help_interactive_walkthrough_btn',
                  ),
                  tone: SolvilleButtonTone.primary,
                  compact: true,
                  icon: Icons.play_circle_filled_rounded,
                  label: l10n.walkthroughLaunchBtn,
                  onPressed: onLaunchWalkthrough,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressiveGuideSummaryCard extends StatelessWidget {
  const _ProgressiveGuideSummaryCard({
    required this.l10n,
    required this.onboardingStep,
    required this.claimedQuestsCount,
  });

  final AppLocalizations l10n;
  final int onboardingStep;
  final int claimedQuestsCount;

  @override
  Widget build(BuildContext context) {
    final steps = l10n.walkthroughHelpSummarySteps;
    return SolvilleMenuCard(
      color: SolvilleTheme.warmCream,
      radius: 14,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Text('🗺️', style: TextStyle(fontSize: 15)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  l10n.walkthroughProgressSummaryTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: SolvilleTheme.timberDark,
                    fontWeight: FontWeight.w900,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          for (var i = 0; i < steps.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: 5),
            Builder(
              builder: (context) {
                final completed = i < 3
                    ? onboardingStep > i
                    : claimedQuestsCount >= 5;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(
                      completed
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 16,
                      color: completed
                          ? SolvilleTheme.meadowGreen
                          : SolvilleTheme.timberMuted,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            steps[i].$1,
                            style: const TextStyle(
                              color: SolvilleTheme.timberDark,
                              fontWeight: FontWeight.w800,
                              fontSize: 11.8,
                            ),
                          ),
                          Text(
                            steps[i].$2,
                            style: TextStyle(
                              color: SolvilleTheme.timberDark.withValues(
                                alpha: 0.8,
                              ),
                              fontWeight: FontWeight.w600,
                              fontSize: 11.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _TipBanner extends StatelessWidget {
  const _TipBanner({
    required this.emoji,
    required this.text,
    required this.backgroundColor,
    required this.borderColor,
  });

  final String emoji;
  final String text;
  final Color backgroundColor;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return SolvilleMenuCard(
      color: backgroundColor,
      borderColor: borderColor,
      radius: 13,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Row(
        children: <Widget>[
          SolvilleIconMedallion(
            size: 32,
            backgroundColor: Color.lerp(backgroundColor, Colors.white, 0.5)!,
            child: Text(emoji, style: const TextStyle(fontSize: 17)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: SolvilleTheme.timberDark,
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
