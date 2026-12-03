import 'constants.dart';

/// `Selamat pagi` style greeting for the home header.
String greetingFor(DateTime now) {
  if (now.hour < 11) return 'Selamat pagi';
  if (now.hour < 15) return 'Selamat siang';
  if (now.hour < 19) return 'Selamat sore';
  return 'Selamat malam';
}

String buildLabel() => '${AppInfo.name} ${AppInfo.version} · ${AppInfo.milestone}';

/// `1.2 jt` style compact count used for plays and monthly listeners.
String compactCount(int value) {
  if (value >= 1000000) {
    final double millions = value / 1000000;
    return '${_trim(millions)} jt';
  }
  if (value >= 1000) {
    final double thousands = value / 1000;
    return '${_trim(thousands)} rb';
  }
  return '$value';
}

String _trim(double value) {
  final String text = value >= 100
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
}

/// `3:47` or `1:04:26` for a track or a whole queue.
String formatClock(Duration value) {
  final Duration safe = value.isNegative ? Duration.zero : value;
  final int hours = safe.inHours;
  final String minutes = (safe.inMinutes % 60).toString().padLeft(2, '0');
  final String seconds = (safe.inSeconds % 60).toString().padLeft(2, '0');
  if (hours > 0) return '$hours:$minutes:$seconds';
  return '${safe.inMinutes}:$seconds';
}
