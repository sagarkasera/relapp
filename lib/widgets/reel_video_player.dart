// lib/widgets/reel_video_player.dart
//
// ✅ FIX: VideoController name clash — media_kit_video ka VideoController
//         'MKVideoController' alias se import kiya, app ka apna import nahi
//         (app ka VideoController yahan zaroorat hi nahi — sirf Player pool use hota hai)

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart'
    as mk; // ✅ alias — clash khatam

// App ka VideoController yahan import NAHI karna — yahan sirf media_kit kaam karta hai
// ReelVideoPlayer.controller param sirf prefetch ke liye tha — ab hata diya (pool khud handle karta hai)

// ─────────────────────────────────────────────────────────────────────────────
// Player Pool — sirf 3 players globally (Instagram style)
// ─────────────────────────────────────────────────────────────────────────────

class _VideoPool {
  static const int _poolSize = 3;

  final List<Player> _players = List.generate(
    _poolSize,
    (_) => Player(
      configuration: const PlayerConfiguration(
        bufferSize: 32 * 1024 * 1024, // 32 MB per player
        logLevel: MPVLogLevel.warn,
      ),
    ),
  );

  // ✅ mk.VideoController — media_kit ka, app ka nahi
  late final List<mk.VideoController> _controllers;
  final List<String?> _assignedUrls = List.filled(_poolSize, null);
  bool _initialized = false;

  static final _VideoPool instance = _VideoPool._();
  _VideoPool._();

  void init() {
    if (_initialized) return;
    _initialized = true;
    _controllers = _players
        .map((p) => mk.VideoController(p))
        .toList();
  }

  int _slot(int pageIndex) => pageIndex % _poolSize;

  Player playerFor(int pageIndex) => _players[_slot(pageIndex)];
  mk.VideoController controllerFor(int pageIndex) =>
      _controllers[_slot(pageIndex)];
  String? assignedUrl(int pageIndex) => _assignedUrls[_slot(pageIndex)];
  void setUrl(int pageIndex, String url) =>
      _assignedUrls[_slot(pageIndex)] = url;

  void pauseAll() {
    for (final p in _players) {
      p.pause();
    }
  }

  void disposeAll() {
    for (final p in _players) {
      p.dispose();
    }
    _initialized = false;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ReelVideoPlayer widget
// ─────────────────────────────────────────────────────────────────────────────

class ReelVideoPlayer extends StatefulWidget {
  const ReelVideoPlayer({
    super.key,
    required this.videoUrl,
    required this.pageIndex,
    required this.isActive,
  });

  final String videoUrl;
  final int pageIndex;
  final bool isActive;

  /// Poori app se sab videos pause karo — tab switch, app background, etc.
  static void pauseAll() => _VideoPool.instance.pauseAll();

  @override
  State<ReelVideoPlayer> createState() => _ReelVideoPlayerState();
}

class _ReelVideoPlayerState extends State<ReelVideoPlayer> {
  late final Player _player;
  late final mk.VideoController _videoCtrl;
  bool _buffering = false;
  bool _loadedOnce = false;

  @override
  void initState() {
    super.initState();
    _VideoPool.instance.init();
    _player = _VideoPool.instance.playerFor(widget.pageIndex);
    _videoCtrl = _VideoPool.instance.controllerFor(widget.pageIndex);

    _player.stream.buffering.listen((v) {
      if (mounted) setState(() => _buffering = v);
    });

    _loadVideo();
  }

  @override
  void didUpdateWidget(ReelVideoPlayer old) {
    super.didUpdateWidget(old);
    if (old.videoUrl != widget.videoUrl ||
        old.pageIndex != widget.pageIndex) {
      _loadVideo();
      return;
    }
    if (old.isActive != widget.isActive) {
      widget.isActive ? _player.play() : _player.pause();
      if (!widget.isActive) _player.seek(Duration.zero);
    }
  }

  Future<void> _loadVideo() async {
    if (widget.videoUrl.isEmpty) return;
    final pool = _VideoPool.instance;
    final alreadyLoaded =
        pool.assignedUrl(widget.pageIndex) == widget.videoUrl;
    if (!alreadyLoaded) {
      pool.setUrl(widget.pageIndex, widget.videoUrl);
      await _player.open(Media(widget.videoUrl), play: false);
      await _player.setPlaylistMode(PlaylistMode.loop);
    }
    if (mounted) setState(() => _loadedOnce = true);
    widget.isActive ? await _player.play() : await _player.pause();
  }

  @override
  void dispose() {
    // Pool players dispose mat karo — reuse hote hain
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Container(color: Colors.black),

        // ✅ mk.Video — alias se, koi clash nahi
        mk.Video(
          controller: _videoCtrl,
          controls: mk.NoVideoControls,
          fit: BoxFit.cover,
        ),

        // Buffering spinner
        if (_buffering || !_loadedOnce)
          const Center(
            child: SizedBox(
              width: 36,
              height: 36,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: Colors.white,
              ),
            ),
          ),

        // Tap to pause/play
        GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () =>
              _player.state.playing ? _player.pause() : _player.play(),
        ),
      ],
    );
  }
}