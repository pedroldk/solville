import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solville/data/repositories/save_game_repository.dart';
import 'package:solville/data/services/cozy_sound_service.dart';
import 'package:solville/domain/models/catalog.dart';
import 'package:solville/domain/models/entitlement_state.dart';
import 'package:solville/domain/models/game_state.dart';
import 'package:solville/domain/models/grid_pos.dart';
import 'package:solville/domain/models/market_state.dart';
import 'package:solville/domain/models/tile_state.dart';
import 'package:solville/domain/simulation/farm_map_generator.dart';
import 'package:solville/domain/simulation/farm_simulation_engine.dart';
import 'package:solville/game/solville_game.dart';
import 'package:solville/main.dart';
import 'package:solville/ui/theme/solville_theme.dart';
import 'package:solville/ui/view_models/solville_controller.dart';
import 'package:solville/ui/widgets/solville_icons.dart';

/// Deterministic Google Play Store screenshot generator for Solville.
///
/// Produces 6 feature-focused 1080×1920 phone portrait PNGs in
/// `store_assets/play_store/screenshots/` and 6 1920×1080 tablet/landscape PNGs
/// in `store_assets/play_store/screenshots_tablet/`, each showcasing a live
/// in-action [SolvilleApp] / [SolvilleGame] diorama inside a storybook frame.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
    'Generates 6 phone (1080x1920) and 6 tablet (1920x1080) Play Store screenshots',
    (tester) async {
      await tester.runAsync(_loadGoogleSansFlexFonts);

      final phoneOutDir = Directory('store_assets/play_store/screenshots');
      final tabletOutDir = Directory(
        'store_assets/play_store/screenshots_tablet',
      );
      phoneOutDir.createSync(recursive: true);
      tabletOutDir.createSync(recursive: true);

      final scenes = _buildShowcaseScenes();

      for (final scene in scenes) {
        await _renderAndSaveScene(
          tester: tester,
          scene: scene,
          isTablet: false,
          outputPath: '${phoneOutDir.path}/${scene.fileName}',
        );
        await _renderAndSaveScene(
          tester: tester,
          scene: scene,
          isTablet: true,
          outputPath: '${tabletOutDir.path}/${scene.fileName}',
        );
      }

      for (final scene in scenes) {
        final phoneFile = File('${phoneOutDir.path}/${scene.fileName}');
        final tabletFile = File('${tabletOutDir.path}/${scene.fileName}');
        expect(phoneFile.existsSync(), isTrue, reason: phoneFile.path);
        expect(tabletFile.existsSync(), isTrue, reason: tabletFile.path);
        expect(phoneFile.lengthSync(), greaterThan(50000));
        expect(tabletFile.lengthSync(), greaterThan(50000));
      }
    },
  );
}

Future<void> _loadGoogleSansFlexFonts() async {
  final fontBytes = <Uint8List>[];
  const fontFiles = <String>[
    'assets/fonts/GoogleSansFlex-Regular.ttf',
    'assets/fonts/GoogleSansFlex-SemiBold.ttf',
    'assets/fonts/GoogleSansFlex-Bold.ttf',
    'assets/fonts/GoogleSansFlex-ExtraBold.ttf',
  ];
  for (final path in fontFiles) {
    fontBytes.add(await File(path).readAsBytes());
  }

  // Optional OS emoji/symbol fallback so unicode emojis render cleanly in headless tests
  final emojiFallbackPaths = <String>[
    r'C:\Windows\Fonts\seguiemj.ttf',
    r'C:\Windows\Fonts\seguisym.ttf',
    '/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf',
  ];
  final fallbackBytes = <Uint8List>[];
  for (final p in emojiFallbackPaths) {
    final f = File(p);
    if (f.existsSync()) {
      fallbackBytes.add(await f.readAsBytes());
    }
  }

  final gsfLoader = FontLoader('GoogleSansFlex');
  for (final bytes in fontBytes) {
    gsfLoader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
  }
  for (final bytes in fallbackBytes) {
    gsfLoader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
  }
  await gsfLoader.load();

  // Override default test Ahem family so Flame canvas TextPainter renders readable text
  final ahemLoader = FontLoader('Ahem');
  ahemLoader.addFont(
    Future<ByteData>.value(ByteData.sublistView(fontBytes[2])),
  );
  for (final bytes in fallbackBytes) {
    ahemLoader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
  }
  await ahemLoader.load();

  // Load MaterialIcons from Flutter SDK cache so Icon(...) widgets render crisply
  final materialIconsFile = await _findMaterialIconsFontFile();
  if (materialIconsFile != null) {
    final miBytes = await materialIconsFile.readAsBytes();
    final miLoader = FontLoader('MaterialIcons');
    miLoader.addFont(Future<ByteData>.value(ByteData.sublistView(miBytes)));
    await miLoader.load();
  }
}

Future<File?> _findMaterialIconsFontFile() async {
  final candidates = <String>[];
  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot != null && flutterRoot.isNotEmpty) {
    candidates.add(
      '$flutterRoot/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
    );
  }
  // Common Windows/macOS/Linux locations & PATH lookup
  candidates.add(
    r'C:\src\flutter\bin\cache\artifacts\material_fonts\materialicons-regular.otf',
  );
  final pathEnv = Platform.environment['PATH'] ?? '';
  for (final dir in pathEnv.split(Platform.isWindows ? ';' : ':')) {
    if (dir.toLowerCase().contains('flutter')) {
      final parent = Directory(dir).parent.path;
      candidates.add(
        '$parent/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
      );
    }
  }
  for (final path in candidates) {
    final f = File(path);
    if (f.existsSync()) return f;
  }
  return null;
}

class _FeaturePillSpec {
  const _FeaturePillSpec({required this.icon, required this.label});

  final SolvilleIconKind icon;
  final String label;
}

