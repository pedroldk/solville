import 'package:flutter/material.dart';

import '../../data/services/family_preferences_service.dart';
import '../../domain/models/catalog.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/community_l10n.dart';
import '../../l10n/solville_l10n_extensions.dart';
import '../theme/solville_theme.dart';
import '../view_models/solville_controller.dart';
import '../widgets/solville_buttons.dart';
import '../widgets/solville_dialog_shell.dart';
import '../widgets/solville_icons.dart';
import 'feedback_modal.dart';
import 'share_postcard_modal.dart';

/// Cozy Soundscape & Sunlit Homestead modal (opened from the top Audio button
/// or by tapping the Farmhouse in the 2.5D isometric diorama).
class HomesteadAndAudioModal extends StatelessWidget {
  const HomesteadAndAudioModal({super.key, required this.controller});

  final SolvilleController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context);
        final isMobile = MediaQuery.sizeOf(context).shortestSide < 600;
        final state = controller.state;
        final pctVol = (controller.bgmVolume * 100).round();
        final hPad = isMobile ? 14.0 : 18.0;

        return SolvilleDialogShell(
          emoji: '🏡',
          leadingIcon: const SolvilleIcon(
            kind: SolvilleIconKind.farmhouse,
            size: 22,
          ),
          title: l10n.homesteadTitle,
          maxWidth: 580,
          maxHeight: 620,
          shrinkWrap: true,
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 16),
            children: <Widget>[
              // 1. Soothing Background Soundscape Card
              SolvilleMenuCard(
                color: SolvilleTheme.warmCream,
                radius: 16,
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const SolvilleIconMedallion(
                          size: 34,
                          highlighted: true,
                          child: SolvilleIcon(
                            kind: SolvilleIconKind.musicLullaby,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            l10n.homesteadSoundscapeHeading,
                            style: const TextStyle(
                              color: SolvilleTheme.timberDark,
                              fontWeight: FontWeight.w900,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      l10n.adaptiveSoundscapeSubtitle(isMobile: isMobile),
                      style: TextStyle(
                        fontSize: 12.2,
                        fontWeight: FontWeight.w600,
                        color: SolvilleTheme.timberDark.withValues(alpha: 0.8),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        for (final track in BgmTrack.values)
                          SolvilleChip(
                            selected: controller.bgmTrack == track,
                            label: l10n.bgmTrackLabel(track),
                            fontSize: 12.5,
                            onTap: () => controller.setBgmTrack(track),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
                      decoration: SolvilleTheme.recessedSlotDecoration(
                        radius: 12,
                        color: const Color(0xFFF5E9D0),
                      ),
                      child: Column(
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Icon(
                                controller.bgmTrack == BgmTrack.off ||
                                        pctVol == 0
                                    ? Icons.volume_off_rounded
                                    : Icons.music_note_rounded,
                                size: 18,
                                color: SolvilleTheme.timberDark,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  l10n.homesteadAmbienceVolume,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: SolvilleTheme.timberDark,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SolvilleBadge(
                                label: '$pctVol%',
                                color: SolvilleTheme.parchment,
                                fontSize: 12,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                borderRadius: 9,
                              ),
                            ],
                          ),
                          SliderTheme(
                            data: Theme.of(context).sliderTheme.copyWith(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                            ),
                            child: Slider(
                              value: controller.bgmVolume,
                              min: 0.0,
                              max: 1.0,
                              activeColor: controller.bgmTrack == BgmTrack.off
                                  ? SolvilleTheme.timberBorder
                                  : SolvilleTheme.terracotta,
                              onChanged: controller.setBgmVolume,
                            ),
                          ),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            activeTrackColor: SolvilleTheme.meadowGreen,
                            title: Text(
                              l10n.homesteadSfxTitle,
                              style: const TextStyle(
                                color: SolvilleTheme.timberDark,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                            subtitle: Text(
                              l10n.homesteadSfxSubtitle,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: SolvilleTheme.timberDark.withValues(
                                  alpha: 0.76,
                                ),
                              ),
                            ),
                            value: controller.sfxEnabled,
                            onChanged: (_) => controller.toggleSfx(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 2. Homestead Farm Journal Summary
              SolvilleMenuCard(
                color: const Color(0xFFFFF8E1),
                radius: 16,
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const SolvilleIconMedallion(
                          size: 32,
                          backgroundColor: Color(0xFFFFECB3),
                          child: Text('📖', style: TextStyle(fontSize: 17)),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            l10n.homesteadJournalHeading,
                            style: const TextStyle(
                              color: SolvilleTheme.timberDark,
                              fontWeight: FontWeight.w900,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 7,
                      children: <Widget>[
                        _JournalBadge(
                          label: l10n.homesteadJournalDay(
                            state.day,
                            l10n.weatherLabel(state.weather),
                          ),
                        ),
                        _JournalBadge(
                          label: l10n.homesteadJournalIsle(state.gridSize),
                        ),
                        _JournalBadge(
                          label: l10n.homesteadJournalCoins(
                            state.lifetimeCoinsEarned,
                          ),
                        ),
                        _JournalBadge(
                          label: l10n.homesteadJournalCrates(
                            state.totalCratesHarvested,
                          ),
                        ),
                        _JournalBadge(
                          label: l10n.homesteadJournalCharm(
                            (state.charmBonus * 100).round(),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.end,
                        children: <Widget>[
                          SolvilleButton(
                            tone: SolvilleButtonTone.amber,
                            compact: true,
                            label: l10n.homesteadRestNextMorning,
                            onPressed: () {
                              Navigator.of(context).pop();
                              controller.restToNextMorning();
                            },
                          ),
                          SolvilleButton(
                            tone: SolvilleButtonTone.emerald,
                            compact: true,
                            icon: Icons.save_rounded,
                            label: l10n.homesteadSaveFarm,
                            onPressed: () async {
                              await controller.saveNow();
                              if (context.mounted) {
                                Navigator.of(context).pop();
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 3. Language Selector Card
              SolvilleMenuCard(
                color: SolvilleTheme.warmCream,
                radius: 16,
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const SolvilleIconMedallion(
                          size: 32,
                          child: Text('🌐', style: TextStyle(fontSize: 17)),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            l10n.homesteadLanguageHeading,
                            style: const TextStyle(
                              color: SolvilleTheme.timberDark,
                              fontWeight: FontWeight.w900,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      l10n.homesteadLanguageSubtitle,
                      style: TextStyle(
                        fontSize: 12.2,
                        fontWeight: FontWeight.w600,
                        color: SolvilleTheme.timberDark.withValues(alpha: 0.8),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        SolvilleChip(
                          selected: controller.appLocale == null,
                          label: l10n.languageSystem,
                          fontSize: 12,
                          onTap: () => controller.setAppLocale(null),
                        ),
                        for (final loc in SolvilleLocaleHelper.selectableLocales)
                          SolvilleChip(
                            selected: controller.appLocale == loc,
                            label: _localeLabel(l10n, loc),
                            fontSize: 12,
                            onTap: () => controller.setAppLocale(loc),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 4. Cozy Family Mode, Kid-Safe Farm Name & Community Card
              SolvilleMenuCard(
                color: const Color(0xFFEAF7EB),
                borderColor: controller.familyModeEnabled
                    ? const Color(0xFF43A047)
                    : null,
                highlighted: controller.familyModeEnabled,
                radius: 16,
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const SolvilleIconMedallion(
                          size: 32,
                          backgroundColor: Color(0xFFC8E6C9),
                          child: Text('👨‍👩‍👧‍👦', style: TextStyle(fontSize: 16)),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            l10n.familyModeHeading,
                            style: const TextStyle(
                              color: SolvilleTheme.timberDark,
                              fontWeight: FontWeight.w900,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      activeTrackColor: SolvilleTheme.meadowGreen,
                      title: Text(
                        l10n.familyModeToggleTitle,
                        style: const TextStyle(
                          color: SolvilleTheme.timberDark,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                      subtitle: Text(
                        l10n.familyModeToggleSubtitle,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: SolvilleTheme.timberDark.withValues(alpha: 0.78),
                        ),
                      ),
                      value: controller.familyModeEnabled,
                      onChanged: controller.setFamilyMode,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.familyFarmNameHeading,
                      style: const TextStyle(
                        color: SolvilleTheme.timberDark,
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: <Widget>[
                        for (
                          var i = 0;
                          i < FamilyPreferencesService.farmNameCount;
                          i++
                        )
                          SolvilleChip(
                            selected: controller.familyFarmNameIndex == i,
                            selectedTone: SolvilleButtonTone.emerald,
                            label: l10n.familyFarmNamePreset(i),
                            fontSize: 11.5,
                            onTap: () => controller.setFamilyFarmName(i),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: controller.toggleDailyFamilyActivity,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: SolvilleTheme.recessedSlotDecoration(
                          radius: 12,
                          color: controller.isDailyFamilyActivityCompleted
                              ? const Color(0xFFDCEFD8)
                              : const Color(0xFFF6EAD0),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Padding(
                              padding: const EdgeInsets.only(top: 1),
                              child: Text(
                                controller.isDailyFamilyActivityCompleted
                                    ? '✅'
                                    : '🌱',
                                style: const TextStyle(fontSize: 16),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    l10n.familyTogetherHeading,
                                    style: const TextStyle(
                                      color: SolvilleTheme.timberDark,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 12,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    l10n.familyTogetherPrompt(
                                      controller.dailyFamilyActivityPromptIndex,
                                    ),
                                    style: TextStyle(
                                      color: SolvilleTheme.timberDark.withValues(
                                        alpha: 0.82,
                                      ),
                                      fontWeight: FontWeight.w700,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  SolvilleBadge(
                                    label:
                                        controller.isDailyFamilyActivityCompleted
                                        ? l10n.familyTogetherDoneLabel
                                        : l10n.familyTogetherTapHint,
                                    color:
                                        controller.isDailyFamilyActivityCompleted
                                        ? const Color(0xFFE8F5E9)
                                        : SolvilleTheme.parchment,
                                    borderColor:
                                        controller.isDailyFamilyActivityCompleted
                                        ? const Color(0xFF43A047)
                                        : const Color(0x78795548),
                                    fontSize: 10.5,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.end,
                      children: <Widget>[
                        SolvilleButton(
                          tone: SolvilleButtonTone.sky,
                          compact: true,
                          icon: Icons.share_rounded,
                          label: l10n.communitySharePostcardBtn,
                          onPressed: () {
                            controller.playModalChime(opening: true);
                            showDialog<void>(
                              context: context,
                              barrierColor: const Color(0x7A24160E),
                              builder: (_) => SharePostcardModal(
                                controller: controller,
                              ),
                            );
                          },
                        ),
                        SolvilleButton(
                          tone: SolvilleButtonTone.amber,
                          compact: true,
                          icon: Icons.mail_outline_rounded,
                          label: l10n.communitySendFeedbackBtn,
                          onPressed: () {
                            controller.playModalChime(opening: true);
                            showDialog<void>(
                              context: context,
                              barrierColor: const Color(0x7A24160E),
                              builder: (_) => FeedbackModal(
                                controller: controller,
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _localeLabel(AppLocalizations l10n, Locale locale) {
    return switch ((locale.languageCode, locale.countryCode)) {
      ('en', 'GB') => l10n.languageEnGb,
      ('en', _) => l10n.languageEnUs,
      ('pt', _) => l10n.languagePtPt,
      ('fr', _) => l10n.languageFr,
      ('es', _) => l10n.languageEs,
      ('de', _) => l10n.languageDe,
      _ => locale.toLanguageTag(),
    };
  }
}

class _JournalBadge extends StatelessWidget {
  const _JournalBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: SolvilleTheme.recessedSlotDecoration(
        radius: 11,
        color: SolvilleTheme.parchment,
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: SolvilleTheme.timberDark,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}
