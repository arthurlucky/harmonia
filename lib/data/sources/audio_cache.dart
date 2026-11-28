import 'dart:io';

import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Manages cached audio files for streaming playback.
///
/// Files are stored in the app's temporary directory under `harmonia_audio/`.
/// Each cached track has three files:
/// - `{videoId}.m4a` — the complete audio file (or `.part` while downloading).
/// - `{videoId}.m4a.mime` — MIME type sidecar written by just_audio.
class AudioCache {
  AudioCache(this._dir);

  final Directory _dir;

  /// Opens the cache directory. Creates it if needed.
  static Future<AudioCache> open() async {
    final temp = await getTemporaryDirectory();
    final cache = Directory(p.join(temp.path, 'harmonia_audio'));
    await cache.create(recursive: true);
    return AudioCache(cache);
  }

  /// Returns the final cache file path for a video ID.
  File fileFor(String videoId) => File(p.join(_dir.path, '$videoId.m4a'));

  /// Returns true if a complete cached file exists (not partial).
  Future<bool> isCached(String videoId) async {
    final file = fileFor(videoId);
    if (!await file.exists()) return false;
    final stat = await file.stat();
    return stat.size > 1024; // at least 1 KB
  }

  /// Returns an AudioSource for playback: cached file if complete, else
  /// a streaming source that downloads and caches simultaneously.
  Future<AudioSource> sourceFor(
    String videoId,
    Uri streamUri, {
    Map<String, String>? headers,
  }) async {
    final file = fileFor(videoId);
    if (await isCached(videoId)) {
      return AudioSource.uri(Uri.file(file.path));
    }
    // ignore: avoid_as, experimental_member_use
    return LockCachingAudioSource(
      streamUri,
      cacheFile: file,
      headers: headers,
    ) as AudioSource;
  }

  /// Deletes cached files for a video ID.
  Future<void> deleteFor(String videoId) async {
    final file = fileFor(videoId);
    final part = File('${file.path}.part');
    final mime = File('${file.path}.mime');

    for (final f in [file, part, mime]) {
      try {
        if (await f.exists()) {
          await f.delete();
        }
      } on FileSystemException {
        // Ignore: file may be in use or already deleted.
      }
    }
  }

  /// Removes incomplete `.part` files from cache directory.
  Future<void> sweepPartials() async {
    try {
      final entities = await _dir.list().toList();
      for (final entity in entities) {
        if (entity is File && entity.path.endsWith('.part')) {
          await entity.delete();
        }
      }
    } on FileSystemException {
      // Ignore if dir is inaccessible.
    }
  }

  /// Enforces a quota by deleting oldest files when total size exceeds [maxBytes].
  Future<void> enforceQuota({int maxBytes = 500 * 1024 * 1024}) async {
    try {
      final entities = await _dir.list().toList();
      final m4aFiles = <File>[];
      int totalSize = 0;

      for (final entity in entities) {
        if (entity is File && entity.path.endsWith('.m4a')) {
          final stat = await entity.stat();
          totalSize += stat.size;
          m4aFiles.add(entity);
        }
      }

      if (totalSize > maxBytes) {
        m4aFiles.sort((a, b) => a.statSync().modified.compareTo(b.statSync().modified));
        for (final file in m4aFiles) {
          if (totalSize <= maxBytes) break;
          final stat = await file.stat();
          await deleteFor(p.basenameWithoutExtension(file.path));
          totalSize -= stat.size;
        }
      }
    } on FileSystemException {
      // Ignore if dir is inaccessible.
    }
  }

  /// Total size of all cached `.m4a` files.
  Future<int> sizeBytes() async {
    int size = 0;
    try {
      final entities = await _dir.list().toList();
      for (final entity in entities) {
        if (entity is File && entity.path.endsWith('.m4a')) {
          final stat = await entity.stat();
          size += stat.size;
        }
      }
    } on FileSystemException {
      // Return partial size.
    }
    return size;
  }

  /// Clears entire cache directory.
  Future<void> clear() async {
    try {
      await _dir.delete(recursive: true);
    } on FileSystemException {
      // Ignore.
    }
  }
}
