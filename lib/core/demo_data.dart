import 'package:flutter/material.dart';

import '../data/models/song.dart';
import 'constants.dart';

/// Tracks used to exercise the shell while the real catalogue (M2) is missing.
const List<Song> demoSongs = <Song>[
  Song(
    id: 'demo-golden-hour',
    title: 'Golden Hour',
    artist: 'Harmonia Demo',
    album: 'Shell Sessions',
    duration: Duration(minutes: 3, seconds: 24),
  ),
  Song(
    id: 'demo-midnight-drive',
    title: 'Midnight Drive',
    artist: 'Harmonia Demo',
    album: 'Shell Sessions',
    duration: Duration(minutes: 4, seconds: 2),
  ),
  Song(
    id: 'demo-paper-lanterns',
    title: 'Paper Lanterns',
    artist: 'Harmonia Demo',
    album: 'Shell Sessions',
    duration: Duration(minutes: 2, seconds: 51),
  ),
];

String greetingFor(DateTime now) {
  if (now.hour < 11) return 'Selamat pagi';
  if (now.hour < 15) return 'Selamat siang';
  if (now.hour < 19) return 'Selamat sore';
  return 'Selamat malam';
}

String buildLabel() => '${AppInfo.name} ${AppInfo.version} · ${AppInfo.milestone}';
