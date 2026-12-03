import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoActivityIndicator;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/ios_icons.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/lyrics.dart';
import '../../data/models/song.dart';
import '../../data/repositories/lyrics_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../data/sources/lyrics_translator.dart';
import 'lyrics_options_sheet.dart';
import 'playback_controller.dart';
import 'playback_engine.dart';

/// Gaps between sung lines at least this long get a progress indicator.
const Duration _kIntervalMin = Duration(seconds: 6);

const TextStyle _kLyricStyle = TextStyle(
  fontSize: 32,
  fontWeight: FontWeight.w800,
  height: 1.14,
  letterSpacing: -0.8,
  color: Colors.white,
);

/// Synced, karaoke-style lyrics in the layout of Apple Music.
///
/// * The active line is bright; others are dimmed. Word-synced lines fill
///   word by word (partially filled words included).
/// * Lines follow the singer ("Ikuti posisi agen"): the second lead singer
///   is aligned to the right.
/// * Long instrumental breaks show a progress bar.
/// * Optional translation and romanisation sit under each line.
///
/// The playback position only arrives every few hundred milliseconds, far
/// too coarsely for word highlighting, so a [Ticker] interpolates it between
/// updates.
class LyricsView extends ConsumerStatefulWidget {
  const LyricsView({required this.song, required this.playback, super.key});

  final Song song;
  final PlaybackState playback;

  @override
  ConsumerState<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends ConsumerState<LyricsView>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<Duration> _clock = ValueNotifier<Duration>(Duration.zero);
  final ScrollController _scroll = ScrollController();
  final Map<int, GlobalKey> _keys = <int, GlobalKey>{};

  Duration _anchor = Duration.zero;
  DateTime _anchorAt = DateTime.now();
  bool _playing = false;
  double _speed = 1;

