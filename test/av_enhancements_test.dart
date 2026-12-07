import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solville/data/services/cozy_sound_service.dart';
import 'package:solville/domain/iso/iso_projection.dart';
import 'package:solville/domain/models/catalog.dart';
import 'package:solville/domain/models/game_state.dart';
import 'package:solville/domain/models/tile_state.dart';
import 'package:solville/domain/simulation/farm_simulation_engine.dart';
import 'package:solville/game/painters/atmosphere_painter.dart';
import 'package:solville/l10n/app_localizations.dart';
import 'package:solville/l10n/solville_l10n_extensions.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BgmTrack.twilightFireflies & localization', () {
    test('BgmTrack.twilightFireflies is placed cleanly before BgmTrack.off', () {
      const values = BgmTrack.values;
      expect(values.last, equals(BgmTrack.off));
      expect(
        values.indexOf(BgmTrack.twilightFireflies),
        equals(values.indexOf(BgmTrack.off) - 1),
      );
      expect(BgmTrack.twilightFireflies.label, equals('✨ Twilight Hearth'));
      expect(BgmTrack.twilightFireflies.shortEmoji, equals('✨'));
    });

    test('bgmTrackLabel and bgmTrackShortTitle cover en, pt, es, fr, de', () {
      const locales = <Locale>[
        Locale('en'),
        Locale('pt'),
        Locale('es'),
        Locale('fr'),
        Locale('de'),
      ];
      for (final locale in locales) {
        final l10n = lookupAppLocalizations(locale);
        final label = l10n.bgmTrackLabel(BgmTrack.twilightFireflies);
        final short = l10n.bgmTrackShortTitle(
          BgmTrack.twilightFireflies,
          compact: false,
          isMobile: false,
        );
        expect(label, startsWith('✨ '));
        expect(short.trim(), isNotEmpty);
        expect(
          l10n.bgmTrackShortTitle(
            BgmTrack.twilightFireflies,
            compact: true,
            isMobile: false,
          ),
          equals(l10n.bgmCompactAudio),
        );
        expect(
          l10n.bgmTrackShortTitle(
            BgmTrack.twilightFireflies,
            compact: false,
            isMobile: true,
          ),
          isEmpty,
        );
      }
    });
  });

  group('CozySoundService 4-track soundscape synthesis', () {
    test(
      'synthesizes valid 16s RIFF PCM WAV bytes with smooth loop endpoints for all 4 tracks',
      () {
        final sound = CozySoundService(silentPlatformOutput: true);
        expect(sound.synthesizeTrackWav(BgmTrack.off), isEmpty);

        const activeTracks = <BgmTrack>[
          BgmTrack.sunnyLullaby,
          BgmTrack.morningMeadow,
          BgmTrack.cozyRain,
          BgmTrack.twilightFireflies,
        ];

        final wavs = <BgmTrack, Uint8List>{};
        for (final track in activeTracks) {
          final wav = sound.synthesizeTrackWav(track);
          wavs[track] = wav;

          expect(wav.length, greaterThan(44 + 22050 * 16 * 2 - 10));
          expect(String.fromCharCodes(wav.sublist(0, 4)), equals('RIFF'));
          expect(String.fromCharCodes(wav.sublist(8, 12)), equals('WAVE'));
          expect(String.fromCharCodes(wav.sublist(12, 16)), equals('fmt '));
          expect(String.fromCharCodes(wav.sublist(36, 40)), equals('data'));

          final bd = ByteData.sublistView(wav);
          expect(bd.getUint16(20, Endian.little), equals(1)); // PCM
          expect(bd.getUint16(22, Endian.little), equals(1)); // Mono
          expect(bd.getUint32(24, Endian.little), equals(22050)); // Sample rate
          expect(bd.getUint16(34, Endian.little), equals(16)); // 16-bit

          final firstSample = bd.getInt16(44, Endian.little);
          final lastSample = bd.getInt16(wav.length - 2, Endian.little);
          expect(
            (firstSample - lastSample).abs(),
            lessThan(600),
            reason: '$track should have click-free loop wrap-around',
          );

          // Verify non-silent audio output (positive RMS)
          var sumSq = 0.0;
          final sampleCount = (wav.length - 44) ~/ 2;
          for (var i = 0; i < sampleCount; i += 32) {
            final s = bd.getInt16(44 + i * 2, Endian.little) / 32767.0;
            sumSq += s * s;
          }
          final rms = math.sqrt(sumSq / (sampleCount / 32));
          expect(rms, greaterThan(0.005), reason: '$track must be audible');
        }

        // Verify Twilight Hearth is distinct from the other 3 tracks
        expect(
          wavs[BgmTrack.twilightFireflies],
          isNot(equals(wavs[BgmTrack.sunnyLullaby])),
        );
        expect(
          wavs[BgmTrack.twilightFireflies],
          isNot(equals(wavs[BgmTrack.morningMeadow])),
        );
        expect(
          wavs[BgmTrack.twilightFireflies],
          isNot(equals(wavs[BgmTrack.cozyRain])),
        );
      },
    );
  });

  group('AtmospherePainter relaxing environmental VFX', () {
    test(
      'renders sunny, goldenBreeze (petals/seeds), gentleRain (rainbow), and sunset (fireflies) cleanly',
      () {
        final baseState = FarmSimulationEngine().createNewGame();
        final size = baseState.gridSize;
        final tiles = List<TileState>.from(baseState.tiles);

        // Place a lantern and blossom arch near the homestead for sunset firefly testing
        tiles[2 * size + 3] = const TileState(
          ground: GroundType.stonePath,
          structure: StructureType.lantern,
        );
        tiles[2 * size + 4] = const TileState(
          ground: GroundType.stonePath,
          structure: StructureType.flowerArch,
        );
        final state = baseState.copyWith(tiles: tiles);

        const iso = IsoProjection();
        const canvasSize = Size(1280, 720);
        const visibleRect = Rect.fromLTRB(-900, -400, 900, 1100);
        final painter = AtmospherePainter();

        final scenarios = <({String name, double dayProgress, WeatherType weather})>[
          (name: 'sunny', dayProgress: 0.32, weather: WeatherType.sunny),
          (
            name: 'goldenBreeze',
            dayProgress: 0.56,
            weather: WeatherType.goldenBreeze,
          ),
          (
            name: 'gentleRain (rainbow)',
            dayProgress: 0.44,
            weather: WeatherType.gentleRain,
          ),
          (name: 'sunset (fireflies)', dayProgress: 0.74, weather: WeatherType.sunny),
        ];

        for (final s in scenarios) {
          final scenarioState = state.copyWith(
            dayProgress: s.dayProgress,
            weather: s.weather,
          );
          final recorder = ui.PictureRecorder();
          final canvas = ui.Canvas(
            recorder,
            const Rect.fromLTWH(0, 0, 1280, 720),
          );

          painter.drawSkyDome(
            canvas,
            canvasSize,
            scenarioState.dayProgress,
            scenarioState.weather,
            3.5,
          );
          painter.drawSkyArchipelago(
            canvas,
            canvasSize,
            12.0,
            24.0,
            scenarioState.dayProgress,
            scenarioState.weather,
            3.5,
          );
          painter.drawParallaxClouds(
            canvas,
            iso,
            size,
            scenarioState.dayProgress,
            scenarioState.weather,
            3.5,
          );
          painter.drawCloudShadows(
            canvas,
            iso,
            size,
            scenarioState.dayProgress,
            scenarioState.weather,
            3.5,
          );
          painter.drawDuskLightPools(
            canvas,
            iso,
            scenarioState,
            3.5,
            visibleRect: visibleRect,
          );
          painter.drawAtmosphericOverlay(
            canvas,
            canvasSize,
            scenarioState.dayProgress,
            scenarioState.weather,
            3.5,
          );

          final picture = recorder.endRecording();
          picture.dispose();
        }

        painter.dispose();
      },
    );
  });
}
