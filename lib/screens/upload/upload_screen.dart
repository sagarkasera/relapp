import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_compress/video_compress.dart';

import '../../controllers/video_controller.dart';
import '../../services/api_service.dart';
import '../../services/supabase_service.dart';

class UploadScreen extends StatefulWidget {
  const UploadScreen({
    super.key,
    this.controller,
    this.onPublished,
  });

  static const routeName = '/upload';

  final VideoController? controller;
  final VoidCallback? onPublished;

  @override
  State<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends State<UploadScreen> {
  final _title = TextEditingController();
  final _caption = TextEditingController();
  String _music = 'Original Audio';
  PlatformFile? _pickedFile;
  String? _uploadedUrl;
  String? _uploadError;
  bool _uploading = false;
  bool _compressing = false;
  double _compressProgress = 0;

  late final VideoController _controller;
  Subscription? _compressSub;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? VideoController();
    _compressSub = VideoCompress.compressProgress$.subscribe((progress) {
      if (mounted) {
        setState(() => _compressProgress = progress / 100.0);
      }
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _caption.dispose();
    _compressSub?.unsubscribe();
    VideoCompress.cancelCompression();
    if (widget.controller == null) {
      _controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pickVideo() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.video,
      allowMultiple: false,
      withData: false,
    );
    if (result != null && result.files.isNotEmpty) {
      setState(() {
        _pickedFile = result.files.first;
        _uploadedUrl = null;
        _uploadError = null;
      });
    }
  }

  Future<File> _sanitizeVideoFile(String originalPath) async {
    final tempDir = await getTemporaryDirectory();
    final dotIndex = originalPath.lastIndexOf('.');
    var ext = (dotIndex != -1 && dotIndex < originalPath.length - 1)
        ? originalPath.substring(dotIndex + 1)
        : 'mp4';
    ext = ext.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
    if (ext.isEmpty || ext.length > 5) ext = 'mp4';

    final safeName = 'pick_${DateTime.now().millisecondsSinceEpoch}.$ext';
    final newPath = '${tempDir.path}/$safeName';
    return File(originalPath).copy(newPath);
  }

  Future<Map<String, dynamic>?> _loadProfile(String userId) async {
    try {
      return await SupabaseService.client
          .from('profiles')
          .select('name,handle,avatar_url')
          .eq('id', userId)
          .maybeSingle();
    } catch (_) {
      return null;
    }
  }

  String _displayName(Map<String, dynamic>? p, String email) {
    final n = p?['name']?.toString().trim() ?? '';
    if (n.isNotEmpty) return n;
    final m = SupabaseService.client.auth.currentUser?.userMetadata?['name']
            ?.toString()
            .trim() ??
        '';
    if (m.isNotEmpty) return m;
    return email.split('@').first;
  }

  String _handle(Map<String, dynamic>? p, String email) {
    final h = p?['handle']?.toString().trim() ?? '';
    if (h.isNotEmpty) return h.startsWith('@') ? h : '@$h';
    return '@${email.split('@').first}';
  }

  String _avatar(Map<String, dynamic>? p) => p?['avatar_url']?.toString() ?? '';

  Future<void> _publish() async {
    final user = SupabaseService.client.auth.currentUser;
    if (user == null) {
      setState(() => _uploadError = 'Please sign in before uploading.');
      return;
    }
    if (_pickedFile == null || _pickedFile!.path == null) {
      setState(() => _uploadError = 'Pick a video first.');
      return;
    }

    setState(() {
      _uploading = true;
      _compressing = true;
      _compressProgress = 0;
      _uploadError = null;
      _uploadedUrl = null;
    });

    File? safeSourceFile;
    File? compressedFile;

    try {
      safeSourceFile = await _sanitizeVideoFile(_pickedFile!.path!);
      final info = await VideoCompress.compressVideo(
        safeSourceFile.path,
        quality: VideoQuality.MediumQuality,
        frameRate: 30,
        includeAudio: true,
        deleteOrigin: false,
      );

      if (info == null || info.path == null) {
        throw Exception('Video compression failed');
      }

      setState(() {
        _compressing = false;
        _compressProgress = 1.0;
      });

      compressedFile = File(info.path!);
      final bytes = await compressedFile.readAsBytes();
      final profile = await _loadProfile(user.id);
      final compressedName = (_pickedFile!.name).replaceAll(
        RegExp(r'\.(mp4|mov|avi|mkv)$', caseSensitive: false),
        '_720p.mp4',
      );

      final sessionToken = SupabaseService.client.auth.currentSession?.accessToken;
      final useAwsBackend =
          ApiService.isConfigured && sessionToken != null && sessionToken.isNotEmpty;

      if (useAwsBackend) {
        final api = ApiService();
        final presigned = await api.presignVideoUpload(
          token: sessionToken!,
          fileName: compressedName,
          contentType: 'video/mp4',
        );

        await Dio().put(
          presigned.uploadUrl,
          data: bytes,
          options: Options(headers: {'Content-Type': presigned.contentType}),
        );

        await api.createVideo(
          token: sessionToken,
          payload: {
            'title': _title.text.trim(),
            'caption': _caption.text.trim(),
            'videoUrl': presigned.publicUrl,
            'storageBucket': presigned.bucket,
            'storagePath': presigned.key,
            'thumbnailUrl': '',
            'music': _music,
            'hashtags': const ['#new', '#upload'],
            'creatorName': _displayName(profile, user.email ?? 'creator'),
            'creatorHandle': _handle(profile, user.email ?? 'creator'),
            'creatorAvatarUrl': _avatar(profile),
          },
        );

        if (!mounted) return;
        setState(() {
          _uploadedUrl = presigned.publicUrl;
          _pickedFile = null;
          _title.clear();
          _caption.clear();
          _music = 'Original Audio';
        });

        widget.onPublished?.call();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Reel published via AWS S3'),
            backgroundColor: Color(0xff1a7a4a),
          ),
        );
        return;
      }

      final upload = await _controller.uploadVideoFile(
        bucketName: 'videos',
        userId: user.id,
        fileName: compressedName,
        bytes: bytes,
      );

      await _controller.uploadVideo(
        title: _title.text.trim(),
        caption: _caption.text.trim(),
        storagePath: upload.publicUrl,
        storageBucket: 'videos',
        storageObjectPath: upload.storagePath,
        userId: user.id,
        creatorName: _displayName(profile, user.email ?? 'creator'),
        creatorHandle: _handle(profile, user.email ?? 'creator'),
        creatorAvatarUrl: _avatar(profile),
        music: _music,
      );

      if (!mounted) return;
      setState(() {
        _uploadedUrl = upload.publicUrl;
        _pickedFile = null;
        _title.clear();
        _caption.clear();
        _music = 'Original Audio';
      });

      widget.onPublished?.call();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Reel published! Compressed to 720p for smooth playback.'),
          backgroundColor: Color(0xff1a7a4a),
        ),
      );
    } catch (error) {
      final msg = _readableError(error);
      if (!mounted) return;
      setState(() => _uploadError = msg);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: Colors.redAccent),
      );
    } finally {
      try {
        if (compressedFile != null && await compressedFile.exists()) {
          await compressedFile.delete();
        }
      } catch (_) {}

      try {
        if (safeSourceFile != null && await safeSourceFile.exists()) {
          await safeSourceFile.delete();
        }
      } catch (_) {}

      if (mounted) {
        setState(() {
          _uploading = false;
          _compressing = false;
        });
      }
    }
  }

  String _readableError(Object e) {
    final t = e.toString();
    final l = t.toLowerCase();
    if (l.contains('bucket not found')) {
      return 'Storage bucket "videos" missing.';
    }
    if (l.contains('row-level security') ||
        l.contains('unauthorized') ||
        l.contains('statuscode: 403')) {
      return 'Storage or API authorization failed.';
    }
    if (e is StorageException) return e.message;
    return t.replaceFirst('Exception: ', '');
  }

  @override
  Widget build(BuildContext context) {
    final user = SupabaseService.client.auth.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Upload reel'),
        centerTitle: false,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: Text(
                user?.email ?? 'Signed in',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .7),
                  fontSize: 12,
                ),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xff25d0f0).withValues(alpha: .18),
                  const Color(0xff0b1020).withValues(alpha: .95),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withValues(alpha: .08)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Create a reel',
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 6),
                Text(
                  ApiService.isConfigured
                      ? 'Uploads can go directly to AWS S3 via backend presigned URLs.'
                      : 'Videos compressed to 720p for smooth playback.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .72),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _title,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Title',
              prefixIcon: Icon(Icons.title_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _caption,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Caption',
              alignLabelWithHint: true,
              prefixIcon: Icon(Icons.short_text),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _music,
            items: const [
              'Original Audio',
              'Monsoon Lofi - Studio Mix',
              'Kitchen Pop Beat',
              'Synth Build 88',
            ].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
            onChanged: _uploading ? null : (v) => setState(() => _music = v ?? _music),
            decoration: const InputDecoration(
              labelText: 'Background music',
              prefixIcon: Icon(Icons.music_note),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: _uploading ? null : _pickVideo,
            icon: const Icon(Icons.video_library_outlined),
            label: Text(
              _pickedFile == null ? 'Pick video from device' : 'Change selected video',
            ),
          ),
          if (_pickedFile != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .05),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white.withValues(alpha: .08)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.verified_outlined, color: Color(0xff25d0f0)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _pickedFile!.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Will be compressed to 720p before upload',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.white.withValues(alpha: .55),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_uploading) ...[
            const SizedBox(height: 16),
            _ProgressCard(compressing: _compressing, progress: _compressProgress),
          ],
          if (_uploadError != null) ...[
            const SizedBox(height: 10),
            Text(_uploadError!, style: const TextStyle(color: Colors.redAccent)),
          ],
          if (_uploadedUrl != null) ...[
            const SizedBox(height: 10),
            SelectableText(
              'Uploaded: $_uploadedUrl',
              style: TextStyle(color: Colors.white.withValues(alpha: .7), fontSize: 12),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: (user == null || _pickedFile == null || _uploading) ? null : _publish,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            ),
            child: _uploading
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      ),
                      const SizedBox(width: 12),
                      Text(_compressing ? 'Compressing...' : 'Uploading...'),
                    ],
                  )
                : const Text('Publish reel', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({
    required this.compressing,
    required this.progress,
  });

  final bool compressing;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .05),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: .08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                compressing ? Icons.compress_outlined : Icons.cloud_upload_outlined,
                size: 18,
                color: const Color(0xff25d0f0),
              ),
              const SizedBox(width: 8),
              Text(
                compressing ? 'Compressing video to 720p...' : 'Uploading to backend...',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          if (compressing) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 6,
                backgroundColor: Colors.white.withValues(alpha: .1),
                valueColor: const AlwaysStoppedAnimation(Color(0xff25d0f0)),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${(progress * 100).toStringAsFixed(0)}% complete',
              style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: .6)),
            ),
          ] else ...[
            const SizedBox(height: 10),
            const LinearProgressIndicator(
              backgroundColor: Colors.white10,
              valueColor: AlwaysStoppedAnimation(Color(0xff25d0f0)),
            ),
          ],
        ],
      ),
    );
  }
}

