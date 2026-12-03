import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/ios_icons.dart';
import '../../app/motion.dart';
import '../../app/theme.dart';
import '../../data/models/app_settings.dart';
import '../../data/repositories/settings_repository.dart';
import '../../platform/system_bridge.dart';
import '../../shared/widgets/ios_widgets.dart';

const Color _kGroup = HarmoniaColors.surfaceHigh;

/// Settings and live preview for the Dynamic Island overlay: a small music
/// pill that floats over other apps (Android "display over other apps") and
/// expands into a card with the title, current lyric line and controls.
class DynamicIslandPage extends ConsumerStatefulWidget {
  const DynamicIslandPage({super.key});

  @override
  ConsumerState<DynamicIslandPage> createState() => _DynamicIslandPageState();
}

class _DynamicIslandPageState extends ConsumerState<DynamicIslandPage>
    with WidgetsBindingObserver {
  final SystemBridge _bridge = SystemBridge.instance;
  bool _canDraw = false;
  bool _pendingEnable = false;
  bool _previewExpanded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refreshPermission());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the system "display over other apps" screen.
    if (state == AppLifecycleState.resumed) unawaited(_refreshPermission());
  }

  SettingsRepository get _repo => ref.read(settingsRepositoryProvider);

  void _patch(Map<String, Object?> changes) => unawaited(_repo.patch(changes));

  Future<void> _refreshPermission() async {
    final bool can = await _bridge.islandCanDraw();
    if (!mounted) return;
    setState(() => _canDraw = can);
    if (can && _pendingEnable) {
      _pendingEnable = false;
      _patch(<String, Object?>{'islandEnabled': true});
    }
  }

  Future<void> _setEnabled(bool enabled) async {
    if (!enabled) {
      _pendingEnable = false;
      _patch(<String, Object?>{'islandEnabled': false});
      return;
    }
    if (_canDraw || await _bridge.islandCanDraw()) {
      _patch(<String, Object?>{'islandEnabled': true});
      return;
    }
    // Ask for the permission; the switch turns on when the user returns.
    _pendingEnable = true;
    await _bridge.islandRequestPermission();
  }

  /// Applies a ready-made look in one tap.
  void _applyPreset(IslandPreset preset) {
    _patch(<String, Object?>{
      'islandPreset': preset.name,
      'islandStyle': switch (preset) {
        IslandPreset.glass => IslandStyle.floating.name,
        _ => IslandStyle.classic.name,
      },
      'islandShowLyrics': preset != IslandPreset.minimal,
    });
  }

  Future<void> _pickStyle(IslandStyle current) {
    return showHarmoniaSheet<void>(
      context,
      builder: (BuildContext context) => Container(
        decoration: const BoxDecoration(
          color: kSheetBackground,
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const SheetGrabber(),
                const Padding(
                  padding: EdgeInsets.only(bottom: 14),
                  child: Text(
                    'Gaya',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                IosGroup(
                  children: <Widget>[
                    for (final IslandStyle style in IslandStyle.values)
                      IosRow(
                        title: style.label,
                        subtitle: style == IslandStyle.classic
                            ? 'Menempel di tepi atas layar, seperti poni kamera'
                            : 'Pil terpisah dari tepi layar',
                        trailing: style == current
                            ? const Icon(AppIcons.check, size: 18)
                            : null,
                        onTap: () {
                          _patch(<String, Object?>{'islandStyle': style.name});
                          Navigator.of(context).pop();
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppSettings settings =
        ref.watch(appSettingsProvider).value ?? const AppSettings();
    final bool showLyrics =
        settings.islandShowLyrics && settings.islandPreset != IslandPreset.minimal;

    return IosPage(
      title: 'Dynamic Island',
      children: <Widget>[
        IosGroup(
          color: _kGroup,
          margin: const EdgeInsets.symmetric(horizontal: 16),
          children: <Widget>[
            IosSwitchRow(
              title: 'Aktifkan Dynamic Island',
              subtitle: _canDraw
                  ? 'Tampil di atas aplikasi lain saat musik diputar'
                  : 'Butuh izin "Tampilkan di atas aplikasi lain"',
              value: settings.islandEnabled,
              onChanged: (bool v) => unawaited(_setEnabled(v)),
            ),
            if (!_canDraw)
              IosRow(
                title: 'Beri izin',
                subtitle: 'Membuka pengaturan sistem untuk Harmonia',
                trailing: const Icon(AppIcons.chevronRight, size: 16),
                onTap: () => unawaited(_bridge.islandRequestPermission()),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: _kGroup,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  settings.islandPreset.label,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                const Text(
                  'Tampilan siap pakai diterapkan dengan sekali ketuk',
                  style: TextStyle(
                    fontSize: 13,
                    color: HarmoniaColors.textMuted,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final IslandPreset preset in IslandPreset.values)
                      ChoiceChip(
                        label: Text(preset.label),
                        selected: settings.islandPreset == preset,
                        showCheckmark: false,
                        selectedColor: Colors.white.withValues(alpha: 0.2),
                        onSelected: (_) => _applyPreset(preset),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const IosSectionLabel('Pratinjau'),
        const _Hint('Ketuk pratinjau untuk melihat kartu yang diperluas'),
        const _Caption('Di layar'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: GestureDetector(
            onTap: () => setState(() => _previewExpanded = !_previewExpanded),
            child: _PhoneTop(
              style: settings.islandStyle,
              offsetDp: settings.islandOffsetDp,
              child: _IslandSurface(
                preset: settings.islandPreset,
                style: settings.islandStyle,
                expanded: _previewExpanded,
                showLyrics: showLyrics,
                scale: settings.islandScale,
              ),
            ),
          ),
        ),
        const _Caption('Kartu diperluas'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[Color(0xFF2B3347), Color(0xFF12151D)],
              ),
            ),
            child: Center(
              child: _IslandSurface(
                preset: settings.islandPreset,
                style: IslandStyle.floating,
                expanded: true,
                showLyrics: showLyrics,
                scale: settings.islandScale,
              ),
            ),
          ),
        ),
        const IosSectionLabel('Tampilan'),
        IosGroup(
          color: _kGroup,
          margin: const EdgeInsets.symmetric(horizontal: 16),
          children: <Widget>[
            IosValueRow(
              title: 'Gaya',
              subtitle: settings.islandStyle.label,
              value: '',
              icon: AppIcons.paint,
              onTap: () => unawaited(_pickStyle(settings.islandStyle)),
            ),
            _SliderRow(
              title: 'Posisi vertikal',
              valueLabel: '${settings.islandOffsetDp} dp',
              value: settings.islandOffsetDp.toDouble(),
              min: 0,
              max: 60,
              onChanged: (double v) =>
                  _patch(<String, Object?>{'islandOffsetDp': v.round()}),
            ),
            _SliderRow(
              title: 'Ukuran',
              valueLabel: '${(settings.islandScale * 100).round()}%',
              value: settings.islandScale,
              min: 0.8,
              max: 1.3,
              onChanged: (double v) => _patch(<String, Object?>{
                'islandScale': double.parse(v.toStringAsFixed(2)),
              }),
            ),
            IosSwitchRow(
              title: 'Hanya saat di luar aplikasi',
              subtitle: 'Sembunyikan saat Harmonia sedang terbuka',
              value: settings.islandOnlyBackground,
              onChanged: (bool v) =>
                  _patch(<String, Object?>{'islandOnlyBackground': v}),
            ),
            IosSwitchRow(
              title: 'Tampilkan lirik',
              subtitle: 'Baris lirik yang sedang dinyanyikan di kartu',
              value: settings.islandShowLyrics,
              onChanged: (bool v) =>
                  _patch(<String, Object?>{'islandShowLyrics': v}),
            ),
          ],
        ),
        const _Hint(
          'Pil menampilkan sampul dan gelombang suara. Ketuk untuk membuka '
          'kartu; ketuk lagi untuk menutup. Pil hilang beberapa saat setelah '
          'musik dijeda.',
        ),
      ],
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _kGroup,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 14,
            height: 1.4,
            fontWeight: FontWeight.w700,
            color: Color(0xCCFFFFFF),
          ),
        ),
      ),
    );
  }
}

class _Caption extends StatelessWidget {
  const _Caption(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 8),
      child: Text(
        text,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.title,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String title;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 4),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                valueLabel,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: HarmoniaColors.textMuted,
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 5,
              activeTrackColor: Colors.white,
              inactiveTrackColor: Colors.white.withValues(alpha: 0.2),
              thumbColor: Colors.white,
              overlayColor: Colors.white.withValues(alpha: 0.12),
            ),
            child: Slider(
              value: value.clamp(min, max).toDouble(),
              min: min,
              max: max,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ preview

/// The top of a phone, to show where the island sits.
class _PhoneTop extends StatelessWidget {
  const _PhoneTop({
    required this.style,
    required this.offsetDp,
    required this.child,
  });

  final IslandStyle style;
  final int offsetDp;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // The preview scales the real offset down so the full range still fits.
    final double gap = style == IslandStyle.floating
        ? 8 + offsetDp * 0.5
        : offsetDp * 0.5;
    return AnimatedContainer(
      duration: Motion.medium,
      curve: Motion.standard,
      height: 190,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFF3A4660), Color(0xFF12151D)],
        ),
      ),
      child: Stack(
        children: <Widget>[
          Positioned(
            left: 30,
            right: 30,
            top: 62,
            child: Container(
              height: 1,
              color: Colors.white.withValues(alpha: 0.14),
            ),
          ),
          Align(
            alignment: Alignment.topCenter,
            child: AnimatedPadding(
              duration: Motion.medium,
              curve: Motion.standard,
              padding: EdgeInsets.only(top: gap),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

/// A look-alike of the native overlay, drawn in Flutter.
class _IslandSurface extends StatelessWidget {
  const _IslandSurface({
    required this.preset,
    required this.style,
    required this.expanded,
    required this.showLyrics,
    required this.scale,
  });

  final IslandPreset preset;
  final IslandStyle style;
  final bool expanded;
  final bool showLyrics;
  final double scale;

  BoxDecoration _decoration() {
    final BorderRadius radius = !expanded && style == IslandStyle.classic
        ? const BorderRadius.vertical(bottom: Radius.circular(22))
        : BorderRadius.circular(expanded ? 34 : 22);
    return switch (preset) {
      IslandPreset.glass => BoxDecoration(
        color: const Color(0xCC1E1E26),
        borderRadius: radius,
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
      ),
      IslandPreset.colorful => BoxDecoration(
        borderRadius: radius,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFF5B3A9E), Color(0xFF1B1030)],
        ),
      ),
      _ => BoxDecoration(color: Colors.black, borderRadius: radius),
    };
  }

  @override
  Widget build(BuildContext context) {
    final bool minimal = preset == IslandPreset.minimal;
    final double height = expanded
        ? (minimal ? 118 : (showLyrics ? 158 : 138))
        : 38;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 380),
      curve: Motion.emphasized,
      width: (expanded ? 318 : 134) * scale,
      height: height * scale,
      clipBehavior: Clip.antiAlias,
      decoration: _decoration(),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: expanded
            ? _ExpandedContent(
                key: const ValueKey<String>('expanded'),
                minimal: minimal,
                showLyrics: showLyrics,
              )
            : const _CollapsedContent(key: ValueKey<String>('collapsed')),
      ),
    );
  }
}

class _CoverArt extends StatelessWidget {
  const _CoverArt({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFFD25CF0), Color(0xFF3B82F6)],
        ),
      ),
    );
  }
}

