import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import '../services/sleep_timer.dart';

/// Menu shown over a player: audio language, subtitles and sleep timer.
Future<void> showPlayerOptions(BuildContext context, Player player) {
  String label(String id, String? title, String? language) {
    if (id == 'no') return 'Off';
    if (id == 'auto') return 'Automatic';
    final parts = [if (title != null) title, if (language != null) language.toUpperCase()];
    return parts.isEmpty ? 'Track $id' : parts.join(' · ');
  }

  return showDialog<void>(
    context: context,
    builder: (ctx) {
      final tracks = player.state.tracks;
      final current = player.state.track;
      Widget heading(String t) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Text(t, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white70)),
          );
      Widget option(String text, bool on, VoidCallback pick, {bool autofocus = false}) => ListTile(
            autofocus: autofocus,
            dense: true,
            title: Text(text),
            trailing: on ? const Icon(Icons.check) : null,
            onTap: () {
              pick();
              Navigator.pop(ctx);
            },
          );
      final left = SleepTimer.minutesLeft;
      return Dialog(
        child: SizedBox(
          width: 420,
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(vertical: 8), children: [
            heading('Subtitles'),
            for (var i = 0; i < tracks.subtitle.length; i++)
              option(label(tracks.subtitle[i].id, tracks.subtitle[i].title, tracks.subtitle[i].language),
                  tracks.subtitle[i].id == current.subtitle.id,
                  () => player.setSubtitleTrack(tracks.subtitle[i]), autofocus: i == 0),
            heading('Audio language'),
            for (final t in tracks.audio)
              option(label(t.id, t.title, t.language), t.id == current.audio.id, () => player.setAudioTrack(t)),
            heading(left > 0 ? 'Sleep timer ($left min left)' : 'Sleep timer'),
            for (final m in const [0, 30, 60, 90])
              option(m == 0 ? 'Off' : '$m minutes', m == 0 && left == 0, () => SleepTimer.set(m)),
          ]),
        ),
      );
    },
  );
}
