import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/models/song.dart';
import 'artwork.dart';

/// A track row used by the home, library and playlist screens.
class SongTile extends StatelessWidget {
  const SongTile({
    required this.song,
    this.onTap,
    this.trailing,
    this.isCurrent = false,
    super.key,
  });

  final Song song;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final Color titleColor = isCurrent ? HarmoniaColors.accent : Colors.white;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Row(
          children: <Widget>[
            Artwork(seed: song.id, imageUrl: song.thumbnailUrl, size: 52),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w500,
                      color: titleColor,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    song.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: HarmoniaColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            if (song.duration > Duration.zero) ...<Widget>[
              const SizedBox(width: 10),
              Text(
                song.durationLabel,
                style: const TextStyle(
                  fontSize: 12,
                  color: HarmoniaColors.textMuted,
                  fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
                ),
              ),
            ],
            if (trailing != null) ...<Widget>[
              const SizedBox(width: 4),
              trailing!,
            ],
          ],
        ),
      ),
    );
  }
}
