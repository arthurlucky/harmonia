import 'package:flutter_test/flutter_test.dart';
import 'package:harmonia/core/debug_log.dart';

void main() {
  group('DebugLog', () {
    test('does not record while disabled', () {
      final DebugLog log = DebugLog();
      log.record('player.error', error: 'hidden');
      expect(log.count, 0);
      expect(log.buildReport(), contains('Belum ada catatan'));
      log.dispose();
    });

    test('records while enabled and can be cleared', () {
      final DebugLog log = DebugLog(enabled: true);
      log.record(
        'player.error',
        error: 'boom',
        details: <String, Object?>{'code': 2},
      );
      expect(log.count, 1);
      expect(log.buildReport(), contains('boom'));
      expect(log.buildReport(), contains('code: 2'));

      log.clear();
      expect(log.count, 0);
      log.dispose();
    });

    test('stops collecting after it is disabled', () {
      final DebugLog log = DebugLog();
      log.setEnabled(true);
      expect(log.enabled, isTrue);
      log.record('one', message: 'first');
      final int before = log.count;

      log.setEnabled(false);
      log.record('two', message: 'second');
      expect(log.enabled, isFalse);
      expect(log.count, before + 1); // only the "disabled" marker is added
      expect(log.buildReport(), isNot(contains('second')));
      log.dispose();
    });

    test('redacts signed URLs, query strings and secret headers', () {
      final DebugLog log = DebugLog(enabled: true);
      log.record(
        'player.error',
        error:
            'GET https://rr1---sn.googlevideo.com/videoplayback'
            '?expire=1&sig=abc&n=xyz failed',
        details: <String, Object?>{
          'authorization': 'Bearer supersecret',
          'cookie': 'SID=secret',
          'host': 'rr1---sn.googlevideo.com',
        },
      );
      final String report = log.buildReport();

      expect(report, isNot(contains('sig=abc')));
      expect(report, isNot(contains('n=xyz')));
      expect(report, isNot(contains('supersecret')));
      expect(report, isNot(contains('SID=secret')));
      expect(report, contains('rr1---sn.googlevideo.com'));
      expect(report, contains('<redacted>'));
      log.dispose();
    });

    test('sanitize keeps harmless diagnostics intact', () {
      expect(
        DebugLog.sanitize('itag=140 mime=audio/mp4 source=newpipe:140'),
        'itag=140 mime=audio/mp4 source=newpipe:140',
      );
    });
  });
}
