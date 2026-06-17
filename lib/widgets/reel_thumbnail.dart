// lib/widgets/reel_thumbnail.dart
//
// ✅ NAYA WIDGET — grid/profile screens ke liye.
//
// PROBLEM: ReelVideoPlayer ek 3-player POOL use karta hai (_VideoPool,
// poolSize = 3, slot = pageIndex % 3). Yeh sirf PageView feed ke liye
// sahi hai (current + next + prev = 3). Grid mein jab 9-15 videos ek
// saath render hote hain, to har 3rd item same slot/player/controller
// share karta hai — isliye groups mein "same video repeat" dikhta tha.
//
// FIX: Grid ke liye hum video player hi nahi use karte. Iske jagah
// `video_thumbnail` package se video ka pehla frame ek baar nikalkar
// JPEG image ke roop mein dikhate hain (Instagram bhi reels grid mein
// yahi karta hai — static thumbnail, video sirf tap karne par play hota
// hai). Har tile apna independent thumbnail load karta hai, koi shared
// pool/state nahi — isliye duplicate/overlap issue nahi aata.
//
// ⚠️ pubspec.yaml mein dependency add karo (agar already nahi hai):
//   dependencies:
//     video_thumbnail: ^0.5.3
// Phir: flutter pub get

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:video_thumbnail/video_thumbnail.dart';

/// Simple in-memory cache so the same video's thumbnail isn't
/// regenerated every time the grid rebuilds / scrolls.
class _ThumbnailCache {
  static final Map<String, Uint8List?> _cache = {};
  static final Map<String, Future<Uint8List?>> _inFlight = {};

  static Future<Uint8List?> get(String videoUrl) {
    if (_cache.containsKey(videoUrl)) {
      return Future.value(_cache[videoUrl]);
    }
    return _inFlight.putIfAbsent(videoUrl, () async {
      Uint8List? bytes;
      try {
        bytes = await VideoThumbnail.thumbnailData(
          video: videoUrl,
          imageFormat: ImageFormat.JPEG,
          maxWidth: 256,
          quality: 60,
        );
      } catch (_) {
        bytes = null;
      }
      _cache[videoUrl] = bytes;
      _inFlight.remove(videoUrl);
      return bytes;
    });
  }
}

class ReelThumbnail extends StatefulWidget {
  const ReelThumbnail({
    super.key,
    required this.videoUrl,
  });

  final String videoUrl;

  @override
  State<ReelThumbnail> createState() => _ReelThumbnailState();
}

class _ReelThumbnailState extends State<ReelThumbnail> {
  Uint8List? _bytes;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ReelThumbnail old) {
    super.didUpdateWidget(old);
    if (old.videoUrl != widget.videoUrl) {
      _bytes = null;
      _loading = true;
      _failed = false;
      _load();
    }
  }

  Future<void> _load() async {
    if (widget.videoUrl.isEmpty) {
      setState(() {
        _loading = false;
        _failed = true;
      });
      return;
    }
    final bytes = await _ThumbnailCache.get(widget.videoUrl);
    if (!mounted) return;
    setState(() {
      _bytes = bytes;
      _loading = false;
      _failed = bytes == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Container(
        color: const Color(0xFFEFEFEF),
        child: const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    if (_failed || _bytes == null) {
      return Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF19253f), Color(0xFF0d5f73)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
      );
    }

    return Image.memory(
      _bytes!,
      fit: BoxFit.cover,
      gaplessPlayback: true,
    );
  }
}