class _ShowcaseSceneSpec {
  const _ShowcaseSceneSpec({
    required this.fileName,
    required this.eyebrow,
    required this.headline,
    required this.subtitle,
    required this.pills,
    required this.skyTop,
    required this.skyMid,
    required this.skyBottom,
    required this.accentColor,
    required this.cameraTarget,
    required this.phoneZoom,
    required this.tabletZoom,
    required this.stateBuilder,
    this.inspectedTile,
    this.simEvents = const <SimEvent>[],
  });

  final String fileName;
  final String eyebrow;
  final String headline;
  final String subtitle;
  final List<_FeaturePillSpec> pills;
  final Color skyTop;
  final Color skyMid;
  final Color skyBottom;
  final Color accentColor;
  final GridPos cameraTarget;
  final double phoneZoom;
  final double tabletZoom;
  final GameState Function() stateBuilder;
  final GridPos? inspectedTile;
  final List<SimEvent> simEvents;
}

Future<void> _renderAndSaveScene({
  required WidgetTester tester,
  required _ShowcaseSceneSpec scene,
  required bool isTablet,
  required String outputPath,
}) async {
  final canvasSize = isTablet
      ? const Size(1920, 1080)
      : const Size(1080, 1920);
  final gameLogicalSize = isTablet
      ? const Size(1200, 600)
      : const Size(465, 820);

  tester.view.physicalSize = canvasSize;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final showMayorSunnyTip = scene.fileName == '03_village_market.png';
  SharedPreferences.setMockInitialValues(
    showMayorSunnyTip
        ? <String, Object>{}
        : <String, Object>{
            'solville_walkthrough_dismissed_v1': <String>[
              'marketOrders',
              'shopUpgrades',
              'animalsAndKettle',
              'islandExpansion',
            ],
            'solville_walkthrough_celebrated_v1': true,
          },
  );

  final gameState = scene.stateBuilder();
  await SaveGameRepository().saveGame(gameState);

  final controller = SolvilleController(
    soundService: CozySoundService(silentPlatformOutput: true),
    initialEntitlements: const EntitlementState(hasLifetimePass: true),
  );
  await controller.initialize();
  if (scene.inspectedTile != null) {
    controller.inspectTile(scene.inspectedTile);
  }

  final captureKey = GlobalKey();
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: RepaintBoundary(
        key: captureKey,
        child: _StorybookShowcaseFrame(
          scene: scene,
          isTablet: isTablet,
          gameLogicalSize: gameLogicalSize,
          controller: controller,
        ),
      ),
    ),
  );

  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 40));
  });
  await tester.pump(const Duration(milliseconds: 80));

  final gameFinder = find.byType(GameWidget<SolvilleGame>);
  expect(gameFinder, findsOneWidget);
  final game = tester.widget<GameWidget<SolvilleGame>>(gameFinder).game!;

  final targetWorld = game.iso.tileCenterToWorld(scene.cameraTarget);
  game.camera.viewfinder.position = Vector2(targetWorld.x, targetWorld.y - 8);
  game.camera.viewfinder.zoom = isTablet ? scene.tabletZoom : scene.phoneZoom;

  for (final event in scene.simEvents) {
    controller.onVisualSimEvent?.call(event);
  }
  game.update(0.20);
  await tester.pump(const Duration(milliseconds: 60));
  expect(tester.takeException(), isNull);

  final boundary =
      captureKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final pngBytes = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1.0);
    try {
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  });

  expect(pngBytes, isNotNull);
  File(outputPath).writeAsBytesSync(pngBytes!);

  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  controller.dispose();
}

class _StorybookShowcaseFrame extends StatelessWidget {
  const _StorybookShowcaseFrame({
    required this.scene,
    required this.isTablet,
    required this.gameLogicalSize,
    required this.controller,
  });

  final _ShowcaseSceneSpec scene;
  final bool isTablet;
  final Size gameLogicalSize;
  final SolvilleController controller;

  @override
  Widget build(BuildContext context) {
    final screenScale = isTablet ? 1.35 : (860.0 / gameLogicalSize.width);
    final frameWidth = gameLogicalSize.width * screenScale;
    final frameHeight = gameLogicalSize.height * screenScale;

    return SizedBox(
      width: isTablet ? 1920 : 1080,
      height: isTablet ? 1080 : 1920,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          CustomPaint(
            painter: _StorybookBackdropPainter(
              skyTop: scene.skyTop,
              skyMid: scene.skyMid,
              skyBottom: scene.skyBottom,
              accentColor: scene.accentColor,
              isTablet: isTablet,
            ),
          ),
          if (isTablet)
            Padding(
              padding: const EdgeInsets.fromLTRB(72, 34, 72, 26),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  _TabletHeader(scene: scene),
                  _DeviceBezelFrame(
                    width: frameWidth,
                    height: frameHeight,
                    gameLogicalSize: gameLogicalSize,
                    cornerRadius: 28,
                    bezelThickness: 12,
                    controller: controller,
                  ),
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(54, 46, 54, 34),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  _PhoneHeader(scene: scene),
                  _DeviceBezelFrame(
                    width: frameWidth,
                    height: frameHeight,
                    gameLogicalSize: gameLogicalSize,
                    cornerRadius: 38,
                    bezelThickness: 13,
                    controller: controller,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _PhoneHeader extends StatelessWidget {
  const _PhoneHeader({required this.scene});

  final _ShowcaseSceneSpec scene;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _EyebrowBadge(label: scene.eyebrow, accentColor: scene.accentColor),
        const SizedBox(height: 14),
        Text(
          scene.headline,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: 'GoogleSansFlex',
            fontSize: 64,
            fontWeight: FontWeight.w800,
            height: 1.05,
            letterSpacing: -0.8,
            color: Colors.white,
            decoration: TextDecoration.none,
            shadows: <Shadow>[
              Shadow(
                color: Color(0xCC3E2723),
                offset: Offset(0, 4),
                blurRadius: 0,
              ),
              Shadow(
                color: Color(0x5524160E),
                offset: Offset(0, 10),
                blurRadius: 18,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          scene.subtitle,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: 'GoogleSansFlex',
            fontSize: 27,
            fontWeight: FontWeight.w600,
            height: 1.2,
            color: Color(0xFFFFFDF6),
            decoration: TextDecoration.none,
            shadows: <Shadow>[
              Shadow(
                color: Color(0x8824160E),
                offset: Offset(0, 2),
                blurRadius: 6,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: <Widget>[
            for (final pill in scene.pills) _FeaturePill(spec: pill),
          ],
        ),
      ],
    );
  }
}

class _TabletHeader extends StatelessWidget {
  const _TabletHeader({required this.scene});

  final _ShowcaseSceneSpec scene;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _EyebrowBadge(
                label: scene.eyebrow,
                accentColor: scene.accentColor,
              ),
              const SizedBox(height: 10),
              Text(
                scene.headline,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'GoogleSansFlex',
                  fontSize: 54,
                  fontWeight: FontWeight.w800,
                  height: 1.05,
                  letterSpacing: -0.6,
                  color: Colors.white,
                  decoration: TextDecoration.none,
                  shadows: <Shadow>[
                    Shadow(
                      color: Color(0xCC3E2723),
                      offset: Offset(0, 3.5),
                      blurRadius: 0,
                    ),
                    Shadow(
                      color: Color(0x4D24160E),
                      offset: Offset(0, 8),
                      blurRadius: 14,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                scene.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'GoogleSansFlex',
                  fontSize: 23,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFFFFDF6),
                  decoration: TextDecoration.none,
                  shadows: <Shadow>[
                    Shadow(
                      color: Color(0x8824160E),
                      offset: Offset(0, 2),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 28),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 12,
          runSpacing: 10,
          children: <Widget>[
            for (final pill in scene.pills) _FeaturePill(spec: pill),
          ],
        ),
      ],
    );
  }
}

class _EyebrowBadge extends StatelessWidget {
  const _EyebrowBadge({required this.label, required this.accentColor});

  final String label;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFFFFF8DC), Color(0xFFFFE082)],
        ),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: SolvilleTheme.timberDark, width: 2.2),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x883E2723),
            offset: Offset(0, 3),
            blurRadius: 0,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 11,
            height: 11,
            decoration: BoxDecoration(
              color: accentColor,
              shape: BoxShape.circle,
              border: Border.all(color: SolvilleTheme.timberDark, width: 1.5),
            ),
          ),
          const SizedBox(width: 9),
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'GoogleSansFlex',
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
              color: SolvilleTheme.timberDark,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );
  }
}

