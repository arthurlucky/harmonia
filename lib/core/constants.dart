/// Build-time constants for Harmonia.
///
/// Kept as plain constants so the UI can show version info without pulling in
/// `package_info_plus`.
library;

abstract final class AppInfo {
  static const String name = 'Harmonia';
  static const String tagline = 'music, uninterrupted';
  static const String version = '0.8.3';
  static const String milestone = 'M8.3';
  static const String repository = 'https://github.com/arthurlucky/harmonia';
}
