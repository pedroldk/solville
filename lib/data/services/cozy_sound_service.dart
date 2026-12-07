import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart'
    show
        TargetPlatform,
        debugPrint,
        defaultTargetPlatform,
        kDebugMode,
        kIsWeb,
        visibleForTesting;
import 'package:flutter/widgets.dart'
    show AppLifecycleState, WidgetsBinding, WidgetsBindingObserver;

import '../../domain/models/catalog.dart';
import '../../domain/models/game_state.dart';
import 'sound_source_stub.dart'
    if (dart.library.io) 'sound_source_io.dart';

/// Pure-Dart procedural PCM WAV audio engine for Solville:
/// 1. Tactile cozy one-shot SFX (dig, plant, water, harvest, coins, trophies)
/// 2. Seamless-looping soothing background soundscapes (`BgmTrack.sunnyLullaby`,
///    `BgmTrack.morningMeadow`, `BgmTrack.cozyRain`, `BgmTrack.twilightFireflies`)
///    synthesized with a 1.6s raised-cosine overlap crossfade so loop
///    wrap-around is 100% click-free.
///
/// Uses trigonometric phasor rotation and geometric decay recurrences to
/// synthesize 16-second loops in ~1–2 ms without per-sample transcendental calls.
class CozySoundService with WidgetsBindingObserver {
  CozySoundService({
    this.sfxEnabled = true,
    this.bgmTrack = BgmTrack.sunnyLullaby,
    this.bgmVolume = 0.38,
    this.silentPlatformOutput = false,
  });

  static const int _sampleRate = 22050;
  static const int _maxSfxPoolSize = 4;

  bool sfxEnabled;
  BgmTrack bgmTrack;
  double bgmVolume;

  /// When `true` (e.g. in headless widget tests), state & WAV synthesis still
  /// work without invoking native `AudioPlayer` platform channels.
  final bool silentPlatformOutput;

  bool _initialized = false;
  bool _observerAttached = false;
  bool _disposed = false;
  bool _bgmPlaying = false;
  bool _bgmPausedByLifecycle = false;
  bool _bgmSourceLoaded = false;
  BgmTrack? _loadedBgmTrack;
  Future<void>? _bgmSyncTask;
  bool _bgmSyncDirty = false;

  /// Whether background ambience is currently active/playing.
  bool get isBgmPlaying => _bgmPlaying;

  bool get _wantsBgmPlaying =>
      !_disposed &&
      !_bgmPausedByLifecycle &&
      bgmTrack != BgmTrack.off &&
      bgmVolume > 0.01;

