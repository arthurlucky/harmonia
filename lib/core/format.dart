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
