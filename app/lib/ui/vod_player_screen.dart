import 'dart:async';
import 'package:flutter/material.dart';
import '../services/live_stream_tuning.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../models/vod.dart';
import '../services/channel_repo.dart';
import '../services/library.dart';
import '../services/storage.dart';
import 'player_options.dart';
import 'tv_widgets.dart';

/// Full-screen movie player with remote-friendly controls.
///   OK / Enter      play ⇄ pause (and shows the overlay)
///   ◀ ▶             skip 10 s back / forward   (hold-repeat works)
///   ▲               skip 60 s forward
///   ▼ / Menu        subtitles, audio language, sleep timer
///   ⏪ ⏩ ⏯          same, if the remote has them
///   Back            leave (position is remembered for Resume)
/// The overlay (title, progress bar, time) shows on any key and hides after
/// a few seconds. Position is saved every few seconds and on exit; finishing
/// the movie clears it so it won't offer to resume from the credits.
class VodPlayerScreen extends StatefulWidget {
  final VodItem item;
  final int startAtSeconds;

  /// For a series: every episode in order, with [item] at [index], so the next
  /// one can start by itself.
  final List<VodItem> queue;
  final int index;
  final String seriesId;
  const VodPlayerScreen({super.key, required this.item, this.startAtSeconds = 0,
      this.queue = const [], this.index = 0, this.seriesId = ''});

  /// Opens a series at [index], resuming where that episode was left.
  static Future<void> openEpisodes(BuildContext context, SeriesItem series,
      List<SeriesEpisode> episodes, int index) async {
    final queue = [
      for (final e in episodes)
        VodItem(id: 'ep_${e.id}', name: '${series.name} · S${e.season}E${e.episode}',
            group: series.name, cover: series.cover, streamUrl: e.streamUrl)
    ];
    final at = await Storage.resumePosition(queue[index].id) ?? 0;
    if (!context.mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => VodPlayerScreen(
        item: queue[index], startAtSeconds: at, queue: queue, index: index, seriesId: series.id)));
  }

  /// Plays a Continue Watching entry from where it was left.
  static Future<void> resume(BuildContext context, Saved s) async {
    if (s.kind == 'episode') {
      try {
        final x = ChannelRepo.I.xtream;
        final episodes = x == null ? <SeriesEpisode>[] : await x.seriesEpisodes(s.seriesId);
        final i = episodes.indexWhere((e) => 'ep_${e.id}' == s.id);
        if (i >= 0 && context.mounted) {
          final name = s.name.split(' · S').first;
          await openEpisodes(context,
              SeriesItem(id: s.seriesId, name: name, group: '', cover: s.cover), episodes, i);
          return;
        }
      } catch (_) {
        // Fall back to playing just this episode.
      }
    }
    final at = await Storage.resumePosition(s.id) ?? 0;
    if (!context.mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) =>
        VodPlayerScreen(item: s.toVod(), startAtSeconds: at, seriesId: s.seriesId)));
  }
  @override
  State<VodPlayerScreen> createState() => _VodPlayerScreenState();
}

class _VodPlayerScreenState extends State<VodPlayerScreen> {
  late final Player player = Player(configuration: const PlayerConfiguration(bufferSize: 48 * 1024 * 1024));
  late final VideoController controller = VideoController(player, configuration: bestVideoConfig());
  final _subs = <StreamSubscription>[];
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  bool playing = true;
  bool buffering = true;
  bool overlay = true;
  bool _seekedToStart = false;
  late VodItem item = widget.item;
  late int idx = widget.index;
  late int _startAt = widget.startAtSeconds;
  int _countdown = 0; // seconds until the next episode; 0 = not counting
  Timer? _next;
  bool get _hasNext => idx + 1 < widget.queue.length;

  Saved _saved(VodItem v) => widget.seriesId.isEmpty
      ? Saved.movie(v)
      : Saved(kind: 'episode', id: v.id, name: v.name, cover: v.cover,
          streamUrl: v.streamUrl, seriesId: widget.seriesId);
  String? error;
  Timer? _hide;
  Timer? _saveTimer;

  static final _activate = {
    LogicalKeyboardKey.select, LogicalKeyboardKey.enter, LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.gameButtonA, LogicalKeyboardKey.space, LogicalKeyboardKey.mediaPlayPause,
  };

  @override
  void initState() {
    super.initState();
    _subs.add(player.stream.error.listen((e) {
      if (mounted && !isTransientPlayerError(e)) setState(() => error = e);
    }));
    _subs.add(player.stream.position.listen((p) { if (mounted) setState(() => position = p); }));
    _subs.add(player.stream.duration.listen((d) {
      if (!mounted) return;
      setState(() => duration = d);
      // Resume once we know the media is loaded (duration known).
      if (!_seekedToStart && d > Duration.zero) {
        _seekedToStart = true;
        if (_startAt > 0) player.seek(Duration(seconds: _startAt));
      }
    }));
    _subs.add(player.stream.playing.listen((p) { if (mounted) setState(() => playing = p); }));
    _subs.add(player.stream.buffering.listen((b) { if (mounted) setState(() => buffering = b); }));
    _subs.add(player.stream.completed.listen((done) {
      if (done) _onCompleted();
    }));
    player.open(Media(item.streamUrl));
    _saveTimer = Timer.periodic(const Duration(seconds: 5), (_) => _savePosition());
    _scheduleHide();
  }