  static bool get _supportsAudioContext =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static bool get _isDesktopPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.linux);

  final List<AudioPlayer> _sfxPool = <AudioPlayer>[];
  int _creatingSfxPlayers = 0;
  int _poolCursor = 0;
  AudioPlayer? _bgmPlayer;
  Future<AudioPlayer?>? _bgmPlayerInitFuture;
  StreamSubscription<PlayerState>? _bgmStateSub;

  static final AudioContext _bgmAudioContext = AudioContext(
    android: const AudioContextAndroid(
      isSpeakerphoneOn: false,
      stayAwake: false,
      contentType: AndroidContentType.music,
      usageType: AndroidUsageType.game,
      audioFocus: AndroidAudioFocus.gain,
    ),
    iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
  );

  static final AudioContext _sfxAudioContext = AudioContext(
    android: const AudioContextAndroid(
      isSpeakerphoneOn: false,
      stayAwake: false,
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.game,
      // Crucial on Android: never steal audio focus from the looping BGM player.
      audioFocus: AndroidAudioFocus.none,
    ),
    iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
  );

  @visibleForTesting
  static AudioContext get bgmAudioContextForTest => _bgmAudioContext;

  @visibleForTesting
  static AudioContext get sfxAudioContextForTest => _sfxAudioContext;

  // Static process-wide caches so WAV synthesis happens at most once per track/SFX.
  static const List<double> _pitchVariantFactors = <double>[0.96, 1.0, 1.05];
  static const Set<SimEventType> _detunedEventTypes = <SimEventType>{
    SimEventType.dig,
    SimEventType.plant,
    SimEventType.water,
    SimEventType.harvest,
    SimEventType.coinsEarned,
  };

  static final Map<SimEventType, Uint8List> _cachedSfx =
      <SimEventType, Uint8List>{};
  static final Map<SimEventType, List<Uint8List>> _cachedSfxVariants =
      <SimEventType, List<Uint8List>>{};
  static final List<Uint8List> _cachedComboSfx = <Uint8List>[];
  static final List<Uint8List> _cachedQueueTickSfx = <Uint8List>[];
  static Uint8List? _cachedUiTapSfx;
  static Uint8List? _cachedGentleErrorSfx;
  static Uint8List? _cachedCrateStockSfx;
  static Uint8List? _cachedModalOpenSfx;
  static Uint8List? _cachedModalCloseSfx;
  static final Map<BgmTrack, Uint8List> _cachedBgm = <BgmTrack, Uint8List>{};

  final math.Random _variantRng = math.Random();
  final Map<SimEventType, int> _lastVariantIndex = <SimEventType, int>{};

  void initialize() {
    if (!_observerAttached && !_disposed) {
      try {
        WidgetsBinding.instance.addObserver(this);
        _observerAttached = true;
      } catch (_) {}
    }
    if (_initialized) return;
    _initialized = true;
    if (_cachedSfx.isNotEmpty) return;

    const baseEventNotes = <SimEventType, List<_Note>>{
      SimEventType.dig: <_Note>[
        _Note(185, 0.055, 0.28),
        _Note(145, 0.065, 0.22),
      ],
      SimEventType.plant: <_Note>[
        _Note(440, 0.055, 0.24),
        _Note(587.33, 0.08, 0.26),
      ],
      SimEventType.water: <_Note>[
        _Note(523.25, 0.045, 0.22),
        _Note(659.25, 0.055, 0.24),
        _Note(783.99, 0.07, 0.20),
      ],
      SimEventType.refill: <_Note>[
        _Note(392.0, 0.05, 0.24),
        _Note(523.25, 0.06, 0.26),
        _Note(659.25, 0.07, 0.26),
        _Note(783.99, 0.09, 0.24),
      ],
      SimEventType.compost: <_Note>[
        _Note(493.88, 0.06, 0.24),
        _Note(739.99, 0.10, 0.25),
      ],
      SimEventType.harvest: <_Note>[
        _Note(523.25, 0.06, 0.28),
        _Note(659.25, 0.11, 0.30),
      ],
      SimEventType.goldenHarvest: <_Note>[
        _Note(659.25, 0.06, 0.30),
        _Note(880.0, 0.07, 0.32),
        _Note(1046.50, 0.08, 0.32),
        _Note(1318.51, 0.16, 0.34),
      ],
      SimEventType.weedTreasure: <_Note>[
        _Note(783.99, 0.05, 0.26),
        _Note(987.77, 0.06, 0.28),
        _Note(1174.66, 0.12, 0.30),
      ],
      SimEventType.butterflyBoop: <_Note>[
        _Note(880.0, 0.045, 0.22),
        _Note(1174.66, 0.09, 0.24),
      ],
      SimEventType.kettleRecipeChanged: <_Note>[
        _Note(440.0, 0.05, 0.22),
        _Note(587.33, 0.06, 0.24),
      ],
      SimEventType.coinsEarned: <_Note>[
        _Note(880.0, 0.055, 0.25),
        _Note(1174.66, 0.12, 0.28),
      ],
      SimEventType.shopPurchase: <_Note>[
        _Note(587.33, 0.06, 0.25),
        _Note(783.99, 0.07, 0.26),
        _Note(987.77, 0.11, 0.26),
      ],
      SimEventType.trophyUnlocked: <_Note>[
        _Note(523.25, 0.08, 0.30),
        _Note(659.25, 0.08, 0.30),
        _Note(783.99, 0.09, 0.32),
        _Note(1046.50, 0.20, 0.34),
      ],
    };

    for (final entry in baseEventNotes.entries) {
      if (_detunedEventTypes.contains(entry.key)) {
        final variants = <Uint8List>[
          for (final factor in _pitchVariantFactors)
            _buildNotesWav(<_Note>[
              for (final note in entry.value)
                _Note(note.freqHz * factor, note.durationSec, note.amplitude),
            ]),
        ];
        _cachedSfxVariants[entry.key] = variants;
        _cachedSfx[entry.key] = variants[1];
      } else {
        _cachedSfx[entry.key] = _buildNotesWav(entry.value);
      }
    }

    _cachedSfx[SimEventType.expressOrderFulfilled] =
        _cachedSfx[SimEventType.trophyUnlocked]!;
    _cachedSfx[SimEventType.landmarkDiscovered] =
        _cachedSfx[SimEventType.goldenHarvest]!;
    _cachedSfx[SimEventType.villageRushStarted] =
        _cachedSfx[SimEventType.shopPurchase]!;
    _cachedSfx[SimEventType.questCompleted] =
        _cachedSfx[SimEventType.trophyUnlocked]!;
    _cachedSfx[SimEventType.newDay] = _cachedSfx[SimEventType.trophyUnlocked]!;

    // Ascending F-major pentatonic combo chimes for rapid harvest streaks
    const comboPitches = <double>[
      587.33, // D5
      698.46, // F5
      783.99, // G5
      880.00, // A5
      1046.50, // C6
      1174.66, // D6
      1396.91, // F6
    ];
    for (final freq in comboPitches) {
      _cachedComboSfx.add(
        _buildNotesWav(<_Note>[
          _Note(freq * 0.75, 0.045, 0.24),
          _Note(freq, 0.11, 0.28),
        ]),
      );
    }

    // Crisp cozy UI & tactile SFX
    _cachedUiTapSfx = _buildNotesWav(const <_Note>[
      _Note(587.33, 0.042, 0.21),
    ]);

    const queueTickPitches = <double>[
      523.25, // C5
      587.33, // D5
      698.46, // F5
      783.99, // G5
      880.00, // A5
      1046.50, // C6
      1174.66, // D6
      1396.91, // F6
    ];
    for (final freq in queueTickPitches) {
      _cachedQueueTickSfx.add(
        _buildNotesWav(<_Note>[
          _Note(freq, 0.042, 0.19),
        ]),
      );
    }

    _cachedGentleErrorSfx = _buildNotesWav(const <_Note>[
      _Note(220.0, 0.052, 0.23),
      _Note(164.81, 0.072, 0.21),
    ]);

    _cachedCrateStockSfx = _buildNotesWav(const <_Note>[
      _Note(196.0, 0.046, 0.27),
      _Note(329.63, 0.062, 0.23),
      _Note(523.25, 0.075, 0.21),
    ]);

    _cachedModalOpenSfx = _buildNotesWav(const <_Note>[
      _Note(523.25, 0.052, 0.19),
      _Note(783.99, 0.105, 0.21),
    ]);

    _cachedModalCloseSfx = _buildNotesWav(const <_Note>[
      _Note(783.99, 0.048, 0.18),
      _Note(523.25, 0.095, 0.17),
    ]);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed) return;
    switch (state) {
      case AppLifecycleState.inactive:
        if (!_isDesktopPlatform) {
          unawaited(pauseBgm());
        }
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        unawaited(pauseBgm());
      case AppLifecycleState.resumed:
        unawaited(ensureBgmActive());
    }
  }

  Future<AudioPlayer?> _ensureBgmPlayer() {
    if (_bgmPlayer != null) return Future<AudioPlayer?>.value(_bgmPlayer);
    return _bgmPlayerInitFuture ??= _createBgmPlayer();
  }

  Future<AudioPlayer?> _createBgmPlayer() async {
    AudioPlayer? player;
    try {
      player = AudioPlayer();
      player.positionUpdater = null;
      if (_supportsAudioContext) {
        await player.setAudioContext(_bgmAudioContext);
      }
      await player.setReleaseMode(ReleaseMode.loop);
      if (_disposed) {
        await player.dispose();
        return null;
      }
      await _bgmStateSub?.cancel();
      _bgmStateSub = player.onPlayerStateChanged.listen(
        (state) {
          if (state == PlayerState.paused || state == PlayerState.stopped) {
            _bgmPlaying = false;
          } else if (state == PlayerState.playing) {
            _bgmPlaying = true;
          }
        },
        onError: (_) {
          _bgmPlaying = false;
        },
      );
      _bgmPlayer = player;
      return player;
    } catch (error) {
      if (kDebugMode) {
        debugPrint('CozySoundService BGM player init failed: $error');
      }
      try {
        await player?.dispose();
      } catch (_) {}
      return null;
    } finally {
      _bgmPlayerInitFuture = null;
    }
  }

  Future<void> _resetBrokenBgmPlayer() async {
    _bgmPlaying = false;
    _loadedBgmTrack = null;
    _bgmSourceLoaded = false;
    await _bgmStateSub?.cancel();
    _bgmStateSub = null;
    final oldPlayer = _bgmPlayer;
    _bgmPlayer = null;
    _bgmPlayerInitFuture = null;
    if (oldPlayer != null) {
      try {
        await oldPlayer.dispose();
      } catch (_) {}
    }
  }

  /// Starts or switches the soothing background soundscape.
  Future<void> applyBgmSettings({BgmTrack? track, double? volume}) async {
    if (_disposed) return;
    if (track != null) bgmTrack = track;
    if (volume != null && !volume.isNaN && !volume.isInfinite) {
      bgmVolume = volume.clamp(0.0, 1.0);
    }
    _bgmPausedByLifecycle = false;

    if (silentPlatformOutput) {
      _bgmPlaying = _wantsBgmPlaying;
      if (_bgmPlaying) {
        _loadedBgmTrack = bgmTrack;
        _bgmSourceLoaded = true;
      } else {
        _bgmSourceLoaded = false;
      }
      return;
    }

    return _scheduleBgmSync();
  }

  /// Pauses looping BGM cleanly when the app moves to the background.
  Future<void> pauseBgm() async {
    _bgmPausedByLifecycle = true;
    _bgmPlaying = false;
    if (silentPlatformOutput || _disposed) return;
    for (final p in List<AudioPlayer>.from(_sfxPool)) {
      try {
        await p.stop();
      } catch (_) {}
    }
    return _scheduleBgmSync();
  }

  /// Called on user interaction (or app resume) so background ambience starts
  /// or recovers seamlessly after interruptions (e.g. rewarded ads).
  Future<void> ensureBgmActive() async {
    if (_disposed) return;
    _bgmPausedByLifecycle = false;
    if (bgmTrack == BgmTrack.off || bgmVolume <= 0.01) return;
    if (silentPlatformOutput) {
      _loadedBgmTrack = bgmTrack;
      _bgmSourceLoaded = true;
      _bgmPlaying = true;
      return;
    }
    if (!_bgmPlaying || _bgmSyncTask != null) {
      await _scheduleBgmSync();
    }
  }

  Future<void> _scheduleBgmSync() {
    _bgmSyncDirty = true;
    return _bgmSyncTask ??= _drainBgmSync();
  }

  Future<void> _drainBgmSync() async {
    try {
      while (_bgmSyncDirty && !_disposed) {
        _bgmSyncDirty = false;
        await _syncBgmOnce();
      }
    } finally {
      _bgmSyncTask = null;
      if (_bgmSyncDirty && !_disposed) {
        unawaited(_scheduleBgmSync());
      }
    }
  }

  Future<void> _syncBgmOnce() async {
    if (_disposed) return;

    if (bgmTrack == BgmTrack.off || bgmVolume <= 0.01) {
      _bgmPlaying = false;
      _bgmSourceLoaded = false;
      try {
        await _bgmPlayer?.stop();
      } catch (_) {}
      return;
    }

    if (_bgmPausedByLifecycle) {
      _bgmPlaying = false;
      try {
        await _bgmPlayer?.pause();
      } catch (_) {}
      return;
    }

    final targetTrack = bgmTrack;
    final targetVolume = bgmVolume;
    try {
      final player = await _ensureBgmPlayer();
      if (_disposed || player == null || !_wantsBgmPlaying) return;

      await player.setReleaseMode(ReleaseMode.loop);
      await player.setVolume(targetVolume);
      if (_disposed || !_wantsBgmPlaying || bgmTrack != targetTrack) return;

      if (_bgmPlaying &&
          _loadedBgmTrack == targetTrack &&
          _bgmSourceLoaded &&
          player.state == PlayerState.playing) {
        return;
      } else if (!_bgmPlaying &&
          _loadedBgmTrack == targetTrack &&
          _bgmSourceLoaded &&
          player.state == PlayerState.paused) {
        await player.resume();
        if (_disposed) return;
        _bgmPlaying = player.state == PlayerState.playing;
      } else {
        final bytes = _getOrBuildBgmWav(targetTrack);
        final source = await resolvePlatformAudioSource(
          'bgm_${targetTrack.name}',
          bytes,
        );
        if (_disposed || !_wantsBgmPlaying || bgmTrack != targetTrack) return;
        await player.play(source, volume: bgmVolume);
        if (_disposed) return;
        _loadedBgmTrack = targetTrack;
        _bgmSourceLoaded = true;
        _bgmPlaying = player.state == PlayerState.playing;
      }
    } catch (error) {
      if (kDebugMode) {
        debugPrint('CozySoundService BGM sync failed ($targetTrack): $error');
      }
      // Browser autoplay restriction before first gesture, headless test, or
      // audio output device switch; reset broken player & retry via [ensureBgmActive].
      await _resetBrokenBgmPlayer();
    }
  }

  Future<void> playForEvent(SimEventType type) async {
    if (!sfxEnabled || silentPlatformOutput || _disposed) return;
    initialize();
    final variants = _cachedSfxVariants[type];
    if (variants != null && variants.isNotEmpty) {
      final prev = _lastVariantIndex[type] ?? -1;
      final idx = variants.length > 1 && prev >= 0
          ? (prev + 1 + _variantRng.nextInt(variants.length - 1)) %
                variants.length
          : _variantRng.nextInt(variants.length);
      _lastVariantIndex[type] = idx;
      await _playSfxBytes('sfx_${type.name}_v$idx', variants[idx]);
      return;
    }
    final bytes = _cachedSfx[type];
    if (bytes == null) return;
    await _playSfxBytes('sfx_${type.name}', bytes);
  }

  /// Plays an ascending pentatonic chime matching the active harvest combo streak.
  Future<void> playHarvestCombo(int streak) async {
    if (!sfxEnabled || silentPlatformOutput || _disposed) return;
    initialize();
    if (_cachedComboSfx.isEmpty) return;
    final idx = (streak - 1).clamp(0, _cachedComboSfx.length - 1);
    await _playSfxBytes('sfx_combo_$idx', _cachedComboSfx[idx]);
  }

  /// Warm wooden marimba click for crisp UI taps, tool changes & undo actions.
  Future<void> playUiTap() async {
    if (!sfxEnabled || silentPlatformOutput || _disposed) return;
    initialize();
    final bytes = _cachedUiTapSfx;
    if (bytes == null) return;
    await _playSfxBytes('sfx_ui_tap', bytes);
  }

  /// Gentle ascending woodblock pip when multi-tapping or sweeping tasks.
  Future<void> playQueueTick(int queueLength) async {
    if (!sfxEnabled || silentPlatformOutput || _disposed) return;
    initialize();
    if (_cachedQueueTickSfx.isEmpty) return;
    final idx = (queueLength - 1).clamp(0, _cachedQueueTickSfx.length - 1);
    await _playSfxBytes('sfx_queue_tick_$idx', _cachedQueueTickSfx[idx]);
  }

  /// Soft woody double-thud when an action is unaffordable or blocked.
  Future<void> playGentleError() async {
    if (!sfxEnabled || silentPlatformOutput || _disposed) return;
    initialize();
    final bytes = _cachedGentleErrorSfx;
    if (bytes == null) return;
    await _playSfxBytes('sfx_gentle_error', bytes);
  }

  /// Crisp wooden crate thump when stocking the Market Stall or Barn.
  Future<void> playCrateStock() async {
    if (!sfxEnabled || silentPlatformOutput || _disposed) return;
    initialize();
    final bytes = _cachedCrateStockSfx;
    if (bytes == null) return;
    await _playSfxBytes('sfx_crate_stock', bytes);
  }

  /// Airy 2-note open/close accent for cozy modals & landmark panels.
  Future<void> playModalChime({required bool opening}) async {
    if (!sfxEnabled || silentPlatformOutput || _disposed) return;
    initialize();
    final bytes = opening ? _cachedModalOpenSfx : _cachedModalCloseSfx;
    if (bytes == null) return;
    await _playSfxBytes(
      opening ? 'sfx_modal_open' : 'sfx_modal_close',
      bytes,
    );
  }

  @visibleForTesting
  List<Uint8List> sfxVariantsForTest(SimEventType type) {
    initialize();
    return List<Uint8List>.unmodifiable(
      _cachedSfxVariants[type] ?? const <Uint8List>[],
    );
  }

  @visibleForTesting
  Uint8List uiTapWavForTest() {
    initialize();
    return _cachedUiTapSfx!;
  }

  @visibleForTesting
  Uint8List queueTickWavForTest(int queueLength) {
    initialize();
    final idx = (queueLength - 1).clamp(0, _cachedQueueTickSfx.length - 1);
    return _cachedQueueTickSfx[idx];
  }

  @visibleForTesting
  Uint8List gentleErrorWavForTest() {
    initialize();
    return _cachedGentleErrorSfx!;
  }

  @visibleForTesting
  Uint8List crateStockWavForTest() {
    initialize();
    return _cachedCrateStockSfx!;
  }

  @visibleForTesting
  Uint8List modalChimeWavForTest({required bool opening}) {
    initialize();
    return (opening ? _cachedModalOpenSfx : _cachedModalCloseSfx)!;
  }

  Future<void> _playSfxBytes(String cacheKey, Uint8List bytes) async {
    AudioPlayer? player;
    try {
      if (_sfxPool.length + _creatingSfxPlayers < _maxSfxPoolSize) {
        _creatingSfxPlayers++;
        try {
          final p = AudioPlayer();
          p.positionUpdater = null;
          if (_supportsAudioContext) {
            await p.setAudioContext(_sfxAudioContext);
          }
          await p.setReleaseMode(ReleaseMode.stop);
          if (_disposed) {
            await p.dispose();
            return;
          }
          _sfxPool.add(p);
          player = p;
        } finally {
          _creatingSfxPlayers--;
        }
      }

      if (_disposed || _sfxPool.isEmpty) return;
      if (player == null) {
        player = _sfxPool[_poolCursor % _sfxPool.length];
        _poolCursor = (_poolCursor + 1) % _sfxPool.length;
      }

      final source = await resolvePlatformAudioSource(cacheKey, bytes);
      if (_disposed) return;
      if (player.state == PlayerState.playing) {
        await player.stop();
      }
      if (_disposed) return;
      await player.play(source, volume: 0.42);
    } catch (error) {
      if (kDebugMode) {
        debugPrint('CozySoundService SFX playback failed ($cacheKey): $error');
      }
      // If a pooled native player failed (e.g. audio device route change),
      // evict and dispose it so the next SFX recreates a healthy slot.
      if (player != null) {
        _sfxPool.remove(player);
        try {
          await player.dispose();
        } catch (_) {}
      }
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    _bgmSyncDirty = false;
    _bgmPlaying = false;
    _bgmSourceLoaded = false;
    if (_observerAttached) {
      try {
        WidgetsBinding.instance.removeObserver(this);
      } catch (_) {}
      _observerAttached = false;
    }
    await _bgmStateSub?.cancel();
    _bgmStateSub = null;
    final poolSnapshot = List<AudioPlayer>.from(_sfxPool);
    _sfxPool.clear();
    for (final p in poolSnapshot) {
      try {
        await p.dispose();
      } catch (_) {}
    }
    final bgm = _bgmPlayer;
    _bgmPlayer = null;
    _bgmPlayerInitFuture = null;
    if (bgm != null) {
      try {
        await bgm.dispose();
      } catch (_) {}
    }
  }

  // ---------------------------------------------------------------------------
  // Seamless Soothing Soundscape Synthesis (Phasor-Accelerated)
  // ---------------------------------------------------------------------------

  /// Synthesizes (or returns cached) RIFF PCM WAV bytes for [track].
  Uint8List synthesizeTrackWav(BgmTrack track) => _getOrBuildBgmWav(track);

  Uint8List _getOrBuildBgmWav(BgmTrack track) {
    final existing = _cachedBgm[track];
    if (existing != null) return existing;

    final built = switch (track) {
      BgmTrack.sunnyLullaby => _buildSunnyLullabyLoop(),
      BgmTrack.morningMeadow => _buildMorningMeadowLoop(),
      BgmTrack.cozyRain => _buildCozyRainLoop(),
      BgmTrack.twilightFireflies => _buildTwilightFirefliesLoop(),
      BgmTrack.off => Uint8List(0),
    };
    _cachedBgm[track] = built;
    return built;
  }

  /// 16-second warm acoustic nylon/kalimba lullaby (`Fmaj7 -> Cmaj7 -> Dm9 -> Bbmaj7`)
  /// over a soft warm pad & whisper breeze.
  Uint8List _buildSunnyLullabyLoop() {
    const loopSec = 16.0;
    const overlapSec = 1.6;
    const totalSec = loopSec + overlapSec;
    final totalSamples = (totalSec * _sampleRate).round();
    final raw = Float64List(totalSamples);

    const chords = <List<double>>[
      <double>[174.61, 220.00, 261.63, 329.63], // Fmaj7
      <double>[130.81, 196.00, 246.94, 329.63], // Cmaj7
      <double>[146.83, 220.00, 261.63, 329.63], // Dm9
      <double>[116.54, 174.61, 220.00, 293.66], // Bbmaj7
      <double>[174.61, 220.00, 261.63, 329.63], // Bar 5 overlap = Bar 1!
    ];

    // 1. Warm breathing pad chords (phasor-rotated per voice + window phasor)
    for (var bar = 0; bar < chords.length; bar++) {
      final barStart = bar * 4.0;
      if (barStart >= totalSec) break;
      final chord = chords[bar];
      final startIdx = ((barStart - 0.5).clamp(0.0, totalSec) * _sampleRate)
          .round();
      final endIdx = ((barStart + 4.5).clamp(0.0, totalSec) * _sampleRate)
          .round();
      final span = math.max(1, endIdx - startIdx);

      final winAngleStep = 2.0 * math.pi / span;
      final winCosStep = math.cos(winAngleStep);
      final winSinStep = math.sin(winAngleStep);

      for (var vIdx = 0; vIdx < chord.length; vIdx++) {
        final freq = chord[vIdx];
        final omega = 2.0 * math.pi * freq / _sampleRate;
        final cosStep = math.cos(omega);
        final sinStep = math.sin(omega);
        final t0 = startIdx / _sampleRate;
        var s = math.sin(2.0 * math.pi * freq * t0);
        var c = math.cos(2.0 * math.pi * freq * t0);

        // Subtle sub-octave bass root warmth on the fundamental voice
        final subFreq = freq * 0.5;
        final subOmega = 2.0 * math.pi * subFreq / _sampleRate;
        final subCosStep = math.cos(subOmega);
        final subSinStep = math.sin(subOmega);
        var subS = math.sin(2.0 * math.pi * subFreq * t0);
        var subC = math.cos(2.0 * math.pi * subFreq * t0);

        var winC = 1.0;
        var winS = 0.0;

        for (var i = startIdx; i < endIdx; i++) {
          final win = 0.5 - 0.5 * winC;
          var sample = s * 0.032 * win;
          if (vIdx == 0) {
            sample += subS * 0.014 * win;
            final nextSubS = subS * subCosStep + subC * subSinStep;
            subC = subC * subCosStep - subS * subSinStep;
            subS = nextSubS;
          }
          raw[i] += sample;

          final nextS = s * cosStep + c * sinStep;
          c = c * cosStep - s * sinStep;
          s = nextS;

          final nextWinC = winC * winCosStep - winS * winSinStep;
          winS = winS * winCosStep + winC * winSinStep;
          winC = nextWinC;
        }
      }
    }

    // 2. Soft fingerpicked nylon arpeggio notes
    const pattern = <int>[0, 2, 1, 3, 2, 1, 3, 2];
    const stepSec = 0.5;
    final totalSteps = (totalSec / stepSec).floor();
    for (var step = 0; step < totalSteps; step++) {
      final bar = (step ~/ 8) % 4;
      final noteFreq = chords[bar][pattern[step % pattern.length]] * 2.0;
      final noteStartSec = step * stepSec;
      if (bar.isOdd && step % 8 >= 6) continue;

      _mixPluckedWarmNote(
        raw,
        startSec: noteStartSec,
        durationSec: 1.35,
        freqHz: noteFreq,
        amplitude: 0.105,
      );
    }

    // 3. Whisper-soft low-pass meadow air
    final rng = math.Random(101);
    var lp = 0.0;
    for (var i = 0; i < totalSamples; i++) {
      final white = rng.nextDouble() * 2.0 - 1.0;
      lp = lp * 0.965 + white * 0.035;
      raw[i] += lp * 0.035;
    }

    return _encodeCrossfadedLoopWav(
      raw,
      loopSec: loopSec,
      overlapSec: overlapSec,
    );
  }

  /// 16-second soothing meadow breeze with gentle pentatonic wind-chimes & bird calls.
  Uint8List _buildMorningMeadowLoop() {
    const loopSec = 16.0;
    const overlapSec = 1.6;
    const totalSec = loopSec + overlapSec;
    final totalSamples = (totalSec * _sampleRate).round();
    final raw = Float64List(totalSamples);
    final rng = math.Random(202);

    // Dual-stage low-pass warm breeze modulated by slow breathing LFO phasors
    var lp1 = 0.0;
    var lp2 = 0.0;
    final lfo1Step = 2.0 * math.pi / (8.0 * _sampleRate);
    final lfo1Cos = math.cos(lfo1Step);
    final lfo1Sin = math.sin(lfo1Step);
    var s1 = 0.0;
    var c1 = 1.0;

    final lfo2Step = 2.0 * math.pi / (5.333 * _sampleRate);
    final lfo2Cos = math.cos(lfo2Step);
    final lfo2Sin = math.sin(lfo2Step);
    var s2 = 0.0;
    var c2 = 1.0;

    for (var i = 0; i < totalSamples; i++) {
      final white = rng.nextDouble() * 2.0 - 1.0;
      lp1 = lp1 * 0.94 + white * 0.06;
      lp2 = lp2 * 0.95 + lp1 * 0.05;
      final breezeSwell = 0.58 + 0.25 * s1 + 0.17 * c2;
      raw[i] += lp2 * 0.34 * breezeSwell;

      final nextS1 = s1 * lfo1Cos + c1 * lfo1Sin;
      c1 = c1 * lfo1Cos - s1 * lfo1Sin;
      s1 = nextS1;

      final nextS2 = s2 * lfo2Cos + c2 * lfo2Sin;
      c2 = c2 * lfo2Cos - s2 * lfo2Sin;
      s2 = nextS2;
    }

    // Soft distant wooden wind-chime / songbird flute notes (F major pentatonic)
    const chimeEvents = <(double, double, double)>[
      (1.2, 523.25, 0.075),
      (1.55, 587.33, 0.065),
      (4.8, 698.46, 0.070),
      (5.2, 587.33, 0.060),
      (9.0, 440.00, 0.075),
      (9.45, 523.25, 0.070),
      (13.1, 698.46, 0.065),
      (13.5, 880.00, 0.055),
      // Mirror first event at +16.0s for seamless overlap!
      (17.2, 523.25, 0.075),
    ];
    for (final (startSec, freq, amp) in chimeEvents) {
      _mixPluckedWarmNote(
        raw,
        startSec: startSec,
        durationSec: 1.5,
        freqHz: freq,
        amplitude: amp,
      );
    }

    return _encodeCrossfadedLoopWav(
      raw,
      loopSec: loopSec,
      overlapSec: overlapSec,
    );
  }

  /// 16-second warm lo-fi garden sunshower raindrop patter.
  Uint8List _buildCozyRainLoop() {
    const loopSec = 16.0;
    const overlapSec = 1.6;
    const totalSec = loopSec + overlapSec;
    final totalSamples = (totalSec * _sampleRate).round();
    final raw = Float64List(totalSamples);
    final rng = math.Random(303);

    // Muffled warm rain wash (low-passed so there is zero harsh high hiss)
    var brown = 0.0;
    var softRain = 0.0;
    for (var i = 0; i < totalSamples; i++) {
      final w = rng.nextDouble() * 2.0 - 1.0;
      brown = (brown * 0.982 + w * 0.018).clamp(-1.0, 1.0);
      softRain = softRain * 0.84 + w * 0.16;
      raw[i] += softRain * 0.045 + brown * 0.18;
    }

    // Gentle individual leaf-droplet patters
    for (var d = 0; d < 95; d++) {
      final startSec = rng.nextDouble() * (totalSec - 0.15);
      final freq = 520.0 + rng.nextDouble() * 480.0;
      _mixPluckedWarmNote(
        raw,
        startSec: startSec,
        durationSec: 0.09,
        freqHz: freq,
        amplitude: 0.032,
      );
    }

    return _encodeCrossfadedLoopWav(
      raw,
      loopSec: loopSec,
      overlapSec: overlapSec,
    );
  }

  /// 16-second cozy Twilight Hearth soundscape: warm celesta/music-box chord
  /// progression (`Dmaj9 -> Bm7 -> Gmaj7 -> A6sus4`), gentle evening cricket
  /// shimmer, and warm breathing hearth tone with a 1.6s raised-cosine loop.
  Uint8List _buildTwilightFirefliesLoop() {
    const loopSec = 16.0;
    const overlapSec = 1.6;
    const totalSec = loopSec + overlapSec;
    final totalSamples = (totalSec * _sampleRate).round();
    final raw = Float64List(totalSamples);

    const chords = <List<double>>[
      <double>[146.83, 220.00, 277.18, 329.63], // Dmaj9
      <double>[123.47, 185.00, 220.00, 293.66], // Bm7
      <double>[98.00, 196.00, 246.94, 293.66], // Gmaj7
      <double>[110.00, 164.81, 220.00, 277.18], // A6sus4
      <double>[146.83, 220.00, 277.18, 329.63], // Bar 5 overlap = Bar 1
    ];

    // 1. Warm nocturnal hearth pad with subtle sub-octave root warmth
    for (var bar = 0; bar < chords.length; bar++) {
      final barStart = bar * 4.0;
      if (barStart >= totalSec) break;
      final chord = chords[bar];
      final startIdx = ((barStart - 0.5).clamp(0.0, totalSec) * _sampleRate)
          .round();
      final endIdx = ((barStart + 4.5).clamp(0.0, totalSec) * _sampleRate)
          .round();
      final span = math.max(1, endIdx - startIdx);

      final winAngleStep = 2.0 * math.pi / span;
      final winCosStep = math.cos(winAngleStep);
      final winSinStep = math.sin(winAngleStep);

      for (var vIdx = 0; vIdx < chord.length; vIdx++) {
        final freq = chord[vIdx];
        final omega = 2.0 * math.pi * freq / _sampleRate;
        final cosStep = math.cos(omega);
        final sinStep = math.sin(omega);
        final t0 = startIdx / _sampleRate;
        var s = math.sin(2.0 * math.pi * freq * t0);
        var c = math.cos(2.0 * math.pi * freq * t0);

        final subFreq = freq * 0.5;
        final subOmega = 2.0 * math.pi * subFreq / _sampleRate;
        final subCosStep = math.cos(subOmega);
        final subSinStep = math.sin(subOmega);
        var subS = math.sin(2.0 * math.pi * subFreq * t0);
        var subC = math.cos(2.0 * math.pi * subFreq * t0);

        var winC = 1.0;
        var winS = 0.0;

        for (var i = startIdx; i < endIdx; i++) {
          final win = 0.5 - 0.5 * winC;
          var sample = s * 0.028 * win;
          if (vIdx == 0) {
            sample += subS * 0.018 * win;
            final nextSubS = subS * subCosStep + subC * subSinStep;
            subC = subC * subCosStep - subS * subSinStep;
            subS = nextSubS;
          }
          raw[i] += sample;

          final nextS = s * cosStep + c * sinStep;
          c = c * cosStep - s * sinStep;
          s = nextS;

          final nextWinC = winC * winCosStep - winS * winSinStep;
          winS = winS * winCosStep + winC * winSinStep;
          winC = nextWinC;
        }
      }
    }

    // 2. Warm celesta / music-box lullaby arpeggio (Bar 5 mirrors Bar 1)
    const pattern = <int>[0, 2, 3, 1, 2, 3, 2, 1];
    const stepSec = 0.5;
    final totalSteps = (totalSec / stepSec).floor();
    for (var step = 0; step < totalSteps; step++) {
      final bar = (step ~/ 8) % 4;
      final stepInBar = step % 8;
      if (stepInBar == 5 || stepInBar == 7) continue;
      final noteFreq = chords[bar][pattern[stepInBar]] * 2.0;
      _mixCelestaBellNote(
        raw,
        startSec: step * stepSec,
        durationSec: 1.55,
        freqHz: noteFreq,
        amplitude: stepInBar == 0 ? 0.095 : 0.078,
      );
    }

    // 3. Cozy warm hearth bed (deep low-pass ember rumble + gentle breathing LFO)
    final rng = math.Random(404);
    var lp1 = 0.0;
    var lp2 = 0.0;
    final lfoStep = 2.0 * math.pi / (4.0 * _sampleRate);
    final lfoCos = math.cos(lfoStep);
    final lfoSin = math.sin(lfoStep);
    var lfoS = 0.0;
    var lfoC = 1.0;

    for (var i = 0; i < totalSamples; i++) {
      final white = rng.nextDouble() * 2.0 - 1.0;
      lp1 = lp1 * 0.985 + white * 0.015;
      lp2 = lp2 * 0.955 + lp1 * 0.045;
      final emberBreath = 0.72 + 0.28 * lfoS;
      raw[i] += lp2 * 0.28 * emberBreath;

      final nextLfoS = lfoS * lfoCos + lfoC * lfoSin;
      lfoC = lfoC * lfoCos - lfoS * lfoSin;
      lfoS = nextLfoS;
    }

    // Soft distant muffled hearth ember pops (mirrored into overlap for continuity)
    const emberStarts = <double>[
      0.75,
      2.35,
      4.15,
      6.45,
      8.85,
      10.65,
      12.90,
      14.55,
      16.75,
    ];
    for (var e = 0; e < emberStarts.length; e++) {
      _mixPluckedWarmNote(
        raw,
        startSec: emberStarts[e],
        durationSec: 0.07,
        freqHz: 175.0 + (e % 3) * 35.0,
        amplitude: 0.015,
      );
    }

    // 4. Gentle evening cricket shimmer (soft nocturnal rhythmic pulse swells)
    const cricketStarts = <double>[1.1, 3.8, 6.4, 9.2, 11.9, 14.5, 17.1];
    for (var k = 0; k < cricketStarts.length; k++) {
      _mixCricketShimmer(
        raw,
        startSec: cricketStarts[k],
        durationSec: 0.42,
        carrierHz: k.isEven ? 3920.0 : 4160.0,
        amplitude: 0.012,
      );
    }

    return _encodeCrossfadedLoopWav(
      raw,
      loopSec: loopSec,
      overlapSec: overlapSec,
    );
  }

  void _mixCelestaBellNote(
    Float64List buffer, {
    required double startSec,
    required double durationSec,
    required double freqHz,
    required double amplitude,
  }) {
    final startIdx = (startSec * _sampleRate).round();
    final count = (durationSec * _sampleRate).round();
    final endIdx = math.min(buffer.length, startIdx + count);
    final attackSamples = math.max(1, (0.014 * _sampleRate).round());

    final omega = 2.0 * math.pi * freqHz / _sampleRate;
    final cosStep = math.cos(omega);
    final sinStep = math.sin(omega);
    var s = 0.0;
    var c = 1.0;

    final decayFundStep = math.exp(-3.1 / count);
    final decayHarmStep = math.exp(-8.5 / count);
    final decayBellStep = math.exp(-15.0 / count);
    var decayFund = 1.0;
    var decayHarm = 1.0;
    var decayBell = 1.0;

    final atkStep = math.pi / attackSamples;
    final atkCosStep = math.cos(atkStep);
    final atkSinStep = math.sin(atkStep);
    var atkC = 1.0;
    var atkS = 0.0;

    for (var i = startIdx; i < endIdx; i++) {
      final local = i - startIdx;
      double attack;
      if (local < attackSamples) {
        attack = 0.5 - 0.5 * atkC;
        final nextAtkC = atkC * atkCosStep - atkS * atkSinStep;
        atkS = atkS * atkCosStep + atkC * atkSinStep;
        atkC = nextAtkC;
      } else {
        attack = 1.0;
      }

      // Chebyshev-accelerated 2nd & 3rd harmonics for warm celesta shimmer
      final sin2 = 2.0 * s * c;
      final sin3 = 3.0 * s - 4.0 * s * s * s;
      final sample =
          (0.76 * s * decayFund +
              0.17 * sin2 * decayHarm +
              0.07 * sin3 * decayBell) *
          attack *
          amplitude;
      buffer[i] += sample;

      final nextS = s * cosStep + c * sinStep;
      c = c * cosStep - s * sinStep;
      s = nextS;

      decayFund *= decayFundStep;
      decayHarm *= decayHarmStep;
      decayBell *= decayBellStep;
    }
  }

  void _mixCricketShimmer(
    Float64List buffer, {
    required double startSec,
    required double durationSec,
    required double carrierHz,
    required double amplitude,
  }) {
    final startIdx = (startSec * _sampleRate).round();
    final count = (durationSec * _sampleRate).round();
    final endIdx = math.min(buffer.length, startIdx + count);
    final span = math.max(1, endIdx - startIdx);

    final omega = 2.0 * math.pi * carrierHz / _sampleRate;
    final cosStep = math.cos(omega);
    final sinStep = math.sin(omega);
    var s = 0.0;
    var c = 1.0;

    final pulseOmega = 2.0 * math.pi * 18.0 / _sampleRate;
    final pulseCosStep = math.cos(pulseOmega);
    final pulseSinStep = math.sin(pulseOmega);
    var pulseC = 1.0;
    var pulseS = 0.0;

    final winAngleStep = 2.0 * math.pi / span;
    final winCosStep = math.cos(winAngleStep);
    final winSinStep = math.sin(winAngleStep);
    var winC = 1.0;
    var winS = 0.0;

    for (var i = startIdx; i < endIdx; i++) {
      final win = 0.5 - 0.5 * winC;
      final pulse = 0.5 + 0.5 * pulseC;
      buffer[i] += s * win * pulse * amplitude;

      final nextS = s * cosStep + c * sinStep;
      c = c * cosStep - s * sinStep;
      s = nextS;

      final nextPulseC = pulseC * pulseCosStep - pulseS * pulseSinStep;
      pulseS = pulseS * pulseCosStep + pulseC * pulseSinStep;
      pulseC = nextPulseC;

      final nextWinC = winC * winCosStep - winS * winSinStep;
      winS = winS * winCosStep + winC * winSinStep;
      winC = nextWinC;
    }
  }

  void _mixPluckedWarmNote(
    Float64List buffer, {
    required double startSec,
    required double durationSec,
    required double freqHz,
    required double amplitude,
  }) {
    final startIdx = (startSec * _sampleRate).round();
    final count = (durationSec * _sampleRate).round();
    final endIdx = math.min(buffer.length, startIdx + count);
    final attackSamples = math.max(1, (0.022 * _sampleRate).round());

    final omega = 2.0 * math.pi * freqHz / _sampleRate;
    final cosStep = math.cos(omega);
    final sinStep = math.sin(omega);
    var s = 0.0;
    var c = 1.0;

    final decayFundStep = math.exp(-2.8 / count);
    final decayHarmStep = math.exp(-6.5 / count);
    final decayThirdStep = math.exp(-10.5 / count);
    var decayFund = 1.0;
    var decayHarm = 1.0;
    var decayThird = 1.0;

    final atkStep = math.pi / attackSamples;
    final atkCosStep = math.cos(atkStep);
    final atkSinStep = math.sin(atkStep);
    var atkC = 1.0;
    var atkS = 0.0;

    for (var i = startIdx; i < endIdx; i++) {
      final local = i - startIdx;
      double attack;
      if (local < attackSamples) {
        attack = 0.5 - 0.5 * atkC;
        final nextAtkC = atkC * atkCosStep - atkS * atkSinStep;
        atkS = atkS * atkCosStep + atkC * atkSinStep;
        atkC = nextAtkC;
      } else {
        attack = 1.0;
      }

      // Double-angle & triple-angle harmonic warmth without per-sample trig
      final sin2 = 2.0 * s * c;
      final sin3 = 3.0 * s - 4.0 * s * s * s;
      final sample =
          (0.80 * s * decayFund +
              0.16 * sin2 * decayHarm +
              0.04 * sin3 * decayThird) *
          attack *
          amplitude;
      buffer[i] += sample;

      final nextS = s * cosStep + c * sinStep;
      c = c * cosStep - s * sinStep;
      s = nextS;

      decayFund *= decayFundStep;
      decayHarm *= decayHarmStep;
      decayThird *= decayThirdStep;
    }
  }

  Uint8List _encodeCrossfadedLoopWav(
    Float64List raw, {
    required double loopSec,
    required double overlapSec,
  }) {
    final loopSamples = (loopSec * _sampleRate).round();
    final overlapSamples = (overlapSec * _sampleRate).round();
    final out = Float64List(loopSamples);

    final blendStep = math.pi / overlapSamples;
    final blendCosStep = math.cos(blendStep);
    final blendSinStep = math.sin(blendStep);
    var blendC = 1.0;
    var blendS = 0.0;

    for (var i = 0; i < overlapSamples; i++) {
      final w = 0.5 - 0.5 * blendC;
      out[i] = w * raw[i] + (1.0 - w) * raw[loopSamples + i];
      final nextC = blendC * blendCosStep - blendS * blendSinStep;
      blendS = blendS * blendCosStep + blendC * blendSinStep;
      blendC = nextC;
    }
    out.setRange(overlapSamples, loopSamples, raw, overlapSamples);

    return _floatBufferToWav(out);
  }

  Uint8List _buildNotesWav(List<_Note> notes) {
    var totalSamples = 0;
    for (final n in notes) {
      totalSamples += (n.durationSec * _sampleRate).round();
    }
    final out = Float64List(totalSamples);
    var cursor = 0;
    final invAttackSamples = 1.0 / (_sampleRate * 0.008);

    for (final note in notes) {
      final count = (note.durationSec * _sampleRate).round();
      final invCount = 1.0 / count;
      final omega = 2.0 * math.pi * note.freqHz / _sampleRate;
      final cosStep = math.cos(omega);
      final sinStep = math.sin(omega);
      var s = 0.0;
      var c = 1.0;

      for (var i = 0; i < count; i++) {
        final attack = (i * invAttackSamples).clamp(0.0, 1.0);
        final rem = 1.0 - (i * invCount);
        // Fast approximation of rem^1.45 using rem * sqrt(rem) (= rem^1.5)
        final decay = rem * math.sqrt(rem);
        final env = attack * decay * note.amplitude;
        final sin2 = 2.0 * s * c;
        out[cursor++] = (0.82 * s + 0.18 * sin2) * env;

        final nextS = s * cosStep + c * sinStep;
        c = c * cosStep - s * sinStep;
        s = nextS;
      }
    }
    return _floatBufferToWav(out);
  }

  Uint8List _floatBufferToWav(Float64List samples) {
    final numSamples = samples.length;
    final dataSize = numSamples * 2;
    final bytes = Uint8List(44 + dataSize);
    final buffer = ByteData.sublistView(bytes);

    void writeAscii(int offset, String s) {
      for (var i = 0; i < s.length; i++) {
        bytes[offset + i] = s.codeUnitAt(i);
      }
    }

    writeAscii(0, 'RIFF');
    buffer.setUint32(4, 36 + dataSize, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    buffer.setUint32(16, 16, Endian.little);
    buffer.setUint16(20, 1, Endian.little);
    buffer.setUint16(22, 1, Endian.little);
    buffer.setUint32(24, _sampleRate, Endian.little);
    buffer.setUint32(28, _sampleRate * 2, Endian.little);
    buffer.setUint16(32, 2, Endian.little);
    buffer.setUint16(34, 16, Endian.little);
    writeAscii(36, 'data');
    buffer.setUint32(40, dataSize, Endian.little);

    if (Endian.host == Endian.little) {
      final pcmView = Int16List.sublistView(bytes, 44);
      for (var i = 0; i < numSamples; i++) {
        var v = samples[i];
        if (v > 1.0) {
          v = 1.0;
        } else if (v < -1.0) {
          v = -1.0;
        }
        pcmView[i] = (v * 32767.0).round();
      }
    } else {
      for (var i = 0; i < numSamples; i++) {
        final pcm = (samples[i].clamp(-1.0, 1.0) * 32767.0).round();
        buffer.setInt16(44 + i * 2, pcm, Endian.little);
      }
    }
    return bytes;
  }
}

class _Note {
  const _Note(this.freqHz, this.durationSec, this.amplitude);
  final double freqHz;
  final double durationSec;
  final double amplitude;
}
