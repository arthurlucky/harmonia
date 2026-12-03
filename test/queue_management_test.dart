import 'package:flutter_test/flutter_test.dart';
import 'package:harmonia/data/models/song.dart';
import 'package:harmonia/features/player/fake_playback_engine.dart';

const Song _a = Song(
  id: 'a',
  title: 'A',
  artist: 'X',
  duration: Duration(minutes: 1),
);
const Song _b = Song(
  id: 'b',
  title: 'B',
  artist: 'X',
  duration: Duration(minutes: 2),
);
const Song _c = Song(
  id: 'c',
  title: 'C',
  artist: 'X',
  duration: Duration(minutes: 3),
);
const Song _d = Song(
  id: 'd',
  title: 'D',
  artist: 'X',
  duration: Duration(minutes: 4),
);

List<String> _ids(FakePlaybackEngine engine) =>
    engine.state.queue.map((Song s) => s.id).toList();

void main() {
  late FakePlaybackEngine engine;

  setUp(() => engine = FakePlaybackEngine());
  tearDown(() => engine.disposeEngine());

  test('reorderQueue keeps the current track current', () async {
    await engine.playQueue(<Song>[_a, _b, _c], 1);

    await engine.reorderQueue(<Song>[_c, _b, _a]);
    expect(_ids(engine), <String>['c', 'b', 'a']);
    expect(engine.state.song?.id, 'b');
    expect(engine.state.index, 1);

    await engine.reorderQueue(<Song>[_b, _a, _c]);
    expect(engine.state.song?.id, 'b');
    expect(engine.state.index, 0);
  });

  test('reorderQueue ignores a list of the wrong size', () async {
    await engine.playQueue(<Song>[_a, _b, _c], 0);

    await engine.reorderQueue(<Song>[_c, _a]);

    expect(_ids(engine), <String>['a', 'b', 'c']);
  });

  test('removing a track before the current one shifts the index', () async {
    await engine.playQueue(<Song>[_a, _b, _c], 2);

    await engine.removeFromQueue(0);

    expect(_ids(engine), <String>['b', 'c']);
    expect(engine.state.index, 1);
    expect(engine.state.song?.id, 'c');
  });

  test('removing the current track moves on to the next', () async {
    await engine.playQueue(<Song>[_a, _b, _c], 1);

    await engine.removeFromQueue(1);

    expect(_ids(engine), <String>['a', 'c']);
    expect(engine.state.song?.id, 'c');
  });

  test('removing the last track empties the player', () async {
    await engine.playQueue(<Song>[_a], 0);

    await engine.removeFromQueue(0);

    expect(engine.state.queue, isEmpty);
    expect(engine.state.song, isNull);
  });

  test('addToQueue inserts after the current track or at the end', () async {
    await engine.playQueue(<Song>[_a, _b, _c], 0);

    await engine.addToQueue(_d, next: true);
    expect(_ids(engine), <String>['a', 'd', 'b', 'c']);
    expect(engine.state.song?.id, 'a');

    await engine.addToQueue(_d);
    expect(_ids(engine), <String>['a', 'd', 'b', 'c', 'd']);
  });

  test('addToQueue on an empty player starts playing that song', () async {
    await engine.addToQueue(_a);

    expect(_ids(engine), <String>['a']);
    expect(engine.state.playing, isTrue);
  });

  test('the queue label is kept until a new queue replaces it', () async {
    await engine.playQueue(<Song>[_a, _b], 0, label: '18 Mix');
    expect(engine.state.queueLabel, '18 Mix');

    await engine.reorderQueue(<Song>[_b, _a]);
    expect(engine.state.queueLabel, '18 Mix');

    await engine.playQueue(<Song>[_c], 0);
    expect(engine.state.queueLabel, isNull);
  });
}
