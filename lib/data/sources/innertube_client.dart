import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/media.dart';
import 'innertube_parser.dart';
import 'search_filters.dart';

/// Raised when YouTube Music cannot be reached or returns an unusable payload.
class MusicApiException implements Exception {
  const MusicApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() =>
      statusCode == null ? message : '$message (HTTP $statusCode)';
}

/// Minimal client for the unofficial YouTube Music (InnerTube) web API.
///
/// Only three endpoints are needed: `search`, `browse` and — in M3 — `player`.
/// Requests pretend to be the web music client, which is what the official
/// web app uses.
class InnerTubeClient {
  InnerTubeClient({http.Client? httpClient})
    : _http = httpClient ?? http.Client();

  final http.Client _http;

  static const String _baseUrl = 'https://music.youtube.com/youtubei/v1';
  static const String _clientVersion = '1.20241127.01.00';
  static const Duration _timeout = Duration(seconds: 20);

  static const Map<String, String> _headers = <String, String>{
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    'Origin': 'https://music.youtube.com',
    'Referer': 'https://music.youtube.com/',
    'Accept-Language': 'en-US,en;q=0.9',
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
  };

  Future<Map<String, Object?>> search({
    required String query,
    MediaKind filter = MediaKind.song,
  }) {
    final String? params = SearchFilters.forKind(filter);
    return _post('search', <String, Object?>{
      'query': query,
      if (params != null) 'params': params,
    });
  }

  Future<Map<String, Object?>> browse(String browseId) {
    return _post('browse', <String, Object?>{'browseId': browseId});
  }

  Future<Map<String, Object?>> _post(
    String endpoint,
    Map<String, Object?> body,
  ) async {
    final Uri uri = Uri.parse('$_baseUrl/$endpoint?prettyPrint=false');
    final Map<String, Object?> payload = <String, Object?>{
      'context': <String, Object?>{
        'client': <String, Object?>{
          'clientName': 'WEB_REMIX',
          'clientVersion': _clientVersion,
          'hl': 'en',
          'gl': 'ID',
        },
      },
      ...body,
    };

    final http.Response response;
    try {
      response = await _http
          .post(uri, headers: _headers, body: jsonEncode(payload))
          .timeout(_timeout);
    } on TimeoutException {
      throw const MusicApiException(
        'YouTube Music tidak merespons. Periksa koneksi lalu coba lagi.',
      );
    } on Object catch (error) {
      throw MusicApiException('Tidak bisa menghubungi YouTube Music: $error');
    }

    if (response.statusCode != 200) {
      throw MusicApiException(
        'YouTube Music membalas dengan galat.',
        statusCode: response.statusCode,
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const MusicApiException('Respons YouTube Music tidak valid.');
    }
    final Map<String, Object?>? map = asMap(decoded);
    if (map == null) {
      throw const MusicApiException('Respons YouTube Music tidak dikenali.');
    }
    return map;
  }

  void close() => _http.close();
}
