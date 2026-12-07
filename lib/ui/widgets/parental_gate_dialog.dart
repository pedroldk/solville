import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';
import '../theme/solville_theme.dart';
import 'solville_buttons.dart';
import 'solville_dialog_shell.dart';
import 'solville_icons.dart';

/// Shows the reusable kid-safe Grown-Up Check multiplication dialog and
/// runs [action] only when an adult solves the math prompt.
Future<bool> runWithParentalGate(
  BuildContext context,
  Future<void> Function() action, {
  int? fixedA,
  int? fixedB,
}) async {
  final passed = await showDialog<bool>(
    context: context,
    barrierColor: const Color(0x7A24160E),
    builder: (_) => ParentalGateDialog(fixedA: fixedA, fixedB: fixedB),
  );
  if (passed == true) {
    await action();
    return true;
  }
  return false;
}

/// Reusable kid-safe Grown-Up Check math gate dialog using Solville's
/// `parentalGate*` localized getters before launching external email or share
/// actions.
class ParentalGateDialog extends StatefulWidget {
  const ParentalGateDialog({super.key, this.fixedA, this.fixedB});

  final int? fixedA;
  final int? fixedB;

  @override
  State<ParentalGateDialog> createState() => _ParentalGateDialogState();
}

class _ParentalGateDialogState extends State<ParentalGateDialog> {
  late final int _a;
  late final int _b;
  final TextEditingController _answerController = TextEditingController();
  bool _showError = false;

  @override
  void initState() {
    super.initState();
    final rng = Random();
    _a = widget.fixedA ?? (6 + rng.nextInt(4)); // 6..9
    _b = widget.fixedB ?? (4 + rng.nextInt(6)); // 4..9
  }

  @override
  void dispose() {
    _answerController.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = int.tryParse(_answerController.text.trim());
    if (parsed == _a * _b) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _showError = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SolvilleDialogShell(
      emoji: '🔒',
      leadingIcon: const SolvilleIcon(kind: SolvilleIconKind.padlock, size: 22),
      title: l10n.parentalGateTitle,
      maxWidth: 420,
      maxHeight: 400,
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
              onPressed: () => Navigator.of(context).pop(false),
            ),
            const SizedBox(width: 8),
            SolvilleButton(
              tone: SolvilleButtonTone.emerald,
              compact: true,
              label: l10n.parentalGateContinue,
              onPressed: _submit,
            ),
          ],
        ),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              l10n.parentalGateSubtitle,
              style: const TextStyle(color: SolvilleTheme.timberDark),
            ),
            const SizedBox(height: 10),
            Text(
              l10n.parentalGateQuestion(_a, _b),
              key: const Key('parental_gate_question'),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: SolvilleTheme.timberDark,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('parental_gate_input'),
              controller: _answerController,
              keyboardType: TextInputType.number,
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.digitsOnly,
              ],
              autofocus: true,
              onChanged: (_) {
                if (_showError) {
                  setState(() => _showError = false);
                }
              },
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                hintText: l10n.parentalGateHint,
                errorText: _showError ? l10n.parentalGateWrong : null,
                isDense: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
