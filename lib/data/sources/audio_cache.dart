import 'dart:io';

import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Manages cached audio files for streaming playback.
///
/// Files are stored in the app's temporary directory under `harmonia_audio/`.
/// Each cached track has three files:
/// - `{videoId}.m4a` or `{videoId}.webm` — the complete audio file.
/// - `{videoId}.{ext}.part` — the file while it is still downloading.
/// - `{videoId}.{ext}.mime` — the MIME type sidecar written by just_audio.
class AudioCache {
  AudioCache(this._dir);

  final Directory _dir;

  static const List<String> _extensions = <String>['m4a', 'webm'];

  /// Opens the cache directory. Creates it if needed.
  static Future<AudioCache> open() async {
    final temp = await getTemporaryDirectory();
    final cache = Directory(p.join(temp.path, 'harmonia_audio'));
    await cache.create(recursive: true);
    return AudioCache(cache);
  }

  /// Returns the final cache file path for a video ID.
  File fileFor(String videoId, {String? mimeType}) {
    return File(p.join(_dir.path, '$videoId.${_extensionFor(mimeType)}'));
  }

  /// Returns the complete cached file for [videoId], if one exists.
  Future<File?> cachedFile(String videoId) async {
    for (final String extension in _extensions) {
      final File file = File(p.join(_dir.path, '$videoId.$extension'));
      if (!await file.exists()) continue;
      final FileStat stat = await file.stat();
      if (stat.size > 1024) return file;
    }
    return null;
  }

  /// Returns true if a complete cached file exists (not partial).
  Future<bool> isCached(String videoId) async =>
      await cachedFile(videoId) != null;

  /// Returns an AudioSource for playback: cached file if complete, otherwise a
  /// direct stream with the headers YouTube minted the URL for.
  ///
  /// Direct streaming (instead of a lock-caching source) keeps seeking working
  /// and avoids downloading a whole track just to start it. Offline downloads
  /// are handled separately by the download feature.
  Future<AudioSource> sourceFor(
    String videoId,
    Uri streamUri, {
    Map<String, String>? headers,
    String? mimeType,
  }) async {
    final File preferred = fileFor(videoId, mimeType: mimeType);
    if (await preferred.exists() && (await preferred.stat()).size > 1024) {
      return AudioSource.uri(Uri.file(preferred.path));
    }
    final File? cached = await cachedFile(videoId);
    if (cached != null) {
      return AudioSource.uri(Uri.file(cached.path));
    }
    return AudioSource.uri(streamUri, headers: headers);
  }

  /// Deletes cached files for a video ID.
  Future<void> deleteFor(String videoId) async {
    for (final String extension in _extensions) {
      final File file = File(p.join(_dir.path, '$videoId.$extension'));
      for (final File target in <File>[
        file,
        File('${file.path}.part'),
        File('${file.path}.mime'),
      ]) {
        try {
          if (await target.exists()) await target.delete();
        } on FileSystemException {
          // Ignore: file may be in use or already deleted.
        }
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
      final List<File> audioFiles = <File>[];
      int totalSize = 0;

      for (final entity in entities) {
        if (entity is File && _isAudioFile(entity)) {
          final stat = await entity.stat();
          totalSize += stat.size;
          audioFiles.add(entity);
        }
      }

      if (totalSize > maxBytes) {
        audioFiles.sort(
          (a, b) => a.statSync().modified.compareTo(b.statSync().modified),
        );
        for (final file in audioFiles) {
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

  /// Total size of all cached audio files.
  Future<int> sizeBytes() async {
    int size = 0;
    try {
      final entities = await _dir.list().toList();
      for (final entity in entities) {
        if (entity is File && _isAudioFile(entity)) {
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

  static bool _isAudioFile(File file) {
    return _extensions.any((String extension) => file.path.endsWith('.$extension'));
  }

  static String _extensionFor(String? mimeType) {
    final String mime = mimeType?.toLowerCase() ?? '';
    if (mime.contains('webm') || mime.contains('opus')) return 'webm';
    return 'm4a';
  }
}
