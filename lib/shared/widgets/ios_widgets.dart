import 'package:flutter/cupertino.dart' show CupertinoSwitch;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/ios_icons.dart';
import '../../app/motion.dart';
import '../../app/theme.dart';

/// Surface colour of grouped cards inside dark sheets.
const Color kSheetCard = Color(0xFF2E2F36);

/// Background of full dark sheets (queue, lyrics options).
const Color kSheetBackground = Color(0xFF16171C);

/// Opens a bottom sheet with Harmonia's iOS-style entrance: a long,
/// decelerating slide from the bottom edge.
Future<T?> showHarmoniaSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool useSafeArea = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: useSafeArea,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.5),
    sheetAnimationStyle: const AnimationStyle(
      duration: Duration(milliseconds: 460),
      reverseDuration: Duration(milliseconds: 300),
      curve: Motion.emphasized,
      reverseCurve: Curves.easeInCubic,
    ),
    builder: builder,
  );
}

/// The small grabber pill at the top of a sheet.
class SheetGrabber extends StatelessWidget {
  const SheetGrabber({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 40,
        height: 5,
        margin: const EdgeInsets.only(top: 10, bottom: 14),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.28),
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );
  }
}

/// A rounded card holding rows separated by hairline dividers, like an iOS
/// grouped list.
class IosGroup extends StatelessWidget {
  const IosGroup({
    required this.children,
    this.color = kSheetCard,
    this.margin = EdgeInsets.zero,
    super.key,
  });

  final List<Widget> children;
  final Color color;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: <Widget>[
          for (int i = 0; i < children.length; i++) ...<Widget>[
            if (i > 0)
              Divider(
                height: 0.5,
                thickness: 0.5,
                indent: 18,
                color: Colors.white.withValues(alpha: 0.09),
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// A row inside an [IosGroup]: title, optional subtitle, optional trailing.
class IosRow extends StatelessWidget {
  const IosRow({
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.destructive = false,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Row(
          children: <Widget>[
            if (leading != null) ...<Widget>[
              leading!,
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: destructive
                          ? const Color(0xFFFF6B6B)
                          : Colors.white,
                    ),
                  ),
                  if (subtitle != null) ...<Widget>[
                    const SizedBox(height: 3),
                    Text(
                      subtitle!,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        color: HarmoniaColors.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...<Widget>[
              const SizedBox(width: 12),
              trailing!,
            ],
          ],
        ),
      ),
    );
  }
}

/// A row with an iOS switch, as used in settings and the lyrics sheet.
class IosSwitchRow extends StatelessWidget {
  const IosSwitchRow({
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.icon,
    super.key,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return IosRow(
      title: title,
      subtitle: subtitle,
      onTap: () => onChanged(!value),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          CupertinoSwitch(
            value: value,
            onChanged: onChanged,
            activeTrackColor: Colors.white,
            inactiveTrackColor: const Color(0xFF4A4B54),
            thumbColor: value ? HarmoniaColors.ink : const Color(0xFFE2E2EA),
          ),
          if (icon != null) ...<Widget>[
            const SizedBox(width: 14),
            Icon(icon, size: 22, color: const Color(0xFFD7D7E0)),
          ],
        ],
      ),
    );
  }
}

/// A row that shows the current value on the right and opens a picker.
class IosValueRow extends StatelessWidget {
  const IosValueRow({
    required this.title,
    required this.value,
    required this.onTap,
    this.subtitle,
    this.icon,
    super.key,
  });

  final String title;
  final String? subtitle;
  final String value;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IosRow(
      title: title,
      subtitle: subtitle,
      onTap: onTap,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: HarmoniaColors.textMuted,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Icon(
            icon ?? AppIcons.chevronRight,
            size: icon == null ? 16 : 22,
            color: const Color(0xFFD7D7E0),
          ),
        ],
      ),
    );
  }
}

/// A square action tile (icon over label), as in the lyrics options sheet.
class IosTile extends StatelessWidget {
  const IosTile({
    required this.icon,
    required this.label,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        height: 92,
        decoration: BoxDecoration(
          color: kSheetCard,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(icon, size: 26, color: Colors.white),
            const SizedBox(height: 9),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

/// A header with a large title, used by pages like Pustaka and Kamu.
class LargeTitle extends StatelessWidget {
  const LargeTitle(this.title, {this.trailing, super.key});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 12, 6),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.8,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Small uppercase caption above a group of rows.
class IosSectionLabel extends StatelessWidget {
  const IosSectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(26, 22, 20, 8),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: 11.5,
          letterSpacing: 1.4,
          fontWeight: FontWeight.w700,
          color: HarmoniaColors.textMuted,
        ),
      ),
    );
  }
}

/// A full page in the iOS style: a back chevron and a large title over a
/// scrolling list.
class IosPage extends StatelessWidget {
  const IosPage({required this.title, required this.children, super.key});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 150),
          children: <Widget>[
            Align(
              alignment: Alignment.centerLeft,
              child: Pressable(
                onTap: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/');
                  }
                },
                child: const Padding(
                  padding: EdgeInsets.fromLTRB(14, 12, 24, 4),
                  child: Icon(AppIcons.back, size: 26),
                ),
              ),
            ),
            LargeTitle(title),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Asks for a short name (new playlist, rename). Returns null when cancelled.
Future<String?> showNameDialog(
  BuildContext context, {
  required String title,
  String initial = '',
  String confirmLabel = 'Simpan',
}) {
  return showDialog<String>(
    context: context,
    builder: (BuildContext context) =>
        _NameDialog(title: title, initial: initial, confirmLabel: confirmLabel),
  );
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.initial,
    required this.confirmLabel,
  });

  final String title;
  final String initial;
  final String confirmLabel;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: HarmoniaColors.surfaceHigh,
      title: Text(widget.title, style: const TextStyle(fontSize: 18)),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        decoration: const InputDecoration(hintText: 'Nama playlist'),
        onSubmitted: (String value) => Navigator.of(context).pop(value),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