  Lyrics? _lyrics;
  int _offsetMs = 0;
  int _active = -1;
  bool _needsInitialJump = false;
  bool _userScrolling = false;
  DateTime _resumeAutoScrollAt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    _syncAnchor();
    _clock.value = _anchor;
    _clock.addListener(_onClock);
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void didUpdateWidget(LyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.song.id != widget.song.id) {
      _keys.clear();
      _active = -1;
      _lyrics = null;
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
    final PlaybackState before = oldWidget.playback;
    final PlaybackState after = widget.playback;
    // Re-anchoring on unrelated rebuilds would make the lyrics jitter back
    // to a stale position, so only do it when playback really changed.
    if (before.position != after.position ||
        before.playing != after.playing ||
        before.speed != after.speed ||
        before.phase != after.phase ||
        oldWidget.song.id != widget.song.id) {
      _syncAnchor();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock
      ..removeListener(_onClock)
      ..dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _syncAnchor() {
    final PlaybackState p = widget.playback;
    _anchor = p.position;
    _anchorAt = DateTime.now();
    _playing = p.playing && !p.isLoading;
    _speed = p.speed;
  }

  void _onTick(Duration elapsed) {
    Duration now = _anchor;
    if (_playing) {
      final int micros = DateTime.now().difference(_anchorAt).inMicroseconds;
      now = _anchor + Duration(microseconds: (micros * _speed).round());
    }
    final Duration max = widget.playback.duration;
    if (max > Duration.zero && now > max) now = max;
    if (now != _clock.value) _clock.value = now;
  }

  void _onClock() {
    final Lyrics? lyrics = _lyrics;
    if (lyrics == null || !lyrics.isSynced) return;
    final int index = lyrics.indexAt(
      _clock.value + Duration(milliseconds: _offsetMs),
    );
    if (index == _active) return;
    setState(() => _active = index);
    _scheduleScroll();
  }

  void _scheduleScroll() {
    final bool jump = _needsInitialJump;
    _needsInitialJump = false;
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      if (!mounted || !_scroll.hasClients) return;
      if (!jump && DateTime.now().isBefore(_resumeAutoScrollAt)) return;
      final BuildContext? target =
          _keys[_active < 0 ? 0 : _active]?.currentContext;
      if (target == null) return;
      unawaited(
        Scrollable.ensureVisible(
          target,
          alignment: 0.25,
          duration: jump ? Duration.zero : const Duration(milliseconds: 560),
          curve: Curves.easeOutCubic,
        ),
      );
    });
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      _userScrolling = true;
    } else if (notification is ScrollEndNotification && _userScrolling) {
      _userScrolling = false;
      // Let the user read around before the view snaps back to the singer.
      _resumeAutoScrollAt = DateTime.now().add(const Duration(seconds: 3));
    }
    return false;
  }

  void _seekTo(LyricLine line) {
    _resumeAutoScrollAt = DateTime.fromMillisecondsSinceEpoch(0);
    final Duration target = line.start - Duration(milliseconds: _offsetMs);
    ref
        .read(playbackControllerProvider.notifier)
        .seek(target < Duration.zero ? Duration.zero : target);
  }

  @override
  Widget build(BuildContext context) {
    final AppSettings settings =
        ref.watch(appSettingsProvider).value ?? const AppSettings();
    _offsetMs = settings.lyricsOffsetMs;

    final AsyncValue<Lyrics?> async = ref.watch(
      lyricsProvider(widget.song),
    );

    return async.when(
      loading: () => const _Status(
        leading: CupertinoActivityIndicator(radius: 12, color: Colors.white70),
        title: 'Memuat lirik…',
      ),
      error: (Object error, StackTrace stackTrace) =>
          _NoLyrics(song: widget.song, failed: true),
      data: (Lyrics? lyrics) {
        if (lyrics == null || lyrics.isEmpty) {
          return _NoLyrics(song: widget.song);
        }
        if (!lyrics.isSynced) return _PlainLyrics(lyrics: lyrics);
        return _buildSynced(context, lyrics, settings);
      },
    );
  }

  Widget _buildSynced(
    BuildContext context,
    Lyrics lyrics,
    AppSettings settings,
  ) {
    if (!identical(_lyrics, lyrics)) {
      _lyrics = lyrics;
      _keys.clear();
      _active = lyrics.indexAt(
        _clock.value + Duration(milliseconds: _offsetMs),
      );
      _needsInitialJump = true;
      _scheduleScroll();
    }

    final bool wantsExtras = settings.lyricsTranslate || settings.lyricsRomanize;
    final LyricsExtras extras = wantsExtras
        ? ref
                  .watch(
                    lyricsExtrasProvider(
                      LyricsExtrasRequest(
                        song: widget.song,
                        translate: settings.lyricsTranslate,
                        romanize: settings.lyricsRomanize,
                        target: settings.translateTarget,
                      ),
                    ),
                  )
                  .value ??
              LyricsExtras.empty
        : LyricsExtras.empty;

    final List<LyricLine> lines = lyrics.lines;
    final bool showInterval = settings.lyricsShowInterval;
    final Duration offset = Duration(milliseconds: _offsetMs);
    final double top = MediaQuery.paddingOf(context).top + 28;
    final double bottom = MediaQuery.sizeOf(context).height * 0.45;

    final List<Widget> children = <Widget>[];
    if (showInterval && lines.first.start >= _kIntervalMin) {
      children.add(
        _Interval(
          from: Duration.zero,
          to: lines.first.start,
          armed: _active < 0,
          alignEnd: false,
          clock: _clock,
          offset: offset,
        ),
      );
    }
    for (int i = 0; i < lines.length; i++) {
      final LyricLine line = lines[i];
      final bool alignEnd = settings.lyricsFollowAgent && line.isSecondaryAgent;
      children.add(
        KeyedSubtree(
          key: _keys.putIfAbsent(i, () => GlobalKey()),
          child: _LineTile(
            line: line,
            active: i == _active,
            alignEnd: alignEnd,
            clock: _clock,
            offset: offset,
            translation: extras.translationAt(i),
            romanization: extras.romanizationAt(i),
            onTap: () => _seekTo(line),
          ),
        ),
      );
      if (showInterval && i + 1 < lines.length) {
        final Duration gapStart = line.sungEnd;
        if (lines[i + 1].start - gapStart >= _kIntervalMin) {
          children.add(
            _Interval(
              from: gapStart,
              to: lines[i + 1].start,
              armed: i == _active,
              alignEnd: alignEnd,
              clock: _clock,
              offset: offset,
            ),
          );
        }
      }
    }
    children.add(_SourceFooter(lyrics: lyrics));

    return NotificationListener<ScrollNotification>(
      onNotification: _onScrollNotification,
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (Rect rect) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Color(0x00000000),
            Color(0xFF000000),
            Color(0xFF000000),
            Color(0x00000000),
          ],
          stops: <double>[0, 0.12, 0.86, 1],
        ).createShader(rect),
        child: SingleChildScrollView(
          controller: _scroll,
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.fromLTRB(26, top, 26, bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------------- lines

class _LineTile extends StatelessWidget {
  const _LineTile({
    required this.line,
    required this.active,
    required this.alignEnd,
    required this.clock,
    required this.offset,
    required this.onTap,
    this.translation,
    this.romanization,
  });

  final LyricLine line;
  final bool active;
  final bool alignEnd;
  final ValueNotifier<Duration> clock;
  final Duration offset;
  final VoidCallback onTap;
  final String? translation;
  final String? romanization;

  @override
  Widget build(BuildContext context) {
    final Alignment alignment = alignEnd
        ? Alignment.centerRight
        : Alignment.centerLeft;
    final CrossAxisAlignment cross = alignEnd
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start;
    final TextAlign textAlign = alignEnd ? TextAlign.right : TextAlign.left;

    final Widget main = active && line.isWordSynced
        ? _KaraokeText(
            line: line,
            clock: clock,
            offset: offset,
            alignEnd: alignEnd,
          )
        : Text(line.text, textAlign: textAlign, style: _kLyricStyle);

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: onTap,
      child: AnimatedOpacity(
        opacity: active ? 1 : 0.4,
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOut,
        child: AnimatedScale(
          scale: active ? 1 : 0.94,
          alignment: alignment,
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: FractionallySizedBox(
              widthFactor: alignEnd ? 0.88 : 1,
              alignment: alignment,
              child: Column(
                crossAxisAlignment: cross,
                children: <Widget>[
                  if (romanization != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text(
                        romanization!,
                        textAlign: textAlign,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: Color(0x99FFFFFF),
                        ),
                      ),
                    ),
                  main,
                  if (translation != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        translation!,
                        textAlign: textAlign,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: Color(0xB3FFFFFF),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One whole word (its syllables merged) with the time it is sung.
class _WordGroup {
  const _WordGroup(this.text, this.start, this.end);

  final String text;
  final Duration start;
  final Duration end;

  double progressAt(Duration t) {
    if (t <= start) return 0;
    if (t >= end) return 1;
    final int span = end.inMicroseconds - start.inMicroseconds;
    if (span <= 0) return 1;
    return (t.inMicroseconds - start.inMicroseconds) / span;
  }
}

/// Merges syllables into whole words so a line never wraps mid-word.
List<_WordGroup> _groupWords(LyricLine line) {
  final List<_WordGroup> groups = <_WordGroup>[];
  final StringBuffer text = StringBuffer();
  Duration? start;
  for (int i = 0; i < line.words.length; i++) {
    final LyricWord word = line.words[i];
    start ??= word.start;
    text.write(word.text);
    final bool last = i == line.words.length - 1;
    final bool endsWord =
        last ||
        word.text.endsWith(' ') ||
        line.words[i + 1].text.startsWith(' ');
    if (endsWord) {
      groups.add(_WordGroup(text.toString(), start, word.end));
      text.clear();
      start = null;
    }
  }
  return groups;
}

class _KaraokeText extends StatefulWidget {
  const _KaraokeText({
    required this.line,
    required this.clock,
    required this.offset,
    required this.alignEnd,
  });

  final LyricLine line;
  final ValueNotifier<Duration> clock;
  final Duration offset;
  final bool alignEnd;

  @override
  State<_KaraokeText> createState() => _KaraokeTextState();
}

class _KaraokeTextState extends State<_KaraokeText> {
  late List<_WordGroup> _groups = _groupWords(widget.line);

  @override
  void didUpdateWidget(_KaraokeText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.line, widget.line)) {
      _groups = _groupWords(widget.line);
    }
  }

  static const Color _dim = Color(0x73FFFFFF);

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Duration>(
      valueListenable: widget.clock,
      builder: (BuildContext context, Duration position, Widget? child) {
        final Duration t = position + widget.offset;
        return Wrap(
          alignment: widget.alignEnd ? WrapAlignment.end : WrapAlignment.start,
          children: <Widget>[
            for (final _WordGroup group in _groups) _word(group, t),
          ],
        );
      },
    );
  }

  Widget _word(_WordGroup group, Duration t) {
    final double p = group.progressAt(t);
    if (p >= 1) return Text(group.text, style: _kLyricStyle);
    if (p <= 0) {
      return Text(group.text, style: _kLyricStyle.copyWith(color: _dim));
    }
    final double edge = (p + 0.18).clamp(0.0, 1.0).toDouble();
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (Rect rect) => LinearGradient(
        colors: const <Color>[Colors.white, Colors.white, _dim, _dim],
        stops: <double>[0, p, edge, 1],
      ).createShader(rect),
      child: Text(group.text, style: _kLyricStyle),
    );
  }
}

// ----------------------------------------------------------------- interval

class _Interval extends StatelessWidget {
  const _Interval({
    required this.from,
    required this.to,
    required this.armed,
    required this.alignEnd,
    required this.clock,
    required this.offset,
  });

  final Duration from;
  final Duration to;
  final bool armed;
  final bool alignEnd;
  final ValueNotifier<Duration> clock;
  final Duration offset;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Duration>(
      valueListenable: clock,
      builder: (BuildContext context, Duration position, Widget? child) {
        final int total = to.inMicroseconds - from.inMicroseconds;
        final double p = total <= 0
            ? 0
            : ((position + offset).inMicroseconds - from.inMicroseconds) /
                  total;
        final bool show = armed && p >= 0 && p <= 1;
        return AnimatedSize(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: SizedBox(
            height: show ? 38 : 0,
            child: show
                ? Align(
                    alignment: alignEnd
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: _IntervalBar(progress: p.clamp(0.0, 1.0).toDouble()),
                  )
                : null,
          ),
        );
      },
    );
  }
}

class _IntervalBar extends StatelessWidget {
  const _IntervalBar({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 132,
      height: 7,
      decoration: BoxDecoration(
        color: const Color(0x33FFFFFF),
        borderRadius: BorderRadius.circular(4),
      ),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: progress,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ other states

class _SourceFooter extends StatelessWidget {
  const _SourceFooter({required this.lyrics});

  final Lyrics lyrics;

  @override
  Widget build(BuildContext context) {
    final String source = switch (lyrics.source) {
      LyricsSource.lyricsPlus => 'BiniLyrics',
      LyricsSource.lrcLib => 'LRCLIB',
      LyricsSource.custom => 'Lirik kustom',
    };
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Text(
        'Sumber lirik: $source',
        style: const TextStyle(fontSize: 12.5, color: Color(0x73FFFFFF)),
      ),
    );
  }
}

class _PlainLyrics extends StatelessWidget {
  const _PlainLyrics({required this.lyrics});

  final Lyrics lyrics;

  @override
  Widget build(BuildContext context) {
    final double top = MediaQuery.paddingOf(context).top + 28;
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(26, top, 26, 80),
      children: <Widget>[
        const Padding(
          padding: EdgeInsets.only(bottom: 14),
          child: Text(
            'Lirik ini belum bertanda waktu.',
            style: TextStyle(fontSize: 13, color: Color(0x99FFFFFF)),
          ),
        ),
        for (final LyricLine line in lyrics.lines)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Text(
              line.text,
              style: _kLyricStyle.copyWith(fontSize: 24, height: 1.2),
            ),
          ),
        _SourceFooter(lyrics: lyrics),
      ],
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.leading, required this.title, this.actions});

  final Widget leading;
  final String title;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            leading,
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Color(0xCCFFFFFF),
              ),
            ),
            if (actions != null) ...<Widget>[
              const SizedBox(height: 18),
              Wrap(spacing: 10, runSpacing: 10, children: actions!),
            ],
          ],
        ),
      ),
    );
  }
}

class _NoLyrics extends ConsumerWidget {
  const _NoLyrics({required this.song, this.failed = false});

  final Song song;
  final bool failed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _Status(
      title: failed
          ? 'Lirik tidak dapat dimuat'
          : 'Lirik belum tersedia untuk lagu ini',
      leading: const Icon(
        AppIcons.lyrics,
        size: 40,
        color: Color(0x99FFFFFF),
      ),
      actions: <Widget>[
        _PillButton(
          label: 'Cari lirik',
          icon: AppIcons.search,
          onTap: () => unawaited(showLyricsSearch(context, ref, song)),
        ),
        _PillButton(
          label: 'Tulis sendiri',
          icon: AppIcons.edit,
          onTap: () => unawaited(showLyricsEditor(context, ref, song, null)),
        ),
        if (failed)
          _PillButton(
            label: 'Coba lagi',
            icon: AppIcons.refresh,
            onTap: () => ref.invalidate(lyricsProvider(song)),
          ),
      ],
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0x26FFFFFF),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 16, color: Colors.white),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
