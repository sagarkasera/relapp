import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/storage_service.dart';
import '../services/supabase_service.dart';
import '../services/video_cache_service.dart';

class VideoController extends ChangeNotifier {
  VideoController()
      : _storageService = StorageService(SupabaseService.client) {
    _cacheService = VideoCacheService();
  }

  final SupabaseClient _client = SupabaseService.client;
  final StorageService _storageService;
  late final VideoCacheService _cacheService;

  // ─────────────────────────────────────────────────────────────
  // resolveUrl — cached local file ya URL
  // ReelVideoPlayer har video ke liye yeh call karta hai
  // ─────────────────────────────────────────────────────────────
  Future<String> resolveUrl(String rawUrl) async {
    return _cacheService.getPlayableUrl(rawUrl);
  }

  // ─────────────────────────────────────────────────────────────
  // prefetchAround — scroll hone par next + prev prefetch karo
  //
  // FeedView ke onPageChanged mein call karo:
  //   widget.controller.prefetchAround(newIndex, videoUrls);
  // ─────────────────────────────────────────────────────────────
  void prefetchAround(int currentIndex, List<String> videoUrls) {
    // Prefetch order: next → prev → next+1 (Instagram ki tarah)
    final targets = <int>[];
    if (currentIndex + 1 < videoUrls.length) targets.add(currentIndex + 1);
    if (currentIndex - 1 >= 0) targets.add(currentIndex - 1);
    if (currentIndex + 2 < videoUrls.length) targets.add(currentIndex + 2);

    for (final i in targets) {
      final url = videoUrls[i];
      if (url.isNotEmpty) {
        _cacheService.prefetch(url);
      }
    }
  }

  // ─────────────────────────────────────────────────────────────
  // Feed stream
  // ─────────────────────────────────────────────────────────────
  Stream<List<Map<String, dynamic>>> feedStream() {
    return _client
        .from('videos')
        .stream(primaryKey: ['id'])
        .order('created_at')
        .map((rows) => rows.reversed.toList());
  }

  // ─────────────────────────────────────────────────────────────
  // Upload
  // ─────────────────────────────────────────────────────────────
  Future<void> uploadVideo({
    required String title,
    required String caption,
    required String storagePath,
    required String storageBucket,
    required String storageObjectPath,
    required String userId,
    required String creatorName,
    required String creatorHandle,
    required String creatorAvatarUrl,
    String? music,
    List<String> hashtags = const [],
  }) async {
    await _client.from('videos').insert({
      'title': title,
      'caption': caption,
      'video_url': storagePath,
      'storage_bucket': storageBucket,
      'storage_path': storageObjectPath,
      'thumbnail_url': '',
      'music': music ?? '',
      'hashtags': hashtags,
      'user_id': userId,
      'creator_name': creatorName,
      'creator_handle': creatorHandle,
      'creator_avatar_url': creatorAvatarUrl,
    });
    notifyListeners();
  }

  Future<VideoUploadResult> uploadVideoFile({
    required String bucketName,
    required String userId,
    required String fileName,
    required List<int> bytes,
  }) async {
    return _storageService.uploadVideo(
      bucketName: bucketName,
      userId: userId,
      fileName: fileName,
      bytes: bytes,
    );
  }

  // ─────────────────────────────────────────────────────────────
  // Like / Comment / View
  // ─────────────────────────────────────────────────────────────
  Future<void> toggleLike(String videoId, String userId, bool liked) async {
    if (liked) {
      await _client
          .from('video_likes')
          .delete()
          .match({'video_id': videoId, 'user_id': userId});
    } else {
      await _client.from('video_likes').upsert({
        'video_id': videoId,
        'user_id': userId,
      });
    }
    notifyListeners();
  }

  Future<bool> isLiked(String videoId, String userId) async {
    final rows = await _client
        .from('video_likes')
        .select('video_id')
        .match({'video_id': videoId, 'user_id': userId});
    return rows.isNotEmpty;
  }

  Stream<List<Map<String, dynamic>>> commentsStream(String videoId) {
    return _client
        .from('comments')
        .stream(primaryKey: ['id'])
        .eq('video_id', videoId)
        .order('created_at')
        .map((rows) => rows.reversed.toList());
  }

  Future<void> addComment({
    required String videoId,
    required String userId,
    required String text,
  }) async {
    await _client.from('comments').insert({
      'video_id': videoId,
      'user_id': userId,
      'text': text,
    });
    notifyListeners();
  }

  Future<void> recordView(String videoId) async {
    try {
      await _client.rpc('increment_video_view_count', params: {
        'video_id': videoId,
      });
    } catch (_) {
      try {
        final rows = await _client
            .from('videos')
            .select('view_count')
            .eq('id', videoId)
            .limit(1);
        if (rows is List && rows.isNotEmpty) {
          final current = rows.first['view_count'];
          final next = current is num ? current.toInt() + 1 : 1;
          await _client
              .from('videos')
              .update({'view_count': next}).eq('id', videoId);
        }
      } catch (_) {
        // best effort only
      }
    }
  }

  // ─────────────────────────────────────────────────────────────
  // Dispose
  // ─────────────────────────────────────────────────────────────
  @override
  void dispose() {
    _cacheService.dispose();
    super.dispose();
  }
}
