import 'dart:io';

import 'package:flutter/foundation.dart';

import 'constants.dart';

/// How serious a diagnostic entry is.
enum DebugLevel { info, warning, error }

/// One timestamped diagnostic event.
@immutable
class DebugEntry {
  const DebugEntry({
    required this.at,
    required this.level,
    required this.event,
    required this.message,
    this.details = const <String, Object?>{},
    this.stackTrace,
  });

  final DateTime at;
  final DebugLevel level;
  final String event;
  final String message;
  final Map<String, Object?> details;
  final String? stackTrace;
}

/// An in-memory ring buffer of playback diagnostics.
///
/// The buffer is only written while [enabled] is true. Existing entries stay
/// available after the user turns the mode off, so an error captured a moment
/// earlier can still be copied from Settings. Nothing is sent anywhere: the
/// report is copied to the clipboard by the user.
///
/// [sanitize] is deliberately aggressive. Stream URLs are signed and contain
/// `sig`/`n`/`pot` tokens; a report that leaked one would be a credential leak,
/// so only the scheme, host and path survive. Query strings and common secret
/// header values are removed before anything reaches the buffer.
class DebugLog extends ChangeNotifier {
  DebugLog({this.maxEntries = 150, bool enabled = false}) : _enabled = enabled;

  /// The app-wide buffer used by the player and the Settings screen.
  static final DebugLog instance = DebugLog();

  final int maxEntries;
  final List<DebugEntry> _entries = <DebugEntry>[];
  bool _enabled;
  bool _disposed = false;

  bool get enabled => _enabled;

  int get count => _entries.length;

  bool get hasEntries => _entries.isNotEmpty;

  List<DebugEntry> get entries => List<DebugEntry>.unmodifiable(_entries);

  /// Turns collection on or off. Entries are kept when it is turned off.
  void setEnabled(bool value) {
    if (_enabled == value) return;
    if (value) {
      _enabled = true;
      record(
        'debug.enabled',
        level: DebugLevel.info,
        message: 'Mode debug diaktifkan.',
      );
    } else {
      record(
        'debug.disabled',
        level: DebugLevel.info,
        message: 'Mode debug dimatikan.',
      );
      _enabled = false;
      _notify();
    }
  }

  /// Adds an entry if debug mode is on.
  void record(
    String event, {
    DebugLevel level = DebugLevel.error,
    Object? error,
    String? message,
    StackTrace? stackTrace,
    Map<String, Object?> details = const <String, Object?>{},
  }) {
    if (!_enabled) return;
    final String text = sanitize(message ?? error?.toString() ?? '');
    final Map<String, Object?> safeDetails = <String, Object?>{};
    details.forEach((String key, Object? value) {
      safeDetails[key] = _sensitiveKeys.contains(key.toLowerCase())
          ? '<redacted>'
          : _sanitizeValue(value);
    });
    _entries.add(
      DebugEntry(
        at: DateTime.now(),
        level: level,
        event: event,
        message: text,
        details: safeDetails,
        stackTrace: stackTrace == null
            ? null
            : _truncate(sanitize(stackTrace.toString()), 4000),
      ),
    );
    while (_entries.length > maxEntries) {
      _entries.removeAt(0);
    }
    _notify();
  }

  void clear() {
    if (_entries.isEmpty) return;
    _entries.clear();
    _notify();
  }

  /// A human-readable report suitable for pasting into `error/*.txt`.
  String buildReport({String? context}) {
    final StringBuffer out = StringBuffer()
      ..writeln('===== Harmonia debug report =====')
      ..writeln('Generated : ${DateTime.now().toIso8601String()}')
      ..writeln('App       : ${AppInfo.version} (${AppInfo.milestone})')
      ..writeln(
        'Platform  : ${Platform.operatingSystem} '
        '${Platform.operatingSystemVersion}',
      )
      ..writeln('Debug mode: ${_enabled ? 'on' : 'off'}');
    if (context != null && context.trim().isNotEmpty) {
      out.writeln('Context   : ${sanitize(context.trim())}');
    }
    out
      ..writeln('Entries   : ${_entries.length}')
      ..writeln(
        'Note      : URL, query string, token, dan header sensitif '
        'disamarkan.',
      )
      ..writeln('================================');

    if (_entries.isEmpty) {
      out.writeln(
        'Belum ada catatan. Aktifkan Mode debug lalu ulangi pemutaran.',
      );
      return out.toString();
    }

    for (final DebugEntry entry in _entries) {
      out
        ..writeln()
        ..writeln(
          '[${entry.at.toIso8601String()}] '
          '${entry.level.name.toUpperCase()} ${entry.event}',
        );
      if (entry.message.isNotEmpty) {
        out.writeln('  error: ${entry.message}');
      }
      entry.details.forEach((String key, Object? value) {
        out.writeln('  $key: $value');
      });
      final String? stack = entry.stackTrace;
      if (stack != null && stack.trim().isNotEmpty) {
        out.writeln('  stack:');
        for (final String line in stack.split('\n').take(20)) {
          out.writeln('    $line');
        }
      }
    }
    return out.toString();
  }

  /// Removes signed URLs, query strings and common secret header values.
  static String sanitize(String input) {
    if (input.isEmpty) return input;
    String out = input.replaceAllMapped(
      _urlPattern,
      (Match match) => _redactUrl(match.group(0)!),
    );
    out = out.replaceAllMapped(
      _authPattern,
      (Match match) => '${match.group(1)}: <redacted>',
    );
    out = out.replaceAllMapped(
      _secretParamPattern,
      (Match match) => '${match.group(1)}=<redacted>',
    );
    return out;
  }

  static final RegExp _urlPattern = RegExp(
    r'https?://[^\s<>"\)]+',
    caseSensitive: false,
  );
  static final RegExp _authPattern = RegExp(
    r'(authorization|cookie|set-cookie)\s*[:=][^\r\n]+',
    caseSensitive: false,
  );
  static final RegExp _secretParamPattern = RegExp(
    r'(sig|lsig|n|pot|token|access_token|sparams)=([^\s&,;]+)',
    caseSensitive: false,
  );

  static const Set<String> _sensitiveKeys = <String>{
    'authorization',
    'cookie',
    'set-cookie',
    'token',
    'access_token',
  };

  static String _redactUrl(String raw) {
    final int query = raw.indexOf('?');
    final int fragment = raw.indexOf('#');
    int cut = raw.length;
    if (query >= 0 && query < cut) cut = query;
    if (fragment >= 0 && fragment < cut) cut = fragment;
    final String base = raw.substring(0, cut);
    return query >= 0 && query == cut ? '$base?<redacted>' : base;
  }

  static Object? _sanitizeValue(Object? value) {
    if (value == null) return null;
    if (value is String) return sanitize(value);
    if (value is num || value is bool) return value;
    if (value is Uri) return sanitize(value.toString());
    if (value is Iterable) {
      return value.map(_sanitizeValue).toList(growable: false);
    }
    if (value is Map) {
      final Map<String, Object?> map = <String, Object?>{};
      value.forEach((Object? key, Object? item) {
        map[key?.toString() ?? '?'] = _sanitizeValue(item);
      });
      return map;
    }
    return sanitize(value.toString());
  }

  static String _truncate(String value, int max) =>
      value.length <= max ? value : '${value.substring(0, max)}…';

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
