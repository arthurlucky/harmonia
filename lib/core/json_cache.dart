import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Tiny on-disk cache for JSON API responses.
///
/// Every entry stores an absolute expiry timestamp, so the cache is safe to
/// share between app launches. All IO failures are swallowed: a cache miss is
/// always preferable to a crash.
class JsonCache {
  JsonCache(this._directory);

  final Directory _directory;

  static Future<JsonCache?> open({String folder = 'innertube_cache'}) async {
    try {
      final Directory documents = await getApplicationDocumentsDirectory();
      final Directory directory = Directory(p.join(documents.path, folder));
      await directory.create(recursive: true);
      return JsonCache(directory);
    } on Object {
      return null;
    }
  }

  File _fileFor(String key) => File(p.join(_directory.path, '${_hash(key)}.json'));

  Future<Map<String, Object?>?> read(
    String key, {
    Duration ttl = const Duration(minutes: 15),
  }) async {
    try {
      final File file = _fileFor(key);
      if (!await file.exists()) return null;
      final Object? decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return null;
      final Map<String, Object?> entry = decoded.cast<String, Object?>();
      final Object? expiresAt = entry['expiresAt'];
      if (expiresAt is! int ||
          DateTime.now().millisecondsSinceEpoch > expiresAt) {
        return null;
      }
      final Object? body = entry['body'];
      if (body is Map<String, Object?>) return body;
      if (body is Map) return body.cast<String, Object?>();
      return null;
    } on Object {
      return null;
    }
  }

  Future<void> write(
    String key,
    Map<String, Object?> body, {
    Duration ttl = const Duration(minutes: 15),
  }) async {
    try {
      final File file = _fileFor(key);
      final String payload = jsonEncode(<String, Object?>{
        'expiresAt': DateTime.now().add(ttl).millisecondsSinceEpoch,
        'body': body,
      });
      await file.writeAsString(payload, flush: true);
    } on Object {
      // A failing cache write must never break playback or browsing.
    }
  }

  Future<void> clear() async {
    try {
      if (await _directory.exists()) {
        await _directory.delete(recursive: true);
      }
      await _directory.create(recursive: true);
    } on Object {
      // Ignore: clearing is best-effort.
    }
  }

  /// 32-bit FNV-1a, enough to spread cache keys across files.
  static String _hash(String input) {
    int hash = 0x811c9dc5;
    for (final int byte in utf8.encode(input)) {
      hash ^= byte;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }
}
