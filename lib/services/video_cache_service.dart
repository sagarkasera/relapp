import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

// ═════════════════════════════════════════════════════════════════════════════
// VideoCacheService — Instagram-style
//
// Instagram ka exact flow:
//   1. Public URL milti hai → seedha play shuru (koi signing nahi)
//   2. Parallel mein file disk pe download hoti hai
//   3. Agle video ki file background mein prefetch hoti hai
//   4. Jab file ready ho → player woh local file use kare
//
// Is implementation mein:
//   • getPlayableUrl() → instant return (URL ya cached file)
//   • prefetch()       → next/prev video background mein download
//   • Disk cache 300MB, 7 din
// ═════════════════════════════════════════════════════════════════════════════

class VideoCacheService {
  static const int _maxCacheBytes = 300 * 1024 * 1024; // 300 MB
  static const Duration _maxCacheAge = Duration(days: 7);
  static const Duration _connectTimeout = Duration(seconds: 8);
  static const Duration _receiveTimeout = Duration(seconds: 90);

  Directory? _cacheDir;
  final Completer<void> _ready = Completer();

  // url → local file path  (in-memory index — disk hit avoid)
  final Map<String, String> _memIndex = {};

  // url → ongoing download future  (duplicate download block)
  final Map<String, Future<String?>> _inflight = {};

  final Dio _dio = Dio(BaseOptions(
    connectTimeout: _connectTimeout,
    receiveTimeout: _receiveTimeout,
  ));

  VideoCacheService() {
    _init();
  }

  // ─────────────────────────────────────────────────────────────
  // Init
  // ─────────────────────────────────────────────────────────────
  Future<void> _init() async {
    try {
      final tmp = await getTemporaryDirectory();
      _cacheDir = Directory('${tmp.path}/vc2');
      if (!await _cacheDir!.exists()) {
        await _cacheDir!.create(recursive: true);
      }
      await _buildMemIndex();
      _ready.complete();
      _cleanOldFiles(); // background mein
    } catch (e) {
      _ready.complete(); // error pe bhi unblock karo
    }
  }

  // Disk pe jo files hain unka index memory mein banao
  Future<void> _buildMemIndex() async {
    if (_cacheDir == null) return;
    try {
      await for (final e in _cacheDir!.list()) {
        if (e is File && e.path.endsWith('.mp4')) {
          // filename = sha256(url).mp4  — reverse map nahi bana sakte
          // Index build ke liye sirf existence track karte hain
          _memIndex[e.path] = e.path;
        }
      }
    } catch (_) {}
  }

  // ─────────────────────────────────────────────────────────────
  // Cache key
  // ─────────────────────────────────────────────────────────────
  String _key(String url) {
    // Query params hata ke stable key banao
    try {
      final uri = Uri.parse(url);
      final base = uri.replace(queryParameters: {}, fragment: '').toString();
      final clean = base.endsWith('?') ? base.substring(0, base.length - 1) : base;
      return sha256.convert(utf8.encode(clean)).toString();
    } catch (_) {
      return sha256.convert(utf8.encode(url)).toString();
    }
  }

  File? _file(String url) {
    if (_cacheDir == null) return null;
    return File('${_cacheDir!.path}/${_key(url)}.mp4');
  }

  // ─────────────────────────────────────────────────────────────
  // getPlayableUrl — INSTANT return
  //
  // Priority:
  //   1. Memory index mein cached local path → return immediately
  //   2. Disk pe file hai → memory index update, return local path
  //   3. Download chal raha hai → await karo (player wait kare)
  //   4. Nahi hai → URL return karo + background download shuru
  // ─────────────────────────────────────────────────────────────
  Future<String> getPlayableUrl(String url) async {
    if (url.isEmpty) return url;

    final key = _key(url);

    // 1. Memory hit
    final memPath = _memIndex[key];
    if (memPath != null) {
      final f = File(memPath);
      if (await f.exists() && await f.length() > 1024) {
        return memPath;
      }
      _memIndex.remove(key); // stale
    }

    // 2. Disk hit (app restart ke baad)
    await _ready.future;
    final cf = _file(url);
    if (cf != null && await cf.exists() && await cf.length() > 1024) {
      _memIndex[key] = cf.path;
      return cf.path;
    }

    // 3. Already downloading → await (avoid double open)
    if (_inflight.containsKey(key)) {
      final local = await _inflight[key]!;
      return local ?? url;
    }

    // 4. Miss → URL return karo, background download
    _downloadInBackground(url);
    return url;
  }

