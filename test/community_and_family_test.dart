import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solville/data/services/community_bridge_service.dart';
import 'package:solville/data/services/cozy_sound_service.dart';
import 'package:solville/data/services/family_preferences_service.dart';
import 'package:solville/domain/models/catalog.dart';
import 'package:solville/domain/models/game_state.dart';
import 'package:solville/domain/models/grid_pos.dart';
import 'package:solville/domain/models/market_state.dart';
import 'package:solville/domain/models/tile_state.dart';
import 'package:solville/domain/simulation/farm_simulation_engine.dart';
import 'package:solville/l10n/app_localizations.dart';
import 'package:solville/l10n/community_l10n.dart';
import 'package:solville/ui/modals/day_stats_modal.dart';
import 'package:solville/ui/modals/feedback_modal.dart';
import 'package:solville/ui/modals/homestead_modal.dart';
import 'package:solville/ui/modals/share_postcard_modal.dart';
import 'package:solville/ui/modals/trophy_cabinet_modal.dart';
import 'package:solville/ui/theme/solville_theme.dart';
import 'package:solville/ui/view_models/solville_controller.dart';
import 'package:solville/ui/widgets/parental_gate_dialog.dart';

Widget _wrapLocalized(Widget child, {Locale locale = const Locale('en', 'US')}) {
  return MaterialApp(
    theme: SolvilleTheme.buildTheme(),
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );
}

