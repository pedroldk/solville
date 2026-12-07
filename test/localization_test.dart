import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solville/data/services/cozy_sound_service.dart';
import 'package:solville/domain/models/grid_pos.dart';
import 'package:solville/l10n/app_localizations.dart';
import 'package:solville/l10n/solville_l10n_extensions.dart';
import 'package:solville/main.dart';
import 'package:solville/ui/view_models/solville_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('SolvilleLocaleHelper resolution & serialization', () {
    test('resolves all 6 target locales accurately', () {
      expect(
        SolvilleLocaleHelper.resolveLocale(
          const Locale('en', 'US'),
          AppLocalizations.supportedLocales,
        ),
        equals(const Locale('en', 'US')),
      );
      expect(
        SolvilleLocaleHelper.resolveLocale(
          const Locale('en', 'GB'),
          AppLocalizations.supportedLocales,
        ),
        equals(const Locale('en', 'GB')),
      );
      expect(
        SolvilleLocaleHelper.resolveLocale(
          const Locale('pt', 'PT'),
          AppLocalizations.supportedLocales,
        ),
        equals(const Locale('pt', 'PT')),
      );
      expect(
        SolvilleLocaleHelper.resolveLocale(
          const Locale('pt'),
          AppLocalizations.supportedLocales,
        ),
        equals(const Locale('pt', 'PT')),
      );
      expect(
        SolvilleLocaleHelper.resolveLocale(
          const Locale('fr', 'FR'),
          AppLocalizations.supportedLocales,
        ),
        equals(const Locale('fr')),
      );
      expect(
        SolvilleLocaleHelper.resolveLocale(
          const Locale('es', 'ES'),
          AppLocalizations.supportedLocales,
        ),
        equals(const Locale('es')),
      );
      expect(
        SolvilleLocaleHelper.resolveLocale(
          const Locale('de', 'DE'),
          AppLocalizations.supportedLocales,
        ),
        equals(const Locale('de')),
      );
    });

    test('round-trips storage codes', () {
      for (final loc in SolvilleLocaleHelper.selectableLocales) {
        final code = SolvilleLocaleHelper.toStorageCode(loc);
        expect(SolvilleLocaleHelper.parseLocaleCode(code), equals(loc));
      }
      expect(SolvilleLocaleHelper.toStorageCode(null), isNull);
      expect(SolvilleLocaleHelper.parseLocaleCode(null), isNull);
    });
  });

  group('Multi-language UI & in-game switching', () {
    testWidgets(
      'switches between US English, British English, PT-PT, French, Spanish, and German and persists choice',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = SolvilleController(
          soundService: CozySoundService(silentPlatformOutput: true),
        );
        await controller.initialize();

        await tester.pumpWidget(SolvilleApp(controller: controller));
        await tester.pump(const Duration(milliseconds: 50));

        // 1. Default US English
        expect(find.text('Shop'), findsOneWidget);
        expect(find.text('Lullaby'), findsOneWidget);

        await tester.tap(find.text('Lullaby'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        final dialogScrollable = find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.text('🌐 Language'),
          140,
          scrollable: dialogScrollable,
        );
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text('🌐 Language'), findsOneWidget);

        Future<void> switchLocaleAndVerify({
          required String chipLabel,
          required Locale expectedLocale,
          required String expectedSaveLabel,
          String? expectedTitle,
          String? expectedShopLabel,
        }) async {
          await tester.scrollUntilVisible(
            find.text(chipLabel),
            120,
            scrollable: dialogScrollable,
          );
          await tester.pump();
          await tester.tap(find.text(chipLabel));
          await tester.pump(const Duration(milliseconds: 50));
          expect(controller.appLocale, equals(expectedLocale));
          if (expectedTitle != null) {
            expect(find.text(expectedTitle), findsOneWidget);
          }
          if (expectedShopLabel != null) {
            expect(find.text(expectedShopLabel), findsOneWidget);
          }
          if (find.text(expectedSaveLabel).evaluate().isEmpty) {
            final offstageSave = find.text(
              expectedSaveLabel,
              skipOffstage: false,
            );
            if (offstageSave.evaluate().isNotEmpty) {
              await tester.ensureVisible(offstageSave);
              await tester.pump();
            } else {
              await tester.scrollUntilVisible(
                find.text(expectedSaveLabel),
                -120,
                scrollable: dialogScrollable,
              );
              await tester.pump();
            }
          }
          expect(find.text(expectedSaveLabel), findsOneWidget);
        }

        // 2. Switch to British English (en_GB)
        await switchLocaleAndVerify(
          chipLabel: '🇬🇧 English (UK)',
          expectedLocale: const Locale('en', 'GB'),
          expectedTitle: 'Sunlit Homestead & Cosy Soundscape',
          expectedSaveLabel: 'Save Farm',
        );

        // 3. Switch to European Portuguese (pt_PT)
        await switchLocaleAndVerify(
          chipLabel: '🇵🇹 Português (PT)',
          expectedLocale: const Locale('pt', 'PT'),
          expectedTitle: 'Casa da Quinta e Ambiente Sonoro',
          expectedSaveLabel: 'Guardar Quinta',
          expectedShopLabel: 'Loja',
        );

        // 4. Switch to French (fr)
        await switchLocaleAndVerify(
          chipLabel: '🇫🇷 Français',
          expectedLocale: const Locale('fr'),
          expectedSaveLabel: 'Sauvegarder',
          expectedShopLabel: 'Boutique',
        );

        // 5. Switch to Spanish (es)
        await switchLocaleAndVerify(
          chipLabel: '🇪🇸 Español',
          expectedLocale: const Locale('es'),
          expectedSaveLabel: 'Guardar Granja',
          expectedShopLabel: 'Tienda',
        );

        // 6. Switch to German (de)
        await switchLocaleAndVerify(
          chipLabel: '🇩🇪 Deutsch',
          expectedLocale: const Locale('de'),
          expectedSaveLabel: 'Hof speichern',
          expectedShopLabel: 'Laden',
        );

        // Close modal and verify persistence across a fresh controller
        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        controller.dispose();

        final reloadedController = SolvilleController(
          soundService: CozySoundService(silentPlatformOutput: true),
        );
        await reloadedController.initialize();
        expect(reloadedController.appLocale, equals(const Locale('de')));

        await tester.pumpWidget(SolvilleApp(controller: reloadedController));
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text('Laden'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        reloadedController.dispose();
      },
    );

    testWidgets(
      'renders HUD and modals cleanly without overflow on mobile in all 6 languages',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final expectations = <(Locale, String, String)>[
          (const Locale('en', 'US'), 'Shop', 'Solville Town Shop'),
          (const Locale('en', 'GB'), 'Shop', '🌱 Seed Licences'),
          (const Locale('pt', 'PT'), 'Loja', 'Loja da Aldeia de Solville'),
          (const Locale('fr'), 'Boutique', 'Boutique de Solville'),
          (const Locale('es'), 'Tienda', 'Tienda de Solville'),
          (const Locale('de'), 'Laden', 'Solville Dorfladen'),
        ];

        for (final (locale, shopBtn, shopDialogText) in expectations) {
          final controller = SolvilleController(
            soundService: CozySoundService(silentPlatformOutput: true),
          );
          await controller.initialize();
          await controller.setAppLocale(locale);

          await tester.pumpWidget(SolvilleApp(controller: controller));
          await tester.pump(const Duration(milliseconds: 50));

          expect(find.text(shopBtn), findsOneWidget);
          await tester.tap(find.text(shopBtn));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          expect(find.text(shopDialogText), findsOneWidget);

          await tester.tap(find.byIcon(Icons.close_rounded));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
          controller.dispose();
        }
      },
    );

    testWidgets(
      'localizes Quest Banner, Sweep toggle, and Tile Inspector Pill across all 6 languages',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final expectations = <(Locale, String, String, String)>[
          (
            const Locale('en', 'US'),
            'Goal 1/10: First Harvest',
            'Sweep',
            'Tilled Garden Bed',
          ),
          (
            const Locale('en', 'GB'),
            'Goal 1/10: First Harvest',
            'Sweep',
            'Tilled Garden Bed',
          ),
          (
            const Locale('pt', 'PT'),
            'Objetivo 1/10: Primeira Colheita',
            'Varrer',
            'Canteiro Lavrado',
          ),
          (
            const Locale('fr'),
            'Objectif 1/10 : Première Récolte',
            'Balayer',
            'Parcelle Bêchée',
          ),
          (
            const Locale('es'),
            'Meta 1/10: Primera Cosecha',
            'Barrer',
            'Parcela Labrada',
          ),
          (
            const Locale('de'),
            'Ziel 1/10: Erste Ernte',
            'Ziehen',
            'Gegrabenes Beet',
          ),
        ];

        for (final (locale, questHeader, sweepLabel, soilTitle)
            in expectations) {
          final controller = SolvilleController(
            soundService: CozySoundService(silentPlatformOutput: true),
          );
          await controller.initialize();
          await controller.setAppLocale(locale);
          controller.inspectTile(const GridPos(6, 3));

          await tester.pumpWidget(SolvilleApp(controller: controller));
          await tester.pump(const Duration(milliseconds: 50));

          expect(find.text(questHeader), findsOneWidget);
          expect(find.text(sweepLabel), findsOneWidget);
          expect(find.text(soilTitle), findsOneWidget);

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
          controller.dispose();
        }
      },
    );
  });

  group('ARB integrity, UK coverage, and leak guards', () {
    Map<String, dynamic> loadArb(String filename) {
      final file = File('lib/l10n/$filename');
      expect(file.existsSync(), isTrue, reason: 'Missing ARB file $filename');
      return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    }

    Set<String> extractPlaceholders(String value) {
      return RegExp(
        r'\{([a-zA-Z0-9_]+)(?:,|\})',
      ).allMatches(value).map((m) => m.group(1)!).toSet();
    }

    test(
      'all 6 locales have complete keys, non-empty strings, and matching placeholders',
      () {
        final en = loadArb('app_en.arb');
        final enKeys = en.keys.where((k) => !k.startsWith('@')).toList();
        expect(enKeys.length, greaterThanOrEqualTo(493));

        for (final file in <String>[
          'app_pt.arb',
          'app_fr.arb',
          'app_es.arb',
          'app_de.arb',
        ]) {
          final arb = loadArb(file);
          final arbKeys = arb.keys.where((k) => !k.startsWith('@')).toSet();
          expect(
            arbKeys,
            equals(enKeys.toSet()),
            reason: '$file keys must exactly match app_en.arb',
          );
          for (final key in enKeys) {
            final enVal = en[key] as String;
            final locVal = arb[key] as String;
            expect(
              locVal.trim(),
              isNotEmpty,
              reason: '$file:$key must not be empty',
            );
            expect(
              extractPlaceholders(locVal),
              equals(extractPlaceholders(enVal)),
              reason: '$file:$key placeholders must match app_en.arb',
            );
          }
        }

        final enGb = loadArb('app_en_GB.arb');
        for (final entry in enGb.entries) {
          if (entry.key.startsWith('@')) continue;
          expect(
            en.containsKey(entry.key),
            isTrue,
            reason: 'Unknown key ${entry.key} in app_en_GB.arb',
          );
          final gbVal = entry.value as String;
          final enVal = en[entry.key] as String;
          expect(gbVal.trim(), isNotEmpty);
          expect(
            extractPlaceholders(gbVal),
            equals(extractPlaceholders(enVal)),
            reason: 'app_en_GB.arb:${entry.key} placeholders must match en',
          );
        }
      },
    );

    test(
      'en_GB covers UK spellings (Cosy, maths, centre, neighbour, fulfil, licence)',
      () {
        final en = loadArb('app_en.arb');
        final enGb = loadArb('app_en_GB.arb');
        final mergedGb = <String, String>{
          for (final e in en.entries)
            if (!e.key.startsWith('@')) e.key: (enGb[e.key] ?? e.value) as String,
        };

        final usOnlyWords = RegExp(
          r'\b(cozy|math|center|centered|neighbor|fulfill|license|licenses)\b',
          caseSensitive: false,
        );
        for (final entry in mergedGb.entries) {
          expect(
            usOnlyWords.hasMatch(entry.value),
            isFalse,
            reason:
                'en_GB leaked US spelling in ${entry.key}: "${entry.value}"',
          );
        }

        final gbL10n = lookupAppLocalizations(const Locale('en', 'GB'));
        expect(gbL10n.hudPassShort, equals('Cosy'));
        expect(gbL10n.hudPassShortActive, equals('Cosy ✓'));
        expect(gbL10n.sunPassTitle, equals('Solville Cosy Version'));
        expect(gbL10n.shopTabSeeds, equals('🌱 Seed Licences'));
        expect(gbL10n.dockCenterCameraTooltip, contains('Centre'));
        expect(gbL10n.trophyVillageDarlingTitle, equals('Beloved Neighbour'));
        expect(gbL10n.trophyVillageDarlingDesc, startsWith('Fulfil'));
        expect(gbL10n.parentalGateSubtitle, contains('maths'));
      },
    );

    test(
      'non-English locales have zero untranslated English leaks or regional regressions',
      () {
        final en = loadArb('app_en.arb');
        // Keys whose values are intentionally identical across languages
        // (proper names, brand tags, universal symbols/units).
        const allowedIdenticalKeys = <String>{
          'appTitle',
          'bgmCompactAudio',
          'trendBoom',
          'trendSurplus',
          'pricingFair',
          'toolSmart',
          'toolCompost',
          'villagerChefClara',
          'hudMarketCompact',
          'hudMarketFull',
          'hudPassShort',
          'hudPassShortActive',
          'hudDayWeatherCompact',
          'entitlementSunPass',
          'entitlementTimeHoursMinutes',
          'entitlementTimeMinutes',
          'dockHarvestRipe',
          'dockWaterDry',
          'dockSeedLockedLabel',
          'dockBuildLockedLabel',
          'inspectorCompostTag',
          'languageEnUs',
          'languageEnGb',
          'languagePtPt',
          'languageFr',
          'languageEs',
          'languageDe',
          'shopMaxBadge',
          'shopSunPassBadge',
          'shopItemSunPass',
          'toastExpressOrderComplete',
          'marketExpressTimer',
          'inspectorCropGrowStatus',
          'inspectorSoilCompostStatus',
        };

        final englishLeakWords = RegExp(
          r'\b(harvest|watering|market|stall|barn|crate|crates|seed|seeds|license|licenses|untill|homestead|soundscape|trophy|trophies|unlock|unlocked|upgrade|upgrades|recipe|recipes|lifetime|neighbor|fulfill|sprinkler|rush|grown-up)\b',
          caseSensitive: false,
        );

        for (final (code, file) in <(String, String)>[
          ('pt', 'app_pt.arb'),
          ('fr', 'app_fr.arb'),
          ('es', 'app_es.arb'),
          ('de', 'app_de.arb'),
        ]) {
          final arb = loadArb(file);
          for (final entry in arb.entries) {
            if (entry.key.startsWith('@')) continue;
            final val = entry.value as String;
            if (!allowedIdenticalKeys.contains(entry.key)) {
              expect(
                val,
                isNot(equals(en[entry.key])),
                reason: '$file:${entry.key} is identical to English',
              );
            }
            final withoutPlaceholders = val.replaceAll(
              RegExp(r'\{[^}]+\}'),
              ' ',
            );
            // Allow "Upgrades" only inside German compound "Stufe-2-Upgrades"
            final normalized = code == 'de'
                ? withoutPlaceholders.replaceAll('Stufe-2-Upgrades', '')
                : withoutPlaceholders;
            expect(
              englishLeakWords.hasMatch(normalized),
              isFalse,
              reason: '$file:${entry.key} contains English leak: "$val"',
            );
          }
        }

        // Strict PT-PT check (zero Brazilianisms / parsley false-friend)
        final pt = loadArb('app_pt.arb');
        final ptBrRegex = RegExp(
          r'\b(você|vocês|salvar|tela|celular|grama|fazenda|salsa|amadurecendo|cozinhando|jogando)\b',
          caseSensitive: false,
        );
        for (final entry in pt.entries) {
          if (entry.key.startsWith('@')) continue;
          expect(
            ptBrRegex.hasMatch(entry.value as String),
            isFalse,
            reason: 'app_pt.arb:${entry.key} contains PT-BR/false-friend term',
          );
        }

        // Spanish ¡!/¿? balance
        final es = loadArb('app_es.arb');
        for (final entry in es.entries) {
          if (entry.key.startsWith('@')) continue;
          final val = entry.value as String;
          expect(
            '¡'.allMatches(val).length,
            equals('!'.allMatches(val).length),
            reason: 'app_es.arb:${entry.key} unbalanced ¡/!: "$val"',
          );
          expect(
            '¿'.allMatches(val).length,
            equals('?'.allMatches(val).length),
            reason: 'app_es.arb:${entry.key} unbalanced ¿/?: "$val"',
          );
        }

        // French adaptiveSoundscapeSubtitle strips PC hint despite space before :
        final frL10n = lookupAppLocalizations(const Locale('fr'));
        expect(
          frL10n.adaptiveSoundscapeSubtitle(isMobile: true),
          isNot(contains('PC')),
        );
      },
    );

    test(
      'preserves natural prepositions, articles, and phrasing across all locales (regression guard)',
      () {
        final pt = lookupAppLocalizations(const Locale('pt', 'PT'));
        expect(pt.spotlightSell, equals('👇 Vender na Banca 🏪'));
        expect(pt.spotlightSell, isNot(contains('Vender Banca')));
        expect(pt.spotlightPlant, equals('👇 Toca 3× para Semear 🌱'));
        expect(pt.spotlightStepDig, equals('👇 1/3: Toca para Cavar ⛏️'));
        expect(pt.spotlightStepPlant, equals('👇 2/3: Toca para Semear 🌱'));
        expect(pt.spotlightStepWater, equals('👇 3/3: Toca para Regar 💧'));
        expect(pt.shopTabBuild, equals('🏡 Construir e Animais'));
        expect(pt.dockQueuedCount(2), equals('⚡ 2 na Fila'));
        expect(pt.inspectorTapRefill, contains('Encher o Regador'));
        expect(pt.inspectorTapDig, contains('Cavar o Canteiro'));
        expect(pt.inspectorTapWater, contains('Regar o Talhão'));
        expect(pt.inspectorTapSwitchRecipe, contains('Mudar de Receita'));
        expect(pt.inspectorBarnStatus(1), equals('1 caixa guardada'));
        expect(pt.inspectorBarnStatus(3), equals('3 caixas guardadas'));

        final es = lookupAppLocalizations(const Locale('es'));
        expect(es.spotlightSell, equals('👇 Vender en el Puesto 🏪'));
        expect(es.spotlightPlant, equals('👇 Toca 3× para Sembrar 🌱'));
        expect(es.spotlightStepDig, equals('👇 1/3: Toca para Cavar ⛏️'));
        expect(es.spotlightStepPlant, equals('👇 2/3: Toca para Sembrar 🌱'));
        expect(es.spotlightStepWater, equals('👇 3/3: Toca para Regar 💧'));
        expect(es.shopTabBuild, equals('🏡 Construir y Animales'));
        expect(es.inspectorTapStockStall(2), contains('en el Puesto'));
        expect(es.inspectorTapStoreBarn(2), contains('en el Granero'));

        final fr = lookupAppLocalizations(const Locale('fr'));
        expect(fr.spotlightSell, equals("👇 Vendre à l'Étal 🏪"));
        expect(fr.spotlightPlant, equals('👇 Toucher 3× : Semer 🌱'));
        expect(fr.marketInBarnCount(3), contains('à la Grange'));
        expect(fr.inspectorTapRefill, contains("l'Arrosoir"));
        expect(fr.inspectorTapSwitchRecipe, contains('Changer de Recette'));

        final de = lookupAppLocalizations(const Locale('de'));
        expect(de.spotlightSell, equals('👇 Am Stand verkaufen 🏪'));
        expect(de.spotlightStepDig, equals('👇 1/3: Zum Graben tippen ⛏️'));
        expect(de.spotlightStepPlant, equals('👇 2/3: Zum Säen tippen 🌱'));
        expect(de.spotlightStepWater, equals('👇 3/3: Zum Gießen tippen 💧'));
        expect(de.marketInBarnCount(3), contains('in der Scheune'));
        expect(
          de.inspectorCrateOnGround('🍅', 'Tomate'),
          contains('Tomate-Kiste'),
        );

        final enUs = lookupAppLocalizations(const Locale('en', 'US'));
        final enGb = lookupAppLocalizations(const Locale('en', 'GB'));
        for (final en in <AppLocalizations>[enUs, enGb]) {
          expect(en.spotlightPlant, equals('👇 Tap 3× to Plant 🌱'));
          expect(en.inspectorBarnStatus(1), equals('1 crate stored safely'));
          expect(en.inspectorBarnStatus(2), equals('2 crates stored safely'));
        }
      },
    );

    testWidgets(
      'renders HUD and Shop modal cleanly at 360x640 across all non-US locales',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        for (final (locale, shopBtn) in <(Locale, String)>[
          (const Locale('en', 'GB'), 'Shop'),
          (const Locale('pt', 'PT'), 'Loja'),
          (const Locale('fr'), 'Boutique'),
          (const Locale('es'), 'Tienda'),
          (const Locale('de'), 'Laden'),
        ]) {
          final controller = SolvilleController(
            soundService: CozySoundService(silentPlatformOutput: true),
          );
          await controller.initialize();
          await controller.setAppLocale(locale);

          await tester.pumpWidget(SolvilleApp(controller: controller));
          await tester.pump(const Duration(milliseconds: 50));
          expect(
            tester.takeException(),
            isNull,
            reason: 'HUD overflow at 360x640 for $locale',
          );

          await tester.tap(find.text(shopBtn));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          expect(
            tester.takeException(),
            isNull,
            reason: 'Shop modal overflow at 360x640 for $locale',
          );

          await tester.tap(find.byIcon(Icons.close_rounded));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
          controller.dispose();
        }
      },
    );
  });
}
