import 'package:flutter/material.dart';

import '../../data/models/media.dart';
import '../../data/models/song.dart';
import 'media_card_tile.dart';
import 'section_header.dart';
import 'song_tile.dart';

/// Plays [songs] starting at [index].
typedef PlaySongs = void Function(List<Song> songs, int index);

/// One home-feed / search shelf: either a track list or a row of cards.
class ShelfView extends StatelessWidget {
  const ShelfView({
    required this.shelf,
    required this.onPlay,
    required this.onOpen,
    this.maxSongs = 6,
    this.gridCards = false,
    this.currentSongId,
    super.key,
  });

  final MediaShelf shelf;
  final PlaySongs onPlay;
  final ValueChanged<MediaCard> onOpen;
  final int maxSongs;

  /// Cards flow into a two-column grid instead of a horizontal carousel.
  final bool gridCards;
  final String? currentSongId;

  @override
  Widget build(BuildContext context) {
    if (shelf.isEmpty) return const SizedBox.shrink();
    final String title = shelf.title.isEmpty ? 'Untukmu' : shelf.title;

    if (shelf.songs.isNotEmpty) {
      final List<Song> songs = shelf.songs.take(maxSongs).toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SectionHeader(title: title),
          for (int i = 0; i < songs.length; i++)
            SongTile(
              song: songs[i],
              isCurrent: currentSongId == songs[i].id,
              onTap: () => onPlay(songs, i),
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SectionHeader(title: title),
        if (gridCards)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final double size = (constraints.maxWidth - 12) / 2;
                return Wrap(
                  spacing: 12,
                  runSpacing: 18,
                  children: <Widget>[
                    for (final MediaCard card in shelf.cards)
                      MediaCardTile(
                        card: card,
                        size: size,
                        onTap: () => onOpen(card),
                      ),
                  ],
                );
              },
            ),
          )
        else
          SizedBox(
            height: 212,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: shelf.cards.length,
              separatorBuilder: (BuildContext context, int index) =>
                  const SizedBox(width: 14),
              itemBuilder: (BuildContext context, int index) {
                final MediaCard card = shelf.cards[index];
                return MediaCardTile(card: card, onTap: () => onOpen(card));
              },
            ),
          ),
      ],
    );
  }
}