Future<void> _solveRenderedParentalGate(WidgetTester tester) async {
  final questionFinder = find.byKey(const Key('parental_gate_question'));
  expect(questionFinder, findsOneWidget);
  final questionText = tester.widget<Text>(questionFinder).data!;
  final match = RegExp(r'(\d+)\s*[×x*]\s*(\d+)').firstMatch(questionText)!;
  final a = int.parse(match.group(1)!);
  final b = int.parse(match.group(2)!);
  await tester.enterText(
    find.byKey(const Key('parental_gate_input')),
    '${a * b}',
  );
  await tester.tap(find.text('Continue'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('FamilyPreferencesService & SolvilleController persistence', () {
    test('persists family mode, clamped farm name index, and daily activity', () async {
      final service = FamilyPreferencesService();
      final initial = await service.load();
      expect(initial.familyModeEnabled, isFalse);
      expect(initial.familyFarmNameIndex, equals(0));
      expect(initial.isDailyActivityCompletedForDay(1), isFalse);

      await service.saveFamilyMode(true);
      await service.saveFarmNameIndex(99); // clamps to 7
      await service.saveCompletedActivityDay(3);

      final reloaded = await service.load();
      expect(reloaded.familyModeEnabled, isTrue);
      expect(
        reloaded.familyFarmNameIndex,
        equals(FamilyPreferencesService.farmNameCount - 1),
      );
      expect(reloaded.isDailyActivityCompletedForDay(3), isTrue);
      expect(reloaded.isDailyActivityCompletedForDay(4), isFalse);
    });

    test('SolvilleController loads and updates family preferences', () async {
      final prefsService = FamilyPreferencesService();
      await prefsService.saveAll(
        const FamilyPreferences(
          familyModeEnabled: true,
          familyFarmNameIndex: 4,
          completedFamilyActivityDay: 1,
        ),
      );

      final controller = SolvilleController(
        soundService: CozySoundService(silentPlatformOutput: true),
        familyPreferencesService: prefsService,
      );
      await controller.initialize();
      addTearDown(controller.dispose);

      expect(controller.familyModeEnabled, isTrue);
      expect(controller.familyFarmNameIndex, equals(4));
      expect(controller.isDailyFamilyActivityCompleted, isTrue);

      await controller.setFamilyMode(false);
      await controller.setFamilyFarmName(6);
      await controller.toggleDailyFamilyActivity();

      final saved = await prefsService.load();
      expect(saved.familyModeEnabled, isFalse);
      expect(saved.familyFarmNameIndex, equals(6));
      expect(saved.completedFamilyActivityDay, equals(0));
    });

    test('CommunityL10n provides farm name presets across all 5 locales', () async {
      for (final loc in <Locale>[
        const Locale('en', 'US'),
        const Locale('en', 'GB'),
        const Locale('pt', 'PT'),
        const Locale('es'),
        const Locale('fr'),
        const Locale('de'),
      ]) {
        final l10n = await AppLocalizations.delegate.load(loc);
        expect(l10n.feedbackTitle, isNotEmpty);
        expect(l10n.familyModeHeading, isNotEmpty);
        for (var i = 0; i < FamilyPreferencesService.farmNameCount; i++) {
          expect(l10n.familyFarmNamePreset(i), isNotEmpty);
        }
        for (var p = 0; p < FamilyPreferencesService.dailyActivityPromptCount; p++) {
          expect(l10n.familyTogetherPrompt(p), isNotEmpty);
        }
      }
    });
  });

  group('FarmSimulationEngine Cozy Family Mode', () {
    test('reduces crop moisture drain by 45% when familyMode is enabled', () {
      final engine = FarmSimulationEngine(random: math.Random(7));
      final base = engine.createNewGame();
      const pos = GridPos(4, 3);
      final soilTile = TileState(
        ground: GroundType.soil,
        moisture: 0.90,
        crop: const PlantedCrop(
          cropId: ProductId.tomato,
          growth: 0.2,
          harvestsLeft: 3,
        ),
      );
      final tiles = List<TileState>.from(base.tiles);
      tiles[pos.y * base.gridSize + pos.x] = soilTile;
      final testState = base.copyWith(
        tiles: tiles,
        weather: WeatherType.sunny,
      );

      var normalState = testState;
      var familyState = testState;
      for (var i = 0; i < 40; i++) {
        normalState = engine.tick(normalState, 0.25, familyMode: false).state;
        familyState = engine.tick(familyState, 0.25, familyMode: true).state;
      }

      final normalDrain = 0.90 - normalState.tileAt(pos).moisture;
      final familyDrain = 0.90 - familyState.tileAt(pos).moisture;
      expect(normalDrain, greaterThan(0.0));
      expect(familyDrain / normalDrain, closeTo(0.55, 0.01));
    });

    test('slows Express Order countdown by 40% when familyMode is enabled', () {
      final engine = FarmSimulationEngine(random: math.Random(11));
      final base = engine.createNewGame();
      const express = ExpressOrder(
        villagerName: 'Baker Mateo',
        villagerVariant: 0,
        product: ProductId.tomato,
        requiredCount: 2,
        deliveredCount: 0,
        remainingSeconds: 100.0,
        totalSeconds: 140.0,
        bonusCoins: 45,
      );
      final testState = base.copyWith(
        market: base.market.copyWith(expressOrder: express),
      );

      var normalState = testState;
      var familyState = testState;
      for (var i = 0; i < 40; i++) {
        normalState = engine.tick(normalState, 0.25, familyMode: false).state;
        familyState = engine.tick(familyState, 0.25, familyMode: true).state;
      }

      final normalRemaining = normalState.market.expressOrder!.remainingSeconds;
      final familyRemaining = familyState.market.expressOrder!.remainingSeconds;
      expect(normalRemaining, closeTo(90.0, 0.001));
      expect(familyRemaining, closeTo(94.0, 0.001));
    });
  });

  group('CommunityBridgeService', () {
    test('uses clipboard fallback on non-Android platforms', () async {
      final copied = <String>[];
      final bridge = CommunityBridgeService(
        isAndroidOverride: false,
        clipboardWriter: (text) async => copied.add(text),
      );

      final shareRes = await bridge.shareText(
        text: 'Hello from Sunny Meadow Farm!',
        subject: 'Solville',
      );
      expect(shareRes.success, isTrue);
      expect(shareRes.method, equals(CommunityDeliveryMethod.clipboardFallback));
      expect(copied.last, equals('Hello from Sunny Meadow Farm!'));

      final emailRes = await bridge.sendFeedbackEmail(
        subject: '[Solville Feedback] Idea',
        body: 'More ducks please!',
      );
      expect(emailRes.success, isTrue);
      expect(emailRes.method, equals(CommunityDeliveryMethod.clipboardFallback));
      expect(copied.last, contains(CommunityBridgeService.feedbackEmail));
      expect(copied.last, contains('More ducks please!'));
    });

    test('calls Android MethodChannel and falls back to clipboard on failure', () async {
      const channel = MethodChannel('test.solville/community');
      final calls = <MethodCall>[];
      var shouldThrow = false;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            if (shouldThrow) {
              throw PlatformException(code: 'NO_ACTIVITY');
            }
            return true;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final copied = <String>[];
      final bridge = CommunityBridgeService(
        channel: channel,
        isAndroidOverride: true,
        clipboardWriter: (text) async => copied.add(text),
      );

      final shareOk = await bridge.shareText(text: 'Harvest Day!', subject: 'Farm');
      expect(shareOk.method, equals(CommunityDeliveryMethod.nativeShare));
      expect(calls.last.method, equals('shareText'));

      final emailOk = await bridge.sendFeedbackEmail(
        subject: 'Hi',
        body: 'Cozy game!',
      );
      expect(emailOk.method, equals(CommunityDeliveryMethod.emailApp));
      expect(calls.last.method, equals('sendFeedbackEmail'));
      expect(
        (calls.last.arguments as Map<Object?, Object?>)['email'],
        equals('solal.studios.contact@gmail.com'),
      );

      shouldThrow = true;
      final fallbackRes = await bridge.shareText(text: 'Fallback text');
      expect(fallbackRes.method, equals(CommunityDeliveryMethod.clipboardFallback));
      expect(copied, contains('Fallback text'));
    });

    test('supports optional PNG export and falls back cleanly when unavailable', () async {
      final savedFiles = <String>[];
      final bridgeWithSaver = CommunityBridgeService(
        isAndroidOverride: false,
        clipboardWriter: (_) async {},
        pngSaver: (bytes, fileName) async {
          savedFiles.add('$fileName:${bytes.length}');
          return '/tmp/$fileName';
        },
      );
      expect(bridgeWithSaver.supportsPngExport, isTrue);
      final saved = await bridgeWithSaver.savePostcardPng(
        pngBytes: Uint8List.fromList(<int>[1, 2, 3, 4]),
        fileName: 'card.png',
      );
      expect(saved.success, isTrue);
      expect(saved.method, equals(CommunityDeliveryMethod.savedFile));
      expect(saved.savedFilePath, equals('/tmp/card.png'));
      expect(savedFiles, equals(<String>['card.png:4']));

      final copied = <String>[];
      final bridgeWithoutSaver = CommunityBridgeService(
        isAndroidOverride: false,
        clipboardWriter: (text) async => copied.add(text),
      );
      expect(bridgeWithoutSaver.supportsPngExport, isFalse);
      final fallback = await bridgeWithoutSaver.savePostcardPng(
        pngBytes: Uint8List.fromList(<int>[1, 2, 3]),
        fallbackText: 'Postcard summary',
      );
      expect(fallback.method, equals(CommunityDeliveryMethod.clipboardFallback));
      expect(copied, equals(<String>['Postcard summary']));
    });
  });

  group('UI Modals & Grown-Up Check widgets', () {
    testWidgets('ParentalGateDialog validates multiplication answer', (tester) async {
      var callbackRan = false;
      await tester.pumpWidget(
        _wrapLocalized(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => runWithParentalGate(
                context,
                () async => callbackRan = true,
                fixedA: 7,
                fixedB: 8,
              ),
              child: const Text('Open Gate'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Gate'));
      await tester.pumpAndSettle();
      expect(find.text('What is 7 × 8?'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('parental_gate_input')), '12');
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.textContaining('ask a grown-up'), findsOneWidget);
      expect(callbackRan, isFalse);

      await tester.enterText(find.byKey(const Key('parental_gate_input')), '56');
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(callbackRan, isTrue);
    });

    testWidgets('FeedbackModal validates, copies, and gates email sending', (tester) async {
      final copied = <String>[];
      final bridge = CommunityBridgeService(
        isAndroidOverride: false,
        clipboardWriter: (t) async => copied.add(t),
      );
      final controller = SolvilleController(
        soundService: CozySoundService(silentPlatformOutput: true),
      );
      await controller.initialize();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _wrapLocalized(FeedbackModal(controller: controller, bridge: bridge)),
      );
      await tester.pumpAndSettle();

      // Empty message shows warning
      await tester.tap(find.text('Copy Feedback'));
      await tester.pumpAndSettle();
      expect(
        find.text('Please write a short note before sending.'),
        findsOneWidget,
      );

      // Select mood & topic and enter message
      await tester.ensureVisible(find.text('🐞 Bug'));
      await tester.tap(find.text('🐞 Bug'));
      await tester.ensureVisible(find.text('Crops'));
      await tester.tap(find.text('Crops'));
      await tester.ensureVisible(find.byKey(const Key('feedback_message_input')));
      await tester.enterText(
        find.byKey(const Key('feedback_message_input')),
        'Carrots look extra sunny today!',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Copy Feedback'));
      await tester.pumpAndSettle();
      expect(copied.last, contains('Carrots look extra sunny today!'));
      expect(copied.last, contains('Crops'));
      expect(find.text('Feedback copied to clipboard!'), findsOneWidget);

      // Send via Email opens Grown-Up Check first
      await tester.tap(find.text('Send via Email'));
      await tester.pumpAndSettle();
      expect(find.text('Grown-Up Check'), findsOneWidget);

      await _solveRenderedParentalGate(tester);
      expect(copied.last, contains('solal.studios.contact@gmail.com'));
      expect(
        find.textContaining('draft copied to clipboard'),
        findsOneWidget,
      );
    });

    testWidgets('SharePostcardModal renders postcard, copies text, gates share, and exports PNG', (tester) async {
      final copied = <String>[];
      Uint8List? exportedBytes;
      final bridge = CommunityBridgeService(
        isAndroidOverride: false,
        clipboardWriter: (t) async => copied.add(t),
        pngSaver: (bytes, name) async {
          exportedBytes = bytes;
          return '/exports/$name';
        },
      );
      final prefs = FamilyPreferencesService();
      await prefs.saveAll(
        const FamilyPreferences(
          familyModeEnabled: true,
          familyFarmNameIndex: 2, // Rainbow Sprout Cove
        ),
      );
      final controller = SolvilleController(
        soundService: CozySoundService(silentPlatformOutput: true),
        familyPreferencesService: prefs,
      );
      await controller.initialize();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _wrapLocalized(
          SharePostcardModal(controller: controller, bridge: bridge),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Rainbow Sprout Cove'), findsOneWidget);
      expect(find.text('👨‍👩‍👧‍👦 Family Mode On'), findsOneWidget);
      expect(find.byType(RepaintBoundary), findsWidgets);

      await tester.tap(find.text('Copy Text'));
      await tester.pumpAndSettle();
      expect(copied.last, contains('Rainbow Sprout Cove'));

      await tester.tap(find.text('Share Postcard'));
      await tester.pumpAndSettle();
      expect(find.text('Grown-Up Check'), findsOneWidget);
      await _solveRenderedParentalGate(tester);
      expect(copied.last, contains('#Solville'));

      await tester.runAsync(() async {
        await tester.tap(find.text('Save Postcard PNG'));
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(exportedBytes, isNotNull);
      expect(exportedBytes!.length, greaterThan(0));
      expect(find.textContaining('/exports/solville_postcard_day_1.png'), findsOneWidget);
    });

    testWidgets('Homestead, DayStats, and TrophyCabinet integrate family & share UI cleanly', (tester) async {
      final controller = SolvilleController(
        soundService: CozySoundService(silentPlatformOutput: true),
      );
      await controller.initialize();
      addTearDown(controller.dispose);

      // 1. Homestead modal
      await tester.pumpWidget(
        _wrapLocalized(HomesteadAndAudioModal(controller: controller)),
      );
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(
        find.text('Send Feedback'),
        find.byType(ListView),
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();
      expect(find.text('Cozy Family Mode'), findsOneWidget);
      expect(find.text('Honeybee Hollow'), findsOneWidget);
      expect(find.text('Share Farm Postcard'), findsOneWidget);
      expect(find.text('Send Feedback'), findsOneWidget);

      await tester.ensureVisible(find.text('Honeybee Hollow'));
      await tester.tap(find.text('Honeybee Hollow'));
      await tester.pumpAndSettle();
      expect(controller.familyFarmNameIndex, equals(3));

      // 2. Day Stats modal
      await tester.pumpWidget(
        _wrapLocalized(DayStatsModal(controller: controller)),
      );
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(
        find.text('Play Together Today'),
        find.byType(ListView),
        const Offset(0, -150),
      );
      await tester.pumpAndSettle();
      expect(find.text('Play Together Today'), findsOneWidget);
      expect(find.text('Share Day Recap'), findsOneWidget);
      await tester.ensureVisible(find.text('Play Together Today'));
      await tester.tap(find.text('Play Together Today'));
      await tester.pumpAndSettle();
      expect(controller.isDailyFamilyActivityCompleted, isTrue);

      // 3. Trophy Cabinet modal
      await tester.pumpWidget(
        _wrapLocalized(TrophyCabinetModal(controller: controller)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Share Trophies'), findsOneWidget);
      await tester.tap(find.text('Share Trophies'));
      await tester.pumpAndSettle();
      expect(find.text('Trophy Showcase Postcard'), findsOneWidget);
    });

    testWidgets('Feedback, SharePostcard, and ParentalGate render cleanly on compact viewports at 1.3x scale', (tester) async {
      final controller = SolvilleController(
        soundService: CozySoundService(silentPlatformOutput: true),
      );
      await controller.initialize();
      addTearDown(controller.dispose);

      for (final size in const <Size>[Size(360, 640), Size(640, 360)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await tester.pumpWidget(
          _wrapLocalized(FeedbackModal(controller: controller)),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'FeedbackModal $size');

        await tester.pumpWidget(
          _wrapLocalized(SharePostcardModal(controller: controller)),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'SharePostcardModal $size');

        await tester.pumpWidget(
          _wrapLocalized(const ParentalGateDialog(fixedA: 6, fixedB: 7)),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'ParentalGateDialog $size');
      }
    });
  });
}