  void _savePosition() {
    if (duration == Duration.zero) return;
    final secs = position.inSeconds;
    // Don't remember the first minute (nothing to resume) or the last two
    // (effectively finished).
    if (secs > duration.inSeconds - 120) {
      Storage.clearResumePosition(item.id);
      Library.finished(_saved(item));
    } else if (secs >= 60) {
      Storage.setResumePosition(item.id, secs);
      Library.keepWatching(_saved(item));
    }
  }

  Future<void> _onCompleted() async {
    // A dropped connection can also end a stream; only count a real ending.
    if (duration == Duration.zero || position.inSeconds < duration.inSeconds - 120) return;
    final done = item;
    await Storage.clearResumePosition(done.id);
    await Library.finished(_saved(done));
    if (!mounted || !_hasNext || _countdown > 0 || item.id != done.id) return;
    await Library.keepWatching(_saved(widget.queue[idx + 1]));
    if (!mounted) return;
    setState(() => _countdown = 10);
    _next = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_countdown <= 1) {
        _playNext();
      } else {
        setState(() => _countdown--);
      }
    });
  }

  Future<void> _playNext() async {
    _next?.cancel();
    if (!_hasNext) return;
    final nextItem = widget.queue[idx + 1];
    final at = await Storage.resumePosition(nextItem.id) ?? 0;
    if (!mounted) return;
    setState(() {
      idx++;
      item = nextItem;
      _startAt = at;
      _seekedToStart = false;
      position = Duration.zero;
      duration = Duration.zero;
      _countdown = 0;
      error = null;
    });
    await player.open(Media(item.streamUrl));
    _showOverlay();
  }

  void _scheduleHide() {
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 4), () { if (mounted && playing) setState(() => overlay = false); });
  }

  void _showOverlay() {
    if (!overlay) setState(() => overlay = true);
    _scheduleHide();
  }

  void _seekBy(int seconds) {
    var target = position + Duration(seconds: seconds);
    if (target < Duration.zero) target = Duration.zero;
    if (duration > Duration.zero && target > duration) target = duration;
    player.seek(target);
    _showOverlay();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.contextMenu) {
      if (e is KeyDownEvent) showPlayerOptions(context, player);
      return KeyEventResult.handled;
    }
    if (_countdown > 0 && _activate.contains(k)) { _playNext(); return KeyEventResult.handled; }
    if (_activate.contains(k)) { player.playOrPause(); _showOverlay(); return KeyEventResult.handled; }
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.mediaRewind) { _seekBy(-10); return KeyEventResult.handled; }
    if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.mediaFastForward) { _seekBy(10); return KeyEventResult.handled; }
    if (k == LogicalKeyboardKey.arrowUp) { _seekBy(60); return KeyEventResult.handled; }
    if (k == LogicalKeyboardKey.mediaPlay) { player.play(); _showOverlay(); return KeyEventResult.handled; }
    if (k == LogicalKeyboardKey.mediaPause) { player.pause(); _showOverlay(); return KeyEventResult.handled; }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _savePosition();
    _hide?.cancel();
    _saveTimer?.cancel();
    _next?.cancel();
    for (final s in _subs) { s.cancel(); }
    // Native crash guard: on Fire OS the app segfaults (SIGSEGV on the
    // main thread, inside libmpv) if the player is freed while the hardware
    // decoder is still tearing down. Stop first, free after it settles.
    final p = player;
    p.stop().then((_) => p.dispose(), onError: (_) => p.dispose());
    super.dispose();
  }

  static String _t(Duration d) {
    final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
    final ms = '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    return h > 0 ? '$h:$ms' : ms;
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final progress = duration.inMilliseconds == 0 ? 0.0 : (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: Stack(fit: StackFit.expand, children: [
          Video(controller: controller, controls: NoVideoControls),
          if (buffering && error == null)
            const Center(child: CircularProgressIndicator()),
          if (error != null)
            Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Playback error: ${scrubSecrets(error!)}', textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.redAccent, fontSize: 18)),
            )),
          if (!playing && !buffering && error == null)
            Center(child: Icon(Icons.pause_circle_filled, size: 96, color: Colors.white.withOpacity(0.85))),
          if (_countdown > 0)
            Positioned(
              top: 32, right: 32,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(8)),
                child: Text('Next episode in $_countdown s  ·  OK to play now  ·  Back to stop',
                    style: const TextStyle(color: Colors.white, fontSize: 16)),
              ),
            ),
          if (overlay)
            Positioned(
              left: 0, right: 0, bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(32, 48, 32, 24),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black87]),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(item.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(value: progress, minHeight: 6, backgroundColor: Colors.white24, color: accent),
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    Icon(playing ? Icons.pause : Icons.play_arrow, size: 20, color: Colors.white),
                    const SizedBox(width: 8),
                    Text('${_t(position)} / ${_t(duration)}', style: const TextStyle(fontSize: 14, color: Colors.white)),
                    const Spacer(),
                    const Text('OK play/pause   ◀ ▶ 10s   ▲ +1 min   ▼ options', style: TextStyle(fontSize: 12, color: Colors.white54)),
                  ]),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}
