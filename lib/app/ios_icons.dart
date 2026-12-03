import 'package:flutter/cupertino.dart';

/// One place that maps Harmonia's UI vocabulary to iOS-style (SF-like) icons.
///
/// Screens never reference `Icons.*` directly, so the whole app can be
/// re-skinned from here.
abstract final class AppIcons {
  // Navigation
  static const IconData home = CupertinoIcons.house;
  static const IconData homeFill = CupertinoIcons.house_fill;
  static const IconData search = CupertinoIcons.search;
  static const IconData library = CupertinoIcons.music_note_list;
  static const IconData libraryFill = CupertinoIcons.music_albums_fill;
  static const IconData you = CupertinoIcons.person_crop_circle;
  static const IconData youFill = CupertinoIcons.person_crop_circle_fill;
  static const IconData back = CupertinoIcons.chevron_back;
  static const IconData chevronRight = CupertinoIcons.chevron_right;
  static const IconData chevronDown = CupertinoIcons.chevron_down;

  // Transport
  static const IconData play = CupertinoIcons.play_fill;
  static const IconData pause = CupertinoIcons.pause_fill;
  static const IconData previous = CupertinoIcons.backward_fill;
  static const IconData next = CupertinoIcons.forward_fill;
  static const IconData shuffle = CupertinoIcons.shuffle;
  static const IconData repeat = CupertinoIcons.repeat;
  static const IconData repeatOne = CupertinoIcons.repeat_1;
  static const IconData playCircle = CupertinoIcons.play_circle_fill;

  // Player chrome
  static const IconData heart = CupertinoIcons.heart;
  static const IconData heartFill = CupertinoIcons.heart_fill;
  static const IconData lyrics = CupertinoIcons.quote_bubble;
  static const IconData lyricsFill = CupertinoIcons.quote_bubble_fill;
  static const IconData queue = CupertinoIcons.list_bullet;
  static const IconData share = CupertinoIcons.square_arrow_up;
  static const IconData sleep = CupertinoIcons.moon;
  static const IconData sleepFill = CupertinoIcons.moon_fill;
  static const IconData more = CupertinoIcons.ellipsis;
  static const IconData moreVertical = CupertinoIcons.ellipsis_vertical;
  static const IconData expand = CupertinoIcons.arrow_up_left_arrow_down_right;
  static const IconData collapse =
      CupertinoIcons.arrow_down_right_arrow_up_left;
  static const IconData volumeLow = CupertinoIcons.volume_down;
  static const IconData volumeHigh = CupertinoIcons.volume_up;
  static const IconData volumeOff = CupertinoIcons.volume_off;
  static const IconData output = CupertinoIcons.bluetooth;
  static const IconData tune = CupertinoIcons.slider_horizontal_3;
  static const IconData dragHandle = CupertinoIcons.line_horizontal_3;
  static const IconData sort = CupertinoIcons.arrow_up_arrow_down;
  static const IconData lock = CupertinoIcons.lock_fill;
  static const IconData unlock = CupertinoIcons.lock_open;
  static const IconData history = CupertinoIcons.clock;
  static const IconData timer = CupertinoIcons.timer;
  static const IconData speed = CupertinoIcons.speedometer;

  // Library / content
  static const IconData note = CupertinoIcons.music_note;
  static const IconData notes = CupertinoIcons.music_note_2;
  static const IconData album = CupertinoIcons.music_albums_fill;
  static const IconData person = CupertinoIcons.person_fill;
  static const IconData playlistAdd = CupertinoIcons.text_badge_plus;
  static const IconData add = CupertinoIcons.plus;
  static const IconData addCircle = CupertinoIcons.plus_circle;
  static const IconData trash = CupertinoIcons.trash;
  static const IconData close = CupertinoIcons.xmark;
  static const IconData closeCircle = CupertinoIcons.xmark_circle_fill;
  static const IconData refresh = CupertinoIcons.arrow_clockwise;
  static const IconData copy = CupertinoIcons.doc_on_doc;
  static const IconData edit = CupertinoIcons.square_pencil;
  static const IconData translate = CupertinoIcons.textformat_alt;
  static const IconData globe = CupertinoIcons.globe;
  static const IconData check = CupertinoIcons.checkmark;
  static const IconData waveform = CupertinoIcons.waveform;
  static const IconData sparkles = CupertinoIcons.sparkles;
  static const IconData paint = CupertinoIcons.paintbrush;
  static const IconData settings = CupertinoIcons.gear;
  static const IconData download = CupertinoIcons.tray_arrow_down;
  static const IconData upload = CupertinoIcons.tray_arrow_up;
  static const IconData fileText = CupertinoIcons.doc_text;

  // States
  static const IconData offline = CupertinoIcons.wifi_slash;
  static const IconData error = CupertinoIcons.exclamationmark_circle;
  static const IconData searchOff = CupertinoIcons.search;
}
