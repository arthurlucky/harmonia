import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/song.dart';
import '../../data/sources/palette_extractor.dart';

/// A full-bleed gradient tinted by the song's artwork.
///
/// The colours are detected automatically from the cover (see
/// [PaletteExtractor]); black-and-white covers get a neutral grey gradient.
/// While a new palette loads the previous gradient stays on screen and then
/// cross-fades, so skipping tracks never flashes.
class SongBackdrop extends ConsumerStatefulWidget {
  const SongBackdrop({required this.song, this.child, super.key});

  final Song? song;
  final Widget? child;

  @override
  ConsumerState<SongBackdrop> createState() => _SongBackdropState();
}

class _SongBackdropState extends ConsumerState<SongBackdrop> {
  SongGradient _last = SongGradient.fallback;

  @override
  Widget build(BuildContext context) {
    final Song? song = widget.song;
    if (song != null) {
      final SongGradient? loaded = ref
          .watch(
            songGradientProvider(
              GradientRequest(seed: song.id, url: song.thumbnailUrl),
            ),
          )
          .value;
      if (loaded != null) _last = loaded;
    }
    return AnimatedContainer(
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: _last.colors,
          stops: const <double>[0, 0.55, 1],
        ),
      ),
      child: widget.child,
    );
  }
}

/// The accent colour for the current song, falling back to the app accent.
Color songAccent(WidgetRef ref, Song? song, Color fallback) {
  if (song == null) return fallback;
  final SongGradient? gradient = ref
      .watch(
        songGradientProvider(
          GradientRequest(seed: song.id, url: song.thumbnailUrl),
        ),
      )
      .value;
  return gradient == null || gradient.neutral ? fallback : gradient.accent;
}