class _FeaturePill extends StatelessWidget {
  const _FeaturePill({required this.spec});

  final _FeaturePillSpec spec;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFFFFFFFF), Color(0xFFFFF3D6)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: SolvilleTheme.cedarDark, width: 2.2),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: SolvilleTheme.cedarDark,
            offset: Offset(0, 3.5),
            blurRadius: 0,
          ),
          BoxShadow(
            color: Color(0x3324160E),
            offset: Offset(0, 7),
            blurRadius: 12,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SolvilleIcon(kind: spec.icon, size: 22),
          const SizedBox(width: 8),
          Text(
            spec.label,
            style: const TextStyle(
              fontFamily: 'GoogleSansFlex',
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: SolvilleTheme.timberDark,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );
  }
}

class _DeviceBezelFrame extends StatelessWidget {
  const _DeviceBezelFrame({
    required this.width,
    required this.height,
    required this.gameLogicalSize,
    required this.cornerRadius,
    required this.bezelThickness,
    required this.controller,
  });

  final double width;
  final double height;
  final Size gameLogicalSize;
  final double cornerRadius;
  final double bezelThickness;
  final SolvilleController controller;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width + bezelThickness * 2,
      height: height + bezelThickness * 2,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color(0xFF5D4037),
            Color(0xFF3E2723),
            Color(0xFF2B1B17),
          ],
        ),
        borderRadius: BorderRadius.circular(cornerRadius + bezelThickness * 0.5),
        border: Border.all(color: const Color(0xFFFFE57F), width: 3.0),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x6624160E),
            offset: Offset(0, 20),
            blurRadius: 38,
          ),
          BoxShadow(
            color: Color(0x443E2723),
            offset: Offset(0, 6),
            blurRadius: 0,
          ),
        ],
      ),
      padding: EdgeInsets.all(bezelThickness),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(cornerRadius),
        child: FittedBox(
          fit: BoxFit.fill,
          child: SizedBox(
            width: gameLogicalSize.width,
            height: gameLogicalSize.height,
            child: MediaQuery(
              data: MediaQueryData(
                size: gameLogicalSize,
                devicePixelRatio: 1.0,
              ),
              child: SolvilleApp(controller: controller),
            ),
          ),
        ),
      ),
    );
  }
}

class _StorybookBackdropPainter extends CustomPainter {
  const _StorybookBackdropPainter({
    required this.skyTop,
    required this.skyMid,
    required this.skyBottom,
    required this.accentColor,
    required this.isTablet,
  });