class _CollapsedContent extends StatelessWidget {
  const _CollapsedContent({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          _CoverArt(size: 24),
          Icon(AppIcons.waveform, size: 20, color: Color(0xFFC084FC)),
        ],
      ),
    );
  }
}

class _ExpandedContent extends StatelessWidget {
  const _ExpandedContent({
    required this.minimal,
    required this.showLyrics,
    super.key,
  });

  final bool minimal;
  final bool showLyrics;

  @override
  Widget build(BuildContext context) {
    // Scrollable (but not scrolling) so the card never reports a layout
    // overflow while it is still growing or shrinking.
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const _CoverArt(size: 52),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      'Judul lagu',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Text(
                      'Artis',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF9C9CA6),
                      ),
                    ),
                    if (showLyrics)
                      const Text(
                        'oh baris lirik yang cukup panjang sampai',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                  ],
                ),
              ),
              const Icon(AppIcons.waveform, size: 20, color: Color(0xFFC084FC)),
            ],
          ),
          if (!minimal) ...<Widget>[
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                const Text(
                  '0:42',
                  style: TextStyle(fontSize: 11, color: Color(0xFFB0B0BA)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: 0.2,
                      minHeight: 4,
                      backgroundColor: Colors.white.withValues(alpha: 0.22),
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  '-2:38',
                  style: TextStyle(fontSize: 11, color: Color(0xFFB0B0BA)),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              SizedBox(width: 22),
              Icon(AppIcons.previous, size: 26),
              Icon(AppIcons.pause, size: 30),
              Icon(AppIcons.next, size: 26),
              Icon(AppIcons.lyrics, size: 22, color: Color(0xFFB0B0BA)),
            ],
          ),
        ],
        ),
      ),
    );
  }
}
