import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Delivery channel used for a feedback or social-sharing action.
enum CommunityDeliveryMethod {
  nativeShare,
  emailApp,
  clipboardFallback,
  savedFile,
  unavailable,
}

/// Outcome of a cross-platform community action.
class CommunityActionResult {
  const CommunityActionResult({
    required this.success,
    required this.method,
    this.savedFilePath,
  });

  final bool success;
  final CommunityDeliveryMethod method;
  final String? savedFilePath;
}

/// Cross-platform bridge for Solville feedback and postcard sharing.
///
/// Uses the native `pt.solal.solville/community` MethodChannel on Android with
/// graceful [Clipboard.setData] and optional PNG export fallback on Desktop,
/// Web, and widget tests. Collects zero analytics or background telemetry.
class CommunityBridgeService {
  CommunityBridgeService({
    MethodChannel? channel,
    this.isAndroidOverride,
    Future<void> Function(String text)? clipboardWriter,
    this.pngSaver,
  }) : _channel = channel ?? const MethodChannel(channelName),
       _clipboardWriter = clipboardWriter ?? _defaultClipboardWriter;

  static const String channelName = 'pt.solal.solville/community';
  static const String feedbackEmail = 'solal.studios.contact@gmail.com';
  static const String appVersionLabel = '1.8.0+14';

  final MethodChannel _channel;
  final bool? isAndroidOverride;
  final Future<void> Function(String text) _clipboardWriter;
  final Future<String?> Function(Uint8List pngBytes, String fileName)?
  pngSaver;

  bool get _isAndroid =>
      isAndroidOverride ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  /// Whether PNG file export is supported on this runtime / configuration.
  bool get supportsPngExport => _isAndroid || pngSaver != null;

  /// Human-readable platform summary for optional user-reviewed feedback text.
  String get platformSummary {
    if (kIsWeb) return 'Web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'Android',
      TargetPlatform.iOS => 'iOS',
      TargetPlatform.windows => 'Windows',
      TargetPlatform.macOS => 'macOS',
      TargetPlatform.linux => 'Linux',
      TargetPlatform.fuchsia => 'Fuchsia',
    };
  }

  static Future<void> _defaultClipboardWriter(String text) {
    return Clipboard.setData(ClipboardData(text: text));
  }

  Future<void> copyToClipboard(String text) async {
    await _clipboardWriter(text);
  }

  /// Shares [text] via Android's native `ACTION_SEND` chooser, falling back to
  /// copying to the clipboard on Desktop, Web, or when no share target exists.
  Future<CommunityActionResult> shareText({
    required String text,
    String? subject,
  }) async {
    if (_isAndroid) {
      try {
        final launched = await _channel.invokeMethod<bool>('shareText', <String, Object?>{
          'text': text,
          if (subject != null && subject.isNotEmpty) 'subject': subject,
        });
        if (launched == true) {
          return const CommunityActionResult(
            success: true,
            method: CommunityDeliveryMethod.nativeShare,
          );
        }
      } on PlatformException {
        // Fall back to clipboard below.
      } on MissingPluginException {
        // Fall back to clipboard below.
      }
    }

    await _clipboardWriter(text);
    return const CommunityActionResult(
      success: true,
      method: CommunityDeliveryMethod.clipboardFallback,
    );
  }

  /// Launches the device's email composer addressed to [feedbackEmail], falling
  /// back to copying the formatted email draft to the clipboard.
  Future<CommunityActionResult> sendFeedbackEmail({
    required String subject,
    required String body,
  }) async {
    if (_isAndroid) {
      try {
        final launched = await _channel.invokeMethod<bool>(
          'sendFeedbackEmail',
          <String, Object?>{
            'email': feedbackEmail,
            'subject': subject,
            'body': body,
          },
        );
        if (launched == true) {
          return const CommunityActionResult(
            success: true,
            method: CommunityDeliveryMethod.emailApp,
          );
        }
      } on PlatformException {
        // Fall back to clipboard below.
      } on MissingPluginException {
        // Fall back to clipboard below.
      }
    }

    final fallbackText = 'To: $feedbackEmail\nSubject: $subject\n\n$body';
    await _clipboardWriter(fallbackText);
    return const CommunityActionResult(
      success: true,
      method: CommunityDeliveryMethod.clipboardFallback,
    );
  }

  /// Exports a rendered postcard PNG where supported, or falls back cleanly to
  /// copying [fallbackText] if provided.
  Future<CommunityActionResult> savePostcardPng({
    required Uint8List pngBytes,
    String fileName = 'solville_postcard.png',
    String? fallbackText,
  }) async {
    if (pngBytes.isNotEmpty) {
      if (pngSaver != null) {
        try {
          final saved = await pngSaver!(pngBytes, fileName);
          if (saved != null && saved.isNotEmpty) {
            return CommunityActionResult(
              success: true,
              method: CommunityDeliveryMethod.savedFile,
              savedFilePath: saved,
            );
          }
        } catch (_) {}
      }

      if (_isAndroid) {
        try {
          final saved = await _channel.invokeMethod<String>(
            'savePostcardPng',
            <String, Object?>{'bytes': pngBytes, 'fileName': fileName},
          );
          if (saved != null && saved.isNotEmpty) {
            return CommunityActionResult(
              success: true,
              method: CommunityDeliveryMethod.savedFile,
              savedFilePath: saved,
            );
          }
        } on PlatformException {
          // Fall through to clipboard fallback.
        } on MissingPluginException {
          // Fall through to clipboard fallback.
        }
      }
    }

    if (fallbackText != null && fallbackText.isNotEmpty) {
      await _clipboardWriter(fallbackText);
      return const CommunityActionResult(
        success: true,
        method: CommunityDeliveryMethod.clipboardFallback,
      );
    }

    return const CommunityActionResult(
      success: false,
      method: CommunityDeliveryMethod.unavailable,
    );
  }
}
