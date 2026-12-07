import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solville/data/repositories/save_game_repository.dart';
import 'package:solville/data/services/cozy_sound_service.dart';
import 'package:solville/data/services/walkthrough_progress_store.dart';
import 'package:solville/domain/models/game_state.dart';
import 'package:solville/domain/models/grid_pos.dart';
import 'package:solville/domain/models/tile_state.dart';
import 'package:solville/domain/simulation/farm_simulation_engine.dart';
import 'package:solville/l10n/app_localizations.dart';
import 'package:solville/l10n/walkthrough_l10n.dart';
import 'package:solville/main.dart';
import 'package:solville/ui/modals/feedback_modal.dart';
import 'package:solville/ui/view_models/solville_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<void> teardownApp(
    WidgetTester tester,
    SolvilleController controller,
  ) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    controller.dispose();
  }

  testWidgets(
    'Mayor Sunny interactive walkthrough appears on new farm, supports Show Me & minimize/expand, and advances reactively through Stages 1-3 + celebration',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = SolvilleController(
        soundService: CozySoundService(silentPlatformOutput: true),
      );
      await controller.initialize();
      expect(controller.state.onboardingStep, equals(0));

      await tester.pumpWidget(SolvilleApp(controller: controller));
      await tester.pump(const Duration(milliseconds: 80));

      // Stage 1/3: Mayor Sunny portrait & guide appear
      expect(
        find.byKey(const ValueKey<String>('mayor_sunny_guide_card')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('mayor_sunny_portrait')),
        findsOneWidget,
      );
      expect(find.text('Stage 1/3'), findsOneWidget);
      expect(find.text('Harvest Your Ripe Tomato'), findsOneWidget);
      expect(find.text('Tap ripe 🍅'), findsOneWidget);

      // Interactive "Show Me" inspects the ripe tomato plot
      await tester.tap(
        find.byKey(const ValueKey<String>('walkthrough_show_me_btn')),
      );
      await tester.pump();
      expect(controller.inspectedTile, isNotNull);
      expect(
        controller.state.tileAt(controller.inspectedTile!).crop?.isRipe,
        isTrue,
      );

      // Minimize & expand toggle
      await tester.tap(
        find.byKey(const ValueKey<String>('walkthrough_minimize_btn')),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('mayor_sunny_minimized_pill')),
        findsOneWidget,
      );
      expect(find.text('Harvest Your Ripe Tomato'), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey<String>('mayor_sunny_minimized_pill')),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('mayor_sunny_guide_card')),
        findsOneWidget,
      );
      expect(find.text('Harvest Your Ripe Tomato'), findsOneWidget);

      // Harvest ripe tomato -> advances reactively to Stage 2/3
      controller.handleTileTap(const GridPos(4, 3));
      for (var i = 0; i < 40; i++) {
        controller.advanceFrame(0.15);
      }
      await tester.pump();

      expect(controller.state.onboardingStep, equals(1));
      expect(find.text('Stage 2/3'), findsOneWidget);
      expect(find.text('Sell at the Market Stall'), findsOneWidget);
      expect(find.text('Tap Market Stall'), findsOneWidget);

      // "Show Me" in Stage 2 focuses the Market Stall
      await tester.tap(
        find.byKey(const ValueKey<String>('walkthrough_show_me_btn')),
      );
      await tester.pump();
      expect(
        controller.inspectedTile,
        equals(FarmSimulationEngine.marketStallPos),
      );

      // Sell at Market Stall -> advances reactively to Stage 3/3
      controller.handleTileTap(FarmSimulationEngine.marketStallPos);
      for (var i = 0; i < 45; i++) {
        controller.advanceFrame(0.15);
      }
      await tester.pump();

      expect(controller.state.onboardingStep, equals(2));
      expect(find.text('Stage 3/3'), findsOneWidget);
      expect(find.text('Plant & Water in Smart Mode'), findsOneWidget);

      // Find an open grass/weed plot and perform Smart Mode Dig -> Sow
      const workPlot = GridPos(6, 5);
      expect(
        controller.state.tileAt(workPlot).ground,
        anyOf(equals(GroundType.grass), equals(GroundType.weeds)),
      );
      controller.selectTool(ToolMode.smart);
      // 1. Dig -> remains in Stage 3 with reactive Sow cue
      controller.handleTileTap(workPlot);
      for (var i = 0; i < 40; i++) {
        controller.advanceFrame(0.15);
      }
      await tester.pump();
      expect(controller.state.onboardingStep, equals(2));
      expect(find.text('Tap to Sow 🌱'), findsOneWidget);

      // 2. Sow -> completes onboarding & shows Mayor Sunny celebration!
      controller.handleTileTap(workPlot);
      for (var i = 0; i < 40; i++) {
        controller.advanceFrame(0.15);
      }
      await tester.pump();

      expect(controller.state.onboardingStep, equals(3));
      expect(find.text("Hooray! You're a Solville Farmer!"), findsOneWidget);
      expect(
        find.byKey(
          const ValueKey<String>('walkthrough_celebration_dismiss_btn'),
        ),
        findsOneWidget,
      );

      // Dismiss celebration -> reveals first progressive milestone tip (Market)
      await tester.tap(
        find.byKey(
          const ValueKey<String>('walkthrough_celebration_dismiss_btn'),
        ),
      );
      await tester.pump();
      expect(find.text('Village Orders & Rush Hours'), findsOneWidget);

      await teardownApp(tester, controller);
    },
  );

  testWidgets(
    'Help modal showcases Mayor Sunny greeting, Progressive Farm Journey, and Interactive Walkthrough launcher',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final seededState = FarmSimulationEngine().createNewGame().copyWith(
        onboardingStep: 3,
        claimedQuestsCount: 3,
      );
      await SaveGameRepository().saveGame(seededState);

      final controller = SolvilleController(
        soundService: CozySoundService(silentPlatformOutput: true),
      );
      await controller.initialize();

      await tester.pumpWidget(SolvilleApp(controller: controller));
      await tester.pump(const Duration(milliseconds: 80));
      expect(controller.state.onboardingStep, equals(3));

      // Open Help Modal
      await tester.tap(find.byIcon(Icons.help_outline_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('Interactive Walkthrough'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byKey(const ValueKey<String>('mayor_sunny_portrait')),
        ),
        findsOneWidget,
      );

      final dialogScrollable = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('Progressive Farm Journey'),
        150,
        scrollable: dialogScrollable,
      );
      await tester.pump();
      expect(find.text('Progressive Farm Journey'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey<String>('help_interactive_walkthrough_btn')),
        -150,
        scrollable: dialogScrollable,
      );
      await tester.pump();

      // Send Feedback button in Help Modal opens FeedbackModal cleanly
      final feedbackBtn = find.byKey(
        const ValueKey<String>('help_send_feedback_btn'),
      );
      expect(feedbackBtn, findsOneWidget);
      await tester.tap(feedbackBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(FeedbackModal), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(FeedbackModal),
          matching: find.byIcon(Icons.close_rounded),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(FeedbackModal), findsNothing);

      // Launch Interactive Walkthrough from Help Modal -> restarts onboarding
      await tester.tap(
        find.byKey(const ValueKey<String>('help_interactive_walkthrough_btn')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byType(Dialog), findsNothing);
      expect(controller.state.onboardingStep, equals(0));
      expect(find.text('Stage 1/3'), findsOneWidget);
      expect(find.text('Harvest Your Ripe Tomato'), findsOneWidget);

      await teardownApp(tester, controller);
    },
  );

  testWidgets(
    'Progressive milestone tips surface in order, open relevant modals, and persist dismissals',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final seededState = FarmSimulationEngine().createNewGame().copyWith(
        onboardingStep: 3,
        claimedQuestsCount: 7,
        totalCratesHarvested: 4,
        coins: 250,
      );
      await SaveGameRepository().saveGame(seededState);

      final controller = SolvilleController(
        soundService: CozySoundService(silentPlatformOutput: true),
      );
      await controller.initialize();

      await tester.pumpWidget(SolvilleApp(controller: controller));
      await tester.pump(const Duration(milliseconds: 80));

      // 1. Market Orders milestone appears first
      expect(find.text('Village Orders & Rush Hours'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('walkthrough_milestone_dismiss_btn')),
      );
      await tester.pump();

      // 2. Town Shop Gear milestone appears next; action CTA opens ShopModal
      expect(find.text('Work Smarter with Gear'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('walkthrough_milestone_action_btn')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Solville Town Shop'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // 3. Animals & Artisan Kettle appears next
      expect(find.text('Animals & Artisan Kettle'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('walkthrough_milestone_dismiss_btn')),
      );
      await tester.pump();

      // 4. Island Expansion appears next
      expect(find.text('Grow Your Sunny Isle'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('walkthrough_milestone_dismiss_btn')),
      );
      await tester.pump();

      // All dismissed -> Mayor Sunny milestone card clears cleanly
      expect(
        find.byKey(const ValueKey<String>('mayor_sunny_guide_card')),
        findsNothing,
      );

      // Persistence check via WalkthroughProgressStore
      final dismissed = await WalkthroughProgressStore()
          .loadDismissedMilestones();
      expect(dismissed, equals(WalkthroughMilestone.values.toSet()));

      await teardownApp(tester, controller);
    },
  );

  test('WalkthroughL10nX provides localized strings for en, pt, es, fr, de', () {
    final locales = <Locale>[
      const Locale('en', 'US'),
      const Locale('pt', 'PT'),
      const Locale('es'),
      const Locale('fr'),
      const Locale('de'),
    ];
    final titles = <String>{};
    for (final locale in locales) {
      final l10n = lookupAppLocalizations(locale);
      expect(l10n.walkthroughMayorName, isNotEmpty);
      expect(l10n.walkthroughShowMeBtn, isNotEmpty);
      expect(l10n.walkthroughLaunchBtn, isNotEmpty);
      expect(l10n.walkthroughStageTitle(0), isNotEmpty);
      expect(l10n.walkthroughStageTitle(1), isNotEmpty);
      expect(l10n.walkthroughStageTitle(2), isNotEmpty);
      titles.add(l10n.walkthroughStageTitle(0));
    }
    expect(titles.length, equals(5));
  });

  for (final (label, size, scale) in const <(String, Size, double)>[
    ('390x844 portrait 1.0x', Size(390, 844), 1.0),
    ('390x844 portrait 1.3x', Size(390, 844), 1.3),
    ('800x360 landscape 1.0x', Size(800, 360), 1.0),
    ('800x360 landscape 1.3x', Size(800, 360), 1.3),
  ]) {
    testWidgets(
      'MayorSunnyGuideCard and Help modal render with zero overflow on $label',
      (WidgetTester tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final controller = SolvilleController(
          soundService: CozySoundService(silentPlatformOutput: true),
        );
        await controller.initialize();

        await tester.pumpWidget(SolvilleApp(controller: controller));
        await tester.pump(const Duration(milliseconds: 80));
        expect(
          find.byKey(const ValueKey<String>('mayor_sunny_guide_card')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull, reason: 'HUD overflow on $label');

        final helpFinder = find.byIcon(Icons.help_outline_rounded);
        await tester.ensureVisible(helpFinder);
        await tester.pump();
        await tester.tap(helpFinder);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byType(Dialog), findsOneWidget);
        expect(
          tester.takeException(),
          isNull,
          reason: 'Help modal overflow on $label',
        );

        await tester.binding.handlePopRoute();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        await teardownApp(tester, controller);
      },
    );
  }
}
