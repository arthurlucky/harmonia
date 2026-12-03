import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoSlidingSegmentedControl;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/audio_quality.dart';
import '../../data/repositories/settings_repository.dart';
import '../../shared/widgets/ios_widgets.dart';
import 'playback_controller.dart';
import 'playback_engine.dart';
import 'sleep_timer.dart';

/// Saves [quality] and tells the player to use it for upcoming tracks.
Future<void> setAudioQuality(WidgetRef ref, AudioQuality quality) async {
  ref.read(playbackControllerProvider.notifier).setQuality(quality);
  await ref.read(settingsRepositoryProvider).patch(<String, Object?>{
    'audioQuality': quality.name,
  });
}

/// Speed, silence skipping, sleep timer and audio quality in one sheet.
Future<void> showPlaybackOptionsSheet(BuildContext context) {
  return showHarmoniaSheet<void>(
    context,
    builder: (BuildContext context) => const _PlaybackOptionsSheet(),
  );
}

class _PlaybackOptionsSheet extends ConsumerWidget {
  const _PlaybackOptionsSheet();

  static String _formatSleep(Duration value) {
    final int minutes = value.inMinutes;
    final String seconds = (value.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PlaybackState playback = ref.watch(playbackControllerProvider);
    final SleepTimerState timer = ref.watch(sleepTimerProvider);
    final PlaybackController controller = ref.read(
      playbackControllerProvider.notifier,
    );
    final SleepTimerController sleep = ref.read(sleepTimerProvider.notifier);

    return Container(
      decoration: const BoxDecoration(
        color: kSheetBackground,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const SheetGrabber(),
              const _Label('KUALITAS AUDIO'),
              const AudioQualitySelector(),
              const SizedBox(height: 18),
              const _Label('KECEPATAN'),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: <Widget>[
                  for (final double speed
                      in const <double>[0.75, 1, 1.25, 1.5, 2])
                    ChoiceChip(
                      label: Text(speed == 1 ? 'Normal' : '${speed}x'),
                      selected: playback.speed == speed,
                      showCheckmark: false,
                      selectedColor: HarmoniaColors.accent.withValues(
                        alpha: 0.25,
                      ),
                      onSelected: (_) => controller.setSpeed(speed),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              IosGroup(
                children: <Widget>[
                  IosSwitchRow(
                    title: 'Lewati bagian senyap',
                    subtitle: 'Android · bergantung pada file',
                    value: playback.skipSilence,
                    onChanged: controller.setSkipSilence,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const _Label('TIMER TIDUR'),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: <Widget>[
                  ChoiceChip(
                    label: const Text('Mati'),
                    selected: !timer.isActive,
                    showCheckmark: false,
                    selectedColor: HarmoniaColors.accent.withValues(
                      alpha: 0.25,
                    ),
                    onSelected: (_) => sleep.cancel(),
                  ),
                  for (final int minutes in const <int>[15, 30, 45, 60])
                    ChoiceChip(
                      label: Text('$minutes mnt'),
                      selected: timer.total == Duration(minutes: minutes),
                      showCheckmark: false,
                      selectedColor: HarmoniaColors.accent.withValues(
                        alpha: 0.25,
                      ),
                      onSelected: (_) => sleep.start(Duration(minutes: minutes)),
                    ),
                ],
              ),
              if (timer.isActive) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  'Pemutaran berhenti dalam ${_formatSleep(timer.remaining)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: HarmoniaColors.accent,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 10.5,
          letterSpacing: 1.8,
          fontWeight: FontWeight.w600,
          color: HarmoniaColors.textMuted,
        ),
      ),
    );
  }
}

/// Rendah / Otomatis / Tinggi, with a one-line explanation of the choice.
class AudioQualitySelector extends ConsumerWidget {
  const AudioQualitySelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AudioQuality quality = ref.watch(
      appSettingsProvider.select(
        (AsyncValue<AppSettings> a) => a.value?.audioQuality ?? AudioQuality.auto,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: double.infinity,
          child: CupertinoSlidingSegmentedControl<AudioQuality>(
            groupValue: quality,
            backgroundColor: kSheetCard,
            thumbColor: Colors.white,
            children: <AudioQuality, Widget>{
              for (final AudioQuality q in AudioQuality.values)
                q: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    q.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: q == quality ? HarmoniaColors.ink : Colors.white,
                    ),
                  ),
                ),
            },
            onValueChanged: (AudioQuality? value) {
              if (value != null) unawaited(setAudioQuality(ref, value));
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Text(
            '${quality.description} Berlaku mulai lagu berikutnya.',
            style: const TextStyle(
              fontSize: 12,
              height: 1.35,
              color: HarmoniaColors.textMuted,
            ),
          ),
        ),
      ],
    );
  }
}
