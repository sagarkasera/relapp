import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

class VideoUploadResult {
  const VideoUploadResult({
    required this.publicUrl,
    required this.storagePath,
  });

  final String publicUrl;
  final String storagePath;
}

class StorageService {
  StorageService(this._client);

  final SupabaseClient _client;

  Future<VideoUploadResult> uploadVideo({
    required String bucketName,
    required String userId,
    required String fileName,
    required List<int> bytes,
  }) async {
    final safeFileName = _sanitizeFileName(fileName);
    final storagePath = '$userId/${DateTime.now().millisecondsSinceEpoch}_$safeFileName';
    final contentType = _guessContentType(safeFileName);

    await _client.storage.from(bucketName).uploadBinary(
      storagePath,
      Uint8List.fromList(bytes),
      fileOptions: FileOptions(
        upsert: true,
        contentType: contentType,
      ),
    );

    return VideoUploadResult(
      publicUrl: _client.storage.from(bucketName).getPublicUrl(storagePath),
      storagePath: storagePath,
    );
  }

  String _sanitizeFileName(String fileName) {
    final trimmed = fileName.trim().replaceAll(RegExp(r'\s+'), '_');
    return trimmed.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  }

  String _guessContentType(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.mov')) return 'video/quicktime';
    if (lower.endsWith('.webm')) return 'video/webm';
    if (lower.endsWith('.mkv')) return 'video/x-matroska';
    if (lower.endsWith('.m4v')) return 'video/x-m4v';
    return 'video/mp4';
  }
}
