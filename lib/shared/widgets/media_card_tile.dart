import 'package:flutter/material.dart';

import '../../app/ios_icons.dart';
import '../../app/theme.dart';
import '../../data/models/media.dart';
import 'artwork.dart';

/// A square album / artist / playlist tile used in shelves and grids.
class MediaCardTile extends StatelessWidget {
  const MediaCardTile({
    required this.card,
    this.size = 148,
    this.onTap,
    super.key,
  });

  final MediaCard card;
  final double size;
  final VoidCallback? onTap;

  IconData get _icon {
    switch (card.kind) {
      case MediaKind.artist:
        return AppIcons.person;
      case MediaKind.playlist:
        return AppIcons.library;
      case MediaKind.album:
      case MediaKind.song:
      case MediaKind.unknown:
        return AppIcons.album;
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Artwork(
              seed: card.id,
              imageUrl: card.imageUrl,
              size: size,
              radius: card.kind == MediaKind.artist ? size / 2 : 12,
              icon: _icon,
            ),
            const SizedBox(height: 8),
            Text(
              card.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                height: 1.25,
              ),
            ),
            if (card.subtitle != null && card.subtitle!.isNotEmpty) ...<Widget>[
              const SizedBox(height: 3),
              Text(
                card.subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: HarmoniaColors.textMuted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