  // ─────────────────────────────────────────────────────────────
  // prefetch — next/prev video download karo scroll se pehle
  // FeedView mein onPageChanged pe call karo
  // ─────────────────────────────────────────────────────────────
  void prefetch(String url) {
    if (url.isEmpty) return;
    final key = _key(url);
    if (_memIndex.containsKey(key)) return;   // already cached
    if (_inflight.containsKey(key)) return;   // already downloading
    _downloadInBackground(url);
  }

  // ─────────────────────────────────────────────────────────────
  // Internal download
  // ─────────────────────────────────────────────────────────────
  void _downloadInBackground(String url) {
    final key = _key(url);
    final future = _download(url).then((path) {
      _inflight.remove(key);
      return path;
    });
    _inflight[key] = future;
  }

  Future<String?> _download(String url) async {
    await _ready.future;
    final cf = _file(url);
    if (cf == null) return null;
    if (await cf.exists()) {
      final size = await cf.length();
      if (size > 1024) {
        _memIndex[_key(url)] = cf.path;
        return cf.path;
      }
      await cf.delete();
    }

    try {
      await _dio.download(
        url,
        cf.path,
        deleteOnError: true,
        options: Options(responseType: ResponseType.stream),
      );
      if (!await cf.exists()) return null;
      final size = await cf.length();
      if (size < 1024) {
        await cf.delete();
        return null;
      }
      _memIndex[_key(url)] = cf.path;
      _enforceLimit(); // background
      return cf.path;
    } catch (_) {
      try { await cf.delete(); } catch (_) {}
      return null;
    }
  }

  // ─────────────────────────────────────────────────────────────
  // Cache limit + old file cleanup
  // ─────────────────────────────────────────────────────────────
  Future<void> _enforceLimit() async {
    if (_cacheDir == null || !await _cacheDir!.exists()) return;
    final files = <File>[];
    var total = 0;
    await for (final e in _cacheDir!.list()) {
      if (e is File) {
        try {
          files.add(e);
          total += await e.length();
        } catch (_) {}
      }
    }
    if (total <= _maxCacheBytes) return;
    files.sort((a, b) => a.lastModifiedSync().compareTo(b.lastModifiedSync()));
    for (final f in files) {
      if (total <= _maxCacheBytes) break;
      try {
        total -= await f.length();
        await f.delete();
        _memIndex.removeWhere((_, v) => v == f.path);
      } catch (_) {}
    }
  }

  Future<void> _cleanOldFiles() async {
    if (_cacheDir == null || !await _cacheDir!.exists()) return;
    final cutoff = DateTime.now().subtract(_maxCacheAge);
    try {
      await for (final e in _cacheDir!.list()) {
        if (e is File) {
          try {
            if ((await e.lastModified()).isBefore(cutoff)) {
              await e.delete();
            }
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  // ─────────────────────────────────────────────────────────────
  // Public utils
  // ─────────────────────────────────────────────────────────────
  Future<void> clearCache() async {
    _memIndex.clear();
    _inflight.clear();
    if (_cacheDir != null && await _cacheDir!.exists()) {
      await _cacheDir!.delete(recursive: true);
      await _cacheDir!.create();
    }
  }

  Future<int> getCacheSize() async {
    if (_cacheDir == null || !await _cacheDir!.exists()) return 0;
    var total = 0;
    await for (final e in _cacheDir!.list()) {
      if (e is File) {
        try { total += await e.length(); } catch (_) {}
      }
    }
    return total;
  }

  void dispose() {
    _memIndex.clear();
    _inflight.clear();
    try { _dio.close(force: true); } catch (_) {}
  }
}