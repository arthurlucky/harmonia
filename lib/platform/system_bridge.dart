import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The Dart side of Harmonia's Android host (`PlatformBridge.kt`).
///
/// Everything here degrades quietly when the native side is missing (tests,
/// desktop, hot restart), so UI code never needs its own try/catch.
class SystemBridge {
  SystemBridge._() {
    _channel.setMethodCallHandler(_onCall);
  }

  static final SystemBridge instance = SystemBridge._();

  static const MethodChannel _channel = MethodChannel(
    'com.arthurlucky.harmonia/system',
  );

  /// System media volume as a 0..1 fraction, kept current while
  /// [startVolumeUpdates] is active.
  final ValueNotifier<double> volume = ValueNotifier<double>(0.5);

  int _volumeListeners = 0;

  Future<dynamic> _onCall(MethodCall call) async {
    if (call.method == 'volumeChanged') {
      final num? value = call.arguments as num?;
      if (value != null) {
        volume.value = value.toDouble().clamp(0.0, 1.0).toDouble();
      }
    }
    return null;
  }

  Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (error) {
      debugPrint('SystemBridge.$method failed: ${error.message}');
      return null;
    }
  }

  // ----------------------------------------------------------------- volume

  /// Starts mirroring the system volume into [volume]. Pair with
  /// [stopVolumeUpdates].
  Future<void> startVolumeUpdates() async {
    _volumeListeners++;
    final double? current = await _invoke<double>('getVolume');
    if (current != null) volume.value = current.clamp(0.0, 1.0).toDouble();
    if (_volumeListeners == 1) await _invoke<void>('startVolumeUpdates');
  }

  Future<void> stopVolumeUpdates() async {
    if (_volumeListeners > 0) _volumeListeners--;
    if (_volumeListeners == 0) await _invoke<void>('stopVolumeUpdates');
  }

  Future<void> setVolume(double fraction) async {
    final double clamped = fraction.clamp(0.0, 1.0).toDouble();
    volume.value = clamped;
    await _invoke<void>('setVolume', clamped);
  }

  /// Opens the system output picker (Bluetooth, speaker, …).
  Future<void> openOutputSwitcher() => _invoke<void>('openOutputSwitcher');

  // ------------------------------------------------------------------ share

  Future<void> shareText(String text, {String? subject}) =>
      _invoke<void>('shareText', <String, Object?>{
        'text': text,
        'subject': subject,
      });

  // ------------------------------------------------------------------ files

  /// Lets the user pick a text file (CSV) and returns its contents, or null
  /// when cancelled.
  Future<String?> pickTextFile() => _invoke<String>('pickTextFile');

  /// Saves [content] through the system "save as" dialog. Returns true when
  /// the file was written.
  Future<bool> saveTextFile(String suggestedName, String content) async {
    final bool? ok = await _invoke<bool>('saveTextFile', <String, Object?>{
      'name': suggestedName,
      'content': content,
    });
    return ok ?? false;
  }

  // ---------------------------------------------------------------- launch

  /// Returns (and clears) an action the native side queued, such as
  /// `lyrics` when the Dynamic Island's lyrics button was tapped.
  Future<String?> consumeLaunchAction() => _invoke<String>('consumeLaunchAction');

  // ---------------------------------------------------------- dynamic island

  Future<bool> islandCanDraw() async =>
      await _invoke<bool>('islandCanDraw') ?? false;

  Future<void> islandRequestPermission() =>
      _invoke<void>('islandRequestPermission');

  Future<void> islandConfigure(Map<String, Object?> config) =>
      _invoke<void>('islandConfigure', config);

  Future<void> islandUpdate(Map<String, Object?> state) =>
      _invoke<void>('islandUpdate', state);

  Future<void> islandHide() => _invoke<void>('islandHide');
}
