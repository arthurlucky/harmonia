import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/debug_log.dart';

/// Copies the current debug report to the clipboard and confirms it.
///
/// Kept in one place so the Now Playing error row and Settings produce exactly
/// the same text.
Future<void> copyDebugReport(
  BuildContext context, {
  String? contextLabel,
}) async {
  final String report = DebugLog.instance.buildReport(context: contextLabel);
  await Clipboard.setData(ClipboardData(text: report));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('Laporan debug disalin ke clipboard.')),
  );
}