  final Color skyTop;
  final Color skyMid;
  final Color skyBottom;
  final Color accentColor;
  final bool isTablet;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final bgPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(0, size.height),
        <Color>[skyTop, skyMid, skyBottom],
        const <double>[0.0, 0.52, 1.0],
      );
    canvas.drawRect(rect, bgPaint);

    // Subtle sunlit radial glow behind the header & top of device
    final sunCenter = Offset(
      isTablet ? size.width * 0.25 : size.width * 0.5,
      isTablet ? size.height * 0.14 : size.height * 0.12,
    );
    final sunGlow = Paint()
      ..shader = ui.Gradient.radial(
        sunCenter,
        size.width * 0.55,
        <Color>[
          accentColor.withValues(alpha: 0.28),
          const Color(0x22FFF8E1),
          const Color(0x00FFFFFF),
        ],
        const <double>[0.0, 0.45, 1.0],
      );
    canvas.drawRect(rect, sunGlow);

    // Soft floating storybook clouds
    final cloudPaint = Paint()..color = Colors.white.withValues(alpha: 0.22);
    _drawCloud(canvas, Offset(size.width * 0.12, size.height * 0.18), 110, cloudPaint);
    _drawCloud(canvas, Offset(size.width * 0.88, size.height * 0.20), 130, cloudPaint);
    _drawCloud(canvas, Offset(size.width * 0.08, size.height * 0.62), 95, cloudPaint);
    _drawCloud(canvas, Offset(size.width * 0.92, size.height * 0.58), 105, cloudPaint);

    // Rolling warm meadow hill silhouettes along the lower backdrop
    final backHill = Path()
      ..moveTo(0, size.height * 0.80)
      ..quadraticBezierTo(
        size.width * 0.28,
        size.height * 0.72,
        size.width * 0.58,
        size.height * 0.78,
      )
      ..quadraticBezierTo(
        size.width * 0.82,
        size.height * 0.83,
        size.width,
        size.height * 0.74,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      backHill,
      Paint()..color = const Color(0xFF43A047).withValues(alpha: 0.24),
    );

    final frontHill = Path()
      ..moveTo(0, size.height * 0.88)
      ..quadraticBezierTo(
        size.width * 0.34,
        size.height * 0.83,
        size.width * 0.68,
        size.height * 0.89,
      )
      ..quadraticBezierTo(
        size.width * 0.86,
        size.height * 0.92,
        size.width,
        size.height * 0.85,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      frontHill,
      Paint()..color = const Color(0xFF2E7D32).withValues(alpha: 0.22),
    );
  }

  void _drawCloud(Canvas canvas, Offset center, double width, Paint paint) {
    final r = width * 0.22;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: width, height: r * 1.4),
        Radius.circular(r),
      ),
      paint,
    );
    canvas.drawCircle(center + Offset(-width * 0.2, -r * 0.45), r * 0.9, paint);
    canvas.drawCircle(center + Offset(width * 0.1, -r * 0.6), r * 1.05, paint);
  }

  @override
  bool shouldRepaint(covariant _StorybookBackdropPainter oldDelegate) => false;
}

List<_ShowcaseSceneSpec> _buildShowcaseScenes() {
  return <_ShowcaseSceneSpec>[
    _ShowcaseSceneSpec(
      fileName: '01_cozy_farming.png',
      eyebrow: '2.5D COZY FARMING SIM',
      headline: 'Plant, Water & Grow',
      subtitle: 'Tap 1–3× to Dig, Sow & Water — zero stress, zero timers',
      pills: const <_FeaturePillSpec>[
        _FeaturePillSpec(icon: SolvilleIconKind.smartHand, label: '3-Tap Combos'),
        _FeaturePillSpec(icon: SolvilleIconKind.seeds, label: '6 Vibrant Crops'),
        _FeaturePillSpec(icon: SolvilleIconKind.waterCan, label: 'Auto-Well Refill'),
      ],
      skyTop: const Color(0xFF1E88E5),
      skyMid: const Color(0xFF4FC3F7),
      skyBottom: const Color(0xFFAED581),
      accentColor: const Color(0xFFFFCA28),
      cameraTarget: const GridPos(5, 4),
      phoneZoom: 1.08,
      tabletZoom: 1.24,
      inspectedTile: const GridPos(4, 3),
      stateBuilder: _buildFarmingSceneState,
      simEvents: const <SimEvent>[
        SimEvent(type: SimEventType.water, tile: GridPos(5, 4)),
        SimEvent(type: SimEventType.butterflyBoop, tile: GridPos(6, 3)),
      ],
    ),
    _ShowcaseSceneSpec(
      fileName: '02_vibrant_harvest.png',
      eyebrow: 'LIVING SOIL & GOLDEN YIELDS',
      headline: 'Harvest Stacked Crates',
      subtitle: 'Enrich beds with Compost for +35% speed & Golden 2× crops',
      pills: const <_FeaturePillSpec>[
        _FeaturePillSpec(icon: SolvilleIconKind.sparkleCompost, label: 'Golden 2× Crops'),
        _FeaturePillSpec(icon: SolvilleIconKind.barnCrate, label: 'Stack 4× Crates'),
        _FeaturePillSpec(icon: SolvilleIconKind.waterCan, label: '3×3 & 5×5 Mist'),
      ],
      skyTop: const Color(0xFF2E7D32),
      skyMid: const Color(0xFF66BB6A),
      skyBottom: const Color(0xFFFFE082),
      accentColor: const Color(0xFFFFB300),
      cameraTarget: const GridPos(5, 5),
      phoneZoom: 1.05,
      tabletZoom: 1.20,
      stateBuilder: _buildHarvestSceneState,
      simEvents: const <SimEvent>[
        SimEvent(type: SimEventType.sprinklerPulse, tile: GridPos(7, 5)),
        SimEvent(type: SimEventType.shopPurchase, tile: GridPos(4, 5)),
      ],
    ),
    _ShowcaseSceneSpec(
      fileName: '03_village_market.png',
      eyebrow: 'BUSTLING VILLAGE MARKET',
      headline: 'Catch +45% Market Booms',
      subtitle: 'Stock your stall, charm villagers & fulfill Express Orders',
      pills: const <_FeaturePillSpec>[
        _FeaturePillSpec(icon: SolvilleIconKind.marketChart, label: 'Boom +45% Prices'),
        _FeaturePillSpec(icon: SolvilleIconKind.sunCoin, label: 'Village Rush 1.65×'),
        _FeaturePillSpec(icon: SolvilleIconKind.trophy, label: 'Express Orders'),
      ],
      skyTop: const Color(0xFFE65100),
      skyMid: const Color(0xFFFF8F00),
      skyBottom: const Color(0xFFFFE082),
      accentColor: const Color(0xFFFF7043),
      cameraTarget: const GridPos(5, 2),
      phoneZoom: 1.12,
      tabletZoom: 1.28,
      inspectedTile: FarmMapGenerator.marketStallPos,
      stateBuilder: _buildMarketSceneState,
      simEvents: const <SimEvent>[
        SimEvent(type: SimEventType.shopPurchase, tile: FarmMapGenerator.marketStallPos),
        SimEvent(type: SimEventType.butterflyBoop, tile: GridPos(4, 2)),
      ],
    ),
    _ShowcaseSceneSpec(
      fileName: '04_animals_artisan.png',
      eyebrow: 'ANIMALS, ORCHARDS & CRAFT',
      headline: 'Animals & Artisan Kettle',
      subtitle: 'Raise hens, bees & cows — simmer jams & Pumpkin Lattes',
      pills: const <_FeaturePillSpec>[
        _FeaturePillSpec(icon: SolvilleIconKind.sparkleCompost, label: 'Lavender +35%'),
        _FeaturePillSpec(icon: SolvilleIconKind.shopBasket, label: 'Artisan Kettle'),
        _FeaturePillSpec(icon: SolvilleIconKind.seeds, label: 'Lemon Orchards'),
      ],
      skyTop: const Color(0xFF00796B),
      skyMid: const Color(0xFF26A69A),
      skyBottom: const Color(0xFFFFF59D),
      accentColor: const Color(0xFFFFCA28),
      cameraTarget: const GridPos(5, 6),
      phoneZoom: 1.06,
      tabletZoom: 1.20,
      inspectedTile: const GridPos(4, 6),
      stateBuilder: _buildAnimalsArtisanSceneState,
      simEvents: const <SimEvent>[
        SimEvent(type: SimEventType.sprinklerPulse, tile: GridPos(6, 6)),
        SimEvent(type: SimEventType.butterflyBoop, tile: GridPos(5, 5)),
      ],
    ),
    _ShowcaseSceneSpec(
      fileName: '05_island_expansion.png',
      eyebrow: 'EXPANSIVE ISLAND WORLD',
      headline: 'Grow Up to 35×35 Isles',
      subtitle: 'Unlock 8 deeds & discover Oasis Fountains and Shrines',
      pills: const <_FeaturePillSpec>[
        _FeaturePillSpec(icon: SolvilleIconKind.crown, label: '8 Island Deeds'),
        _FeaturePillSpec(icon: SolvilleIconKind.sunrise, label: 'Hidden Shrines'),
        _FeaturePillSpec(icon: SolvilleIconKind.hammer, label: 'Sunstone Paths'),
      ],
      skyTop: const Color(0xFF0277BD),
      skyMid: const Color(0xFF29B6F6),
      skyBottom: const Color(0xFF80CBC4),
      accentColor: const Color(0xFF26C6DA),
      cameraTarget: const GridPos(7, 7),
      phoneZoom: 0.72,
      tabletZoom: 0.84,
      stateBuilder: _buildExpansionSceneState,
      simEvents: const <SimEvent>[
        SimEvent(type: SimEventType.butterflyBoop, tile: GridPos(8, 7)),
      ],
    ),
    _ShowcaseSceneSpec(
      fileName: '06_family_adfree.png',
      eyebrow: 'FAMILY-FRIENDLY & 100% AD-FREE',
      headline: 'Pure Cozy Play, Zero Ads',
      subtitle: 'Soothing soundscapes, offline play & child-safe design',
      pills: const <_FeaturePillSpec>[
        _FeaturePillSpec(icon: SolvilleIconKind.crown, label: 'Zero Ads Ever'),
        _FeaturePillSpec(icon: SolvilleIconKind.musicLullaby, label: '4 Soundscapes'),
        _FeaturePillSpec(icon: SolvilleIconKind.padlock, label: 'Kid-Safe Gate'),
      ],
      skyTop: const Color(0xFF4527A0),
      skyMid: const Color(0xFFAB47BC),
      skyBottom: const Color(0xFFFFB74D),
      accentColor: const Color(0xFFFFD54F),
      cameraTarget: const GridPos(4, 4),
      phoneZoom: 1.04,
      tabletZoom: 1.18,
      stateBuilder: _buildFamilyAdFreeSceneState,
      simEvents: const <SimEvent>[
        SimEvent(type: SimEventType.butterflyBoop, tile: GridPos(5, 4)),
      ],
    ),
  ];
}

void _setTile(
  List<TileState> tiles,
  int size,
  int x,
  int y,
  TileState tile,
) {
  tiles[y * size + x] = tile;
}

GameState _buildFarmingSceneState() {
  final base = FarmSimulationEngine(random: math.Random(101)).createNewGame();
  final size = base.gridSize;
  final tiles = List<TileState>.from(base.tiles);

  // Vibrant starter garden rows with Sunripe Tomatoes, Carrots & Strawberries
  _setTile(
    tiles,
    size,
    4,
    3,
    const TileState(
      ground: GroundType.soil,
      moisture: 0.92,
      fertilized: true,
      crop: PlantedCrop(cropId: ProductId.tomato, growth: 1.0, harvestsLeft: 3),
    ),
  );
  _setTile(
    tiles,
    size,
    5,
    3,
    const TileState(
      ground: GroundType.soil,
      moisture: 0.85,
      crop: PlantedCrop(cropId: ProductId.tomato, growth: 0.82, harvestsLeft: 3),
    ),
  );
  _setTile(
    tiles,
    size,
    6,
    3,
    const TileState(
      ground: GroundType.soil,
      moisture: 0.78,
      crop: PlantedCrop(cropId: ProductId.carrot, growth: 0.55, harvestsLeft: 1),
    ),
  );
  _setTile(
    tiles,
    size,
    4,
    4,
    const TileState(
      ground: GroundType.soil,
      moisture: 0.90,
      crop: PlantedCrop(
        cropId: ProductId.strawberry,
        growth: 1.0,
        harvestsLeft: 3,
      ),
    ),
  );
  _setTile(
    tiles,
    size,
    5,
    4,
    const TileState(
      ground: GroundType.soil,
      moisture: 0.88,
      fertilized: true,
      crop: PlantedCrop(cropId: ProductId.carrot, growth: 1.0, harvestsLeft: 1),
    ),
  );
  _setTile(
    tiles,
    size,
    6,
    4,
    const TileState(ground: GroundType.soil, moisture: 0.65),
  );
  _setTile(
    tiles,
    size,
    7,
    4,
    const TileState(
      ground: GroundType.grass,
      structure: StructureType.sprinklerRotary,
    ),
  );
  _setTile(
    tiles,
    size,
    3,
    5,
    const TileState(
      ground: GroundType.stonePath,
      structure: StructureType.lantern,
    ),
  );

  return base.copyWith(
    coins: 245,
    day: 4,
    dayProgress: 0.26,
    weather: WeatherType.sunny,
    onboardingStep: 3,
    claimedQuestsCount: 4,
    upgradeTiers: const <UpgradeTrack, int>{
      UpgradeTrack.wateringCan: 1,
      UpgradeTrack.crateStacker: 2,
    },
    unlockedSeeds: const <ProductId>{
      ProductId.tomato,
      ProductId.carrot,
      ProductId.strawberry,
      ProductId.corn,
    },
    tiles: tiles,
    farmer: const FarmerState(
      x: 5.0,
      y: 4.0,
      waterCharges: 8,
      workTimer: 0.25,
    ),
  );
}

GameState _buildHarvestSceneState() {
  final base = FarmSimulationEngine(random: math.Random(202)).createNewGame();
  final size = base.gridSize;
  final tiles = List<TileState>.from(base.tiles);

  final rows = <(int, int, ProductId, bool, double)>[
    (3, 4, ProductId.strawberry, false, 1.0),
    (4, 4, ProductId.strawberry, true, 1.0),
    (5, 4, ProductId.tomato, false, 1.0),
    (6, 4, ProductId.corn, false, 1.0),
    (7, 4, ProductId.corn, true, 1.0),
    (3, 5, ProductId.pumpkin, false, 1.0),
    (4, 5, ProductId.pumpkin, true, 1.0),
    (5, 5, ProductId.lavender, false, 1.0),
    (6, 5, ProductId.lavender, false, 1.0),
    (3, 6, ProductId.carrot, false, 1.0),
    (4, 6, ProductId.tomato, false, 1.0),
    (5, 6, ProductId.corn, false, 0.9),
  ];
  for (final (x, y, cropId, golden, g) in rows) {
    _setTile(
      tiles,
      size,
      x,
      y,
      TileState(
        ground: GroundType.soil,
        moisture: 0.95,
        fertilized: true,
        crop: PlantedCrop(
          cropId: cropId,
          growth: g,
          harvestsLeft: SolvilleCatalog.crops[cropId]!.maxHarvests,
          isGolden: golden,
        ),
      ),
    );
  }
  _setTile(
    tiles,
    size,
    7,
    5,
    const TileState(
      ground: GroundType.grass,
      structure: StructureType.sprinklerSolar,
    ),
  );
  _setTile(
    tiles,
    size,
    6,
    6,
    const TileState(ground: GroundType.stonePath, droppedCrate: ProductId.pumpkin),
  );

  return base.copyWith(
    coins: 680,
    day: 9,
    dayProgress: 0.40,
    weather: WeatherType.goldenBreeze,
    onboardingStep: 3,
    claimedQuestsCount: 6,
    upgradeTiers: const <UpgradeTrack, int>{
      UpgradeTrack.wateringCan: 2,
      UpgradeTrack.crateStacker: 2,
    },
    unlockedTrophies: const <String>{
      'first_sprout',
      'market_debut',
      'green_thumb',
      'hydration_hero',
      'stack_master',
      'master_composter',
    },
    unlockedSeeds: ProductId.values.where((p) => p.isCrop).toSet(),
    tiles: tiles,
    farmer: const FarmerState(
      x: 4.5,
      y: 5.0,
      waterCharges: 16,
      carriedCrates: <ProductId>[
        ProductId.tomato,
        ProductId.strawberry,
        ProductId.pumpkin,
      ],
      workTimer: 0.2,
    ),
  );
}

GameState _buildMarketSceneState() {
  final base = FarmSimulationEngine(random: math.Random(303)).createNewGame();
  final size = base.gridSize;
  final tiles = List<TileState>.from(base.tiles);

  for (var x = 2; x <= 8; x++) {
    _setTile(
      tiles,
      size,
      x,
      2,
      const TileState(ground: GroundType.stonePath),
    );
  }
  _setTile(
    tiles,
    size,
    4,
    2,
    const TileState(
      ground: GroundType.stonePath,
      structure: StructureType.flowerArch,
    ),
  );
  _setTile(
    tiles,
    size,
    6,
    2,
    const TileState(
      ground: GroundType.stonePath,
      structure: StructureType.flowerArch,
    ),
  );
  _setTile(
    tiles,
    size,
    3,
    1,
    const TileState(
      ground: GroundType.cobbleLane,
      structure: StructureType.lantern,
    ),
  );
  _setTile(
    tiles,
    size,
    7,
    1,
    const TileState(
      ground: GroundType.cobbleLane,
      structure: StructureType.lantern,
    ),
  );
  _setTile(
    tiles,
    size,
    4,
    4,
    const TileState(
      ground: GroundType.soil,
      moisture: 0.90,
      crop: PlantedCrop(cropId: ProductId.pumpkin, growth: 1.0, harvestsLeft: 1),
    ),
  );
  _setTile(
    tiles,
    size,
    5,
    4,
    const TileState(
      ground: GroundType.soil,
      moisture: 0.90,
      crop: PlantedCrop(
        cropId: ProductId.strawberry,
        growth: 1.0,
        harvestsLeft: 3,
      ),
    ),
  );

  return base.copyWith(
    coins: 1240,
    lifetimeCoinsEarned: 1840,
    day: 12,
    dayProgress: 0.36,
    weather: WeatherType.sunny,
    onboardingStep: 3,
    claimedQuestsCount: 10,
    upgradeTiers: const <UpgradeTrack, int>{
      UpgradeTrack.wateringCan: 1,
      UpgradeTrack.crateStacker: 2,
    },
    unlockedTrophies: const <String>{
      'first_sprout',
      'market_debut',
      'green_thumb',
      'savvy_trader',
      'village_darling',
    },
    tiles: tiles,
    market: MarketState(
      trends: const <ProductId, MarketTrend>{
        ProductId.pumpkin: MarketTrend.boom,
        ProductId.berryJam: MarketTrend.boom,
        ProductId.strawberry: MarketTrend.high,
        ProductId.honey: MarketTrend.high,
        ProductId.tomato: MarketTrend.steady,
      },
      stallCrates: const <ProductId>[
        ProductId.berryJam,
        ProductId.pumpkin,
        ProductId.strawberry,
        ProductId.honey,
        ProductId.tomato,
        ProductId.lemon,
      ],
      pricing: PricingStance.premium,
      sunnySurgeActive: true,
      rushSecondsRemaining: 22.0,
      dailyRequest: const VillageRequest(
        villagerName: 'Chef Clara',
        product: ProductId.strawberry,
        requiredCount: 3,
        deliveredCount: 2,
        bonusReward: 75,
      ),
    ),
    farmer: const FarmerState(
      x: 5.0,
      y: 2.0,
      waterCharges: 10,
      carriedCrates: <ProductId>[ProductId.pumpkin, ProductId.berryJam],
      workTimer: 0.3,
    ),
  );
}

GameState _buildAnimalsArtisanSceneState() {
  final base = FarmSimulationEngine(random: math.Random(404)).createNewGame();
  final size = base.gridSize;
  final tiles = List<TileState>.from(base.tiles);

  _setTile(
    tiles,
    size,
    3,
    5,
    const TileState(
      ground: GroundType.grass,
      structure: StructureType.lemonTree,
      producerCrates: 2,
    ),
  );
  _setTile(
    tiles,
    size,
    4,
    5,
    const TileState(
      ground: GroundType.grass,
      structure: StructureType.lemonTree,
      producerProgress: 0.75,
    ),
  );
  _setTile(
    tiles,
    size,
    5,
    5,
    const TileState(
      ground: GroundType.soil,
      moisture: 0.90,
      crop: PlantedCrop(
        cropId: ProductId.lavender,
        growth: 1.0,
        harvestsLeft: 2,
      ),
    ),
  );
  _setTile(
    tiles,
    size,
    6,
    5,
    const TileState(
      ground: GroundType.soil,
      moisture: 0.90,
      crop: PlantedCrop(
        cropId: ProductId.lavender,
        growth: 1.0,
        harvestsLeft: 2,
      ),
    ),
  );
  _setTile(
    tiles,
    size,
    4,
    6,
    const TileState(
      ground: GroundType.stonePath,
      structure: StructureType.artisanPress,
      producerActive: true,
      producerProgress: 0.72,
      kettleRecipe: KettleRecipeId.berryJam,
    ),
  );
  _setTile(
    tiles,
    size,
    5,
    6,
    const TileState(
      ground: GroundType.grass,
      structure: StructureType.henhouse,
      animal: AnimalUnitState(type: AnimalType.chicken, readyCrates: 2),
    ),
  );
  _setTile(
    tiles,
    size,
    6,
    6,
    const TileState(
      ground: GroundType.grass,
      structure: StructureType.beehive,
      animal: AnimalUnitState(type: AnimalType.bee, readyCrates: 2),
    ),
  );
  _setTile(
    tiles,
    size,
    7,
    6,
    const TileState(
      ground: GroundType.grass,
      structure: StructureType.cowPaddock,
      animal: AnimalUnitState(type: AnimalType.cow, readyCrates: 1),
    ),
  );
  _setTile(
    tiles,
    size,
    3,
    6,
    const TileState(
      ground: GroundType.stonePath,
      structure: StructureType.flowerArch,
    ),
  );

  return base.copyWith(
    coins: 920,
    day: 14,
    dayProgress: 0.34,
    weather: WeatherType.sunny,
    onboardingStep: 3,
    claimedQuestsCount: 10,
    upgradeTiers: const <UpgradeTrack, int>{
      UpgradeTrack.wateringCan: 2,
      UpgradeTrack.crateStacker: 2,
    },
    barnStock: const <ProductId, int>{
      ProductId.strawberry: 4,
      ProductId.honey: 3,
      ProductId.lemon: 3,
    },
    unlockedTrophies: const <String>{
      'first_sprout',
      'feathered_friends',
      'sweet_harmony',
      'dairy_delight',
    },
    tiles: tiles,
    farmer: const FarmerState(
      x: 4.0,
      y: 7.0,
      waterCharges: 12,
      carriedCrates: <ProductId>[ProductId.honey, ProductId.eggs],
    ),
  );
}

GameState _buildExpansionSceneState() {
  var state = FarmSimulationEngine(random: math.Random(505)).createNewGame();
  state = FarmMapGenerator.expandFarmGrid(state, 17);
  final size = state.gridSize;
  final tiles = List<TileState>.from(state.tiles);

  // Decorative Sunstone avenue & symmetrical garden quadrants
  for (var x = 2; x <= 14; x++) {
    _setTile(tiles, size, x, 7, const TileState(ground: GroundType.stonePath));
  }
  for (var y = 2; y <= 14; y++) {
    _setTile(tiles, size, 8, y, const TileState(ground: GroundType.stonePath));
  }

  for (var x = 4; x <= 7; x++) {
    for (var y = 4; y <= 6; y++) {
      final crop = (x + y).isEven ? ProductId.strawberry : ProductId.corn;
      _setTile(
        tiles,
        size,
        x,
        y,
        TileState(
          ground: GroundType.soil,
          moisture: 0.90,
          fertilized: true,
          crop: PlantedCrop(
            cropId: crop,
            growth: 1.0,
            harvestsLeft: SolvilleCatalog.crops[crop]!.maxHarvests,
          ),
        ),
      );
    }
  }
  for (var x = 10; x <= 13; x++) {
    for (var y = 4; y <= 6; y++) {
      final crop = (x + y).isEven ? ProductId.lavender : ProductId.pumpkin;
      _setTile(
        tiles,
        size,
        x,
        y,
        TileState(
          ground: GroundType.soil,
          moisture: 0.90,
          crop: PlantedCrop(
            cropId: crop,
            growth: 1.0,
            harvestsLeft: SolvilleCatalog.crops[crop]!.maxHarvests,
          ),
        ),
      );
    }
  }

  // Orchard, Animals, Sprinklers, Arches & Landmarks
  _setTile(
    tiles,
    size,
    11,
    5,
    const TileState(
      ground: GroundType.grass,
      structure: StructureType.sprinklerSolar,
    ),
  );
  _setTile(
    tiles,
    size,
    5,
    5,
    const TileState(
      ground: GroundType.grass,
      structure: StructureType.sprinklerSolar,
    ),
  );
  _setTile(
    tiles,
    size,
    10,
    9,
    const TileState(
      ground: GroundType.grass,
      structure: StructureType.lemonTree,
      producerCrates: 2,
    ),
  );
  _setTile(
    tiles,
    size,
    11,
    9,
    const TileState(
      ground: GroundType.grass,
      structure: StructureType.lemonTree,
      producerCrates: 1,
    ),
  );
  _setTile(
    tiles,
    size,
    10,
    11,
    const TileState(
      ground: GroundType.grass,
      structure: StructureType.henhouse,
      animal: AnimalUnitState(type: AnimalType.chicken, readyCrates: 1),
    ),
  );
  _setTile(
    tiles,
    size,
    12,
    11,
    const TileState(
      ground: GroundType.grass,
      structure: StructureType.beehive,
      animal: AnimalUnitState(type: AnimalType.bee, readyCrates: 2),
    ),
  );
  _setTile(
    tiles,
    size,
    14,
    11,
    const TileState(
      ground: GroundType.grass,
      structure: StructureType.cowPaddock,
      animal: AnimalUnitState(type: AnimalType.cow, readyCrates: 1),
    ),
  );
  _setTile(
    tiles,
    size,
    8,
    7,
    const TileState(
      ground: GroundType.stonePath,
      structure: StructureType.flowerArch,
    ),
  );
  _setTile(
    tiles,
    size,
    4,
    12,
    const TileState(
      ground: GroundType.grass,
      landmark: LandmarkKind.oasisFountain,
    ),
  );
  _setTile(
    tiles,
    size,
    14,
    3,
    const TileState(
      ground: GroundType.grass,
      landmark: LandmarkKind.treasureCache,
    ),
  );
  _setTile(
    tiles,
    size,
    6,
    13,
    const TileState(
      ground: GroundType.grass,
      landmark: LandmarkKind.wildflowerShrine,
    ),
  );

  return state.copyWith(
    coins: 2150,
    lifetimeCoinsEarned: 4200,
    day: 21,
    dayProgress: 0.32,
    weather: WeatherType.sunny,
    onboardingStep: 3,
    claimedQuestsCount: 10,
    upgradeTiers: const <UpgradeTrack, int>{
      UpgradeTrack.wateringCan: 2,
      UpgradeTrack.farmExpansion: 2,
    },
    unlockedTrophies: SolvilleCatalog.trophies.map((t) => t.id).toSet(),
    tiles: tiles,
    farmer: const FarmerState(x: 8.0, y: 7.5, waterCharges: 18),
  );
}

GameState _buildFamilyAdFreeSceneState() {
  final base = FarmSimulationEngine(random: math.Random(606)).createNewGame();
  final size = base.gridSize;
  final tiles = List<TileState>.from(base.tiles);

  _setTile(
    tiles,
    size,
    3,
    3,
    const TileState(
      ground: GroundType.stonePath,
      structure: StructureType.lantern,
    ),
  );
  _setTile(
    tiles,
    size,
    6,
    3,
    const TileState(
      ground: GroundType.stonePath,
      structure: StructureType.lantern,
    ),
  );
  _setTile(
    tiles,
    size,
    4,
    2,
    const TileState(
      ground: GroundType.stonePath,
      structure: StructureType.flowerArch,
    ),
  );
  _setTile(
    tiles,
    size,
    4,
    4,
    const TileState(
      ground: GroundType.soil,
      moisture: 0.90,
      fertilized: true,
      crop: PlantedCrop(
        cropId: ProductId.strawberry,
        growth: 1.0,
        harvestsLeft: 3,
        isGolden: true,
      ),
    ),
  );
  _setTile(
    tiles,
    size,
    5,
    4,
    const TileState(
      ground: GroundType.soil,
      moisture: 0.85,
      crop: PlantedCrop(
        cropId: ProductId.lavender,
        growth: 1.0,
        harvestsLeft: 2,
      ),
    ),
  );
  _setTile(
    tiles,
    size,
    6,
    4,
    const TileState(
      ground: GroundType.soil,
      moisture: 0.88,
      crop: PlantedCrop(cropId: ProductId.pumpkin, growth: 1.0, harvestsLeft: 1),
    ),
  );
  _setTile(
    tiles,
    size,
    4,
    6,
    const TileState(
      ground: GroundType.grass,
      structure: StructureType.henhouse,
      animal: AnimalUnitState(type: AnimalType.chicken, readyCrates: 1),
    ),
  );
  _setTile(
    tiles,
    size,
    5,
    6,
    const TileState(
      ground: GroundType.grass,
      structure: StructureType.beehive,
      animal: AnimalUnitState(type: AnimalType.bee, readyCrates: 1),
    ),
  );
  _setTile(
    tiles,
    size,
    3,
    6,
    const TileState(
      ground: GroundType.stonePath,
      structure: StructureType.lantern,
    ),
  );

  return base.copyWith(
    coins: 540,
    day: 7,
    dayProgress: 0.72,
    weather: WeatherType.goldenBreeze,
    onboardingStep: 3,
    claimedQuestsCount: 6,
    upgradeTiers: const <UpgradeTrack, int>{
      UpgradeTrack.wateringCan: 1,
      UpgradeTrack.crateStacker: 2,
    },
    tiles: tiles,
    farmer: const FarmerState(
      x: 4.2,
      y: 5.0,
      waterCharges: 10,
      carriedCrates: <ProductId>[ProductId.strawberry, ProductId.honey],
    ),
  );
}
