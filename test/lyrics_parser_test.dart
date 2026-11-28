import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:harmonia/data/models/lyrics.dart';
import 'package:harmonia/data/sources/lyrics_parser.dart';

void main() {
  group('LyricsParser', () {
    test('fromLyricsPlus parses syllable JSON', () async {
      final File fixture = File('test/fixtures/lyrics_lyricsplus.json');
      final String content = await fixture.readAsString();
      final Map<String, Object?> json =
          jsonDecode(content) as Map<String, Object?>;

      final Lyrics? lyrics = LyricsParser.fromLyricsPlus(json);

      expect(lyrics, isNotNull);
      expect(lyrics!.lines.length, equals(2));
      expect(lyrics.source, equals(LyricsSource.lyricsPlus));
      expect(lyrics.lines[0].text, contains('Hati'));
      expect(lyrics.lines[0].isWordSynced, true);
      expect(lyrics.lines[0].words.length, greaterThan(0));
      expect(
        lyrics.lines[0].start,
        equals(const Duration(milliseconds: 2000)),
      );
    });

    test('fromLrc parses LRC format', () async {
      final File fixture = File('test/fixtures/lyrics_lrc.txt');
      final String content = await fixture.readAsString();

      final Lyrics? lyrics =
          LyricsParser.fromLrc(content, title: 'Test', artist: 'Artist');

      expect(lyrics, isNotNull);
      expect(lyrics!.lines.length, equals(3));
      expect(lyrics.source, equals(LyricsSource.lrcLib));
      expect(lyrics.lines[0].text, contains('Hati'));
      expect(lyrics.lines[0].start, equals(const Duration(seconds: 2)));
    });

    test('indexAt finds current line', () async {
      final File fixture = File('test/fixtures/lyrics_lyricsplus.json');
      final String content = await fixture.readAsString();
      final Map<String, Object?> json =
          jsonDecode(content) as Map<String, Object?>;

      final Lyrics? lyrics = LyricsParser.fromLyricsPlus(json);

      expect(lyrics, isNotNull);
      expect(lyrics!.indexAt(const Duration(milliseconds: 2000)), equals(0));
      expect(lyrics.indexAt(const Duration(milliseconds: 5500)), equals(0));
      expect(lyrics.indexAt(const Duration(milliseconds: 6000)), equals(1));
      expect(lyrics.indexAt(const Duration(milliseconds: 100)), equals(-1));
    });

    test('wordAt finds active word', () async {
      final File fixture = File('test/fixtures/lyrics_lyricsplus.json');
      final String content = await fixture.readAsString();
      final Map<String, Object?> json =
          jsonDecode(content) as Map<String, Object?>;

      final Lyrics? lyrics = LyricsParser.fromLyricsPlus(json);

      expect(lyrics, isNotNull);
      final LyricLine line = lyrics!.lines[0];
      final LyricWord? word = line.wordAt(const Duration(milliseconds: 2100));
      expect(word, isNotNull);
      expect(word!.text, equals('Hati'));
    });
  });
}
