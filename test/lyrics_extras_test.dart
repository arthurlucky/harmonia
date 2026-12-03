import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:harmonia/data/models/lyrics.dart';
import 'package:harmonia/data/sources/lyrics_parser.dart';
import 'package:harmonia/data/sources/lyrics_translator.dart';

void main() {
  group('LyricsParser extras', () {
    test('LyricsPlus lines keep their singer as the agent', () async {
      final String content = await File(
        'test/fixtures/lyrics_lyricsplus.json',
      ).readAsString();
      final Lyrics? lyrics = LyricsParser.fromLyricsPlus(
        jsonDecode(content) as Map<String, dynamic>,
      );

      expect(lyrics, isNotNull);
      expect(lyrics!.lines.first.agent, 'v1');
      expect(lyrics.lines.first.isSecondaryAgent, isFalse);
    });

    test('fromPlain makes untimed lines', () {
      final Lyrics? lyrics = LyricsParser.fromPlain(
        'Line one\n\n  Line two  \n',
        title: 'T',
        artist: 'A',
      );

      expect(lyrics, isNotNull);
      expect(lyrics!.lines.map((LyricLine l) => l.text), <String>[
        'Line one',
        'Line two',
      ]);
      expect(lyrics.isSynced, isFalse);
      expect(LyricsParser.fromPlain('   \n\n'), isNull);
    });

    test('parseUserText chooses LRC when timestamps are present', () {
      final Lyrics? synced = LyricsParser.parseUserText(
        '[00:01.00]Hello\n[00:04.50]World',
      );
      expect(synced, isNotNull);
      expect(synced!.isSynced, isTrue);
      expect(synced.source, LyricsSource.custom);
      expect(synced.lines[1].start, const Duration(milliseconds: 4500));

      final Lyrics? plain = LyricsParser.parseUserText('Just words');
      expect(plain, isNotNull);
      expect(plain!.isSynced, isFalse);
      expect(plain.source, LyricsSource.custom);
    });

    test('toLrc round-trips synced lyrics', () {
      final Lyrics? original = LyricsParser.fromLrc(
        '[00:02.00]Hati-hati di jalan\n[01:06.25]Jangan cepat-cepat\n',
      );
      final String text = LyricsParser.toLrc(original!);

      expect(text, '[00:02.00]Hati-hati di jalan\n[01:06.25]Jangan cepat-cepat');

      final Lyrics? again = LyricsParser.fromLrc(text);
      expect(again!.lines.length, 2);
      expect(again.lines[1].start, const Duration(seconds: 66, milliseconds: 250));
    });

    test('toLrc writes plain lyrics without timestamps', () {
      final Lyrics? plain = LyricsParser.fromPlain('One\nTwo');

      expect(LyricsParser.toLrc(plain!), 'One\nTwo');
    });
  });

  group('LyricLine.sungEnd', () {
    test('word-synced lines end when the last word ends', () {
      const LyricLine line = LyricLine(
        start: Duration(seconds: 2),
        end: Duration(seconds: 5),
        text: 'hello world',
        words: <LyricWord>[
          LyricWord(
            start: Duration(seconds: 2),
            end: Duration(milliseconds: 3500),
            text: 'hello ',
          ),
          LyricWord(
            start: Duration(milliseconds: 3500),
            end: Duration(seconds: 5),
            text: 'world',
          ),
        ],
      );

      expect(line.sungEnd, const Duration(seconds: 5));
    });

    test('plain lines are capped so a long gap can be detected', () {
      const LyricLine line = LyricLine(
        start: Duration(seconds: 10),
        end: Duration(seconds: 40),
        text: 'short',
      );

      // 5 characters ≈ 450 ms, clamped to the 1.8 s minimum.
      expect(line.sungEnd, const Duration(milliseconds: 11800));
      expect(line.end - line.sungEnd, greaterThan(const Duration(seconds: 6)));
    });
  });

  group('LyricsTranslator.parse', () {
    test('joins translated chunks and reads the romanisation', () {
      const String body =
          '[[["Halo dunia","こんにちは世界",null,null,10],'
          '[null,null,"Halo dunia","Konnichiwa sekai"]],null,"ja"]';

      final ({String? translation, String? romanization}) parsed =
          LyricsTranslator.parse(body);

      expect(parsed.translation, 'Halo dunia');
      expect(parsed.romanization, 'Konnichiwa sekai');
    });

    test('survives garbage', () {
      expect(LyricsTranslator.parse('not json').translation, isNull);
      expect(LyricsTranslator.parse('{}').translation, isNull);
      expect(LyricsTranslator.parse('[]').romanization, isNull);
    });
  });
}
