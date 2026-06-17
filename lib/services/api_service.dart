import 'package:dio/dio.dart';

class PresignedUpload {
  const PresignedUpload({
    required this.bucket,
    required this.key,
    required this.uploadUrl,
    required this.publicUrl,
    required this.contentType,
  });

  final String bucket;
  final String key;
  final String uploadUrl;
  final String publicUrl;
  final String contentType;
}

class ApiService {
  ApiService({String? baseUrl})
      : _baseUrl = baseUrl ?? const String.fromEnvironment('API_BASE_URL'),
        _dio = Dio();

  final String _baseUrl;
  final Dio _dio;

  static bool get isConfigured => const String.fromEnvironment('API_BASE_URL').isNotEmpty;

  bool get _ready => _baseUrl.isNotEmpty;

  Future<PresignedUpload> presignVideoUpload({
    required String token,
    required String fileName,
    String contentType = 'video/mp4',
  }) async {
    if (!_ready) {
      throw StateError('API_BASE_URL is not configured');
    }

    final response = await _dio.post(
      '$_baseUrl/api/videos/presign',
      data: {
        'fileName': fileName,
        'contentType': contentType,
      },
      options: Options(
        headers: {
          'Authorization': 'Bearer $token',
        },
      ),
    );

    final data = Map<String, dynamic>.from(response.data as Map);
    return PresignedUpload(
      bucket: data['bucket'].toString(),
      key: data['key'].toString(),
      uploadUrl: data['uploadUrl'].toString(),
      publicUrl: data['publicUrl'].toString(),
      contentType: data['contentType'].toString(),
    );
  }

  Future<Map<String, dynamic>> createVideo({
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    if (!_ready) {
      throw StateError('API_BASE_URL is not configured');
    }

    final response = await _dio.post(
      '$_baseUrl/api/videos',
      data: payload,
      options: Options(
        headers: {
          'Authorization': 'Bearer $token',
        },
      ),
    );
    return Map<String, dynamic>.from(response.data as Map);
  }
}

