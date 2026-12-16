import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CacheManager extends ChangeNotifier {
  static const String _maxCacheMbKey = 'dhun_max_cache_mb';
  static const List<int> availableCacheLimitsMb = [100, 250, 500, 1024, 2048];

  int _maxCacheMb = 500;
  int _currentCacheBytes = 0;
  int _currentDownloadsBytes = 0;
  final Set<String> _downloadedIds = {};
  final Set<String> _downloadingIds = {};

  int get maxCacheMb => _maxCacheMb;
  int get maxCacheBytes => _maxCacheMb * 1024 * 1024;
  int get currentCacheBytes => _currentCacheBytes;
  int get currentDownloadsBytes => _currentDownloadsBytes;
  bool isDownloaded(String songId) => _downloadedIds.contains(songId);
  bool isDownloading(String songId) => _downloadingIds.contains(songId);

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _maxCacheMb = prefs.getInt(_maxCacheMbKey) ?? 500;
    await refreshStats();
  }

  Future<Directory> _getCacheDir() async {
    final temp = await getTemporaryDirectory();
    final dir = Directory('${temp.path}/dhun_audio_cache');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<Directory> _getDownloadsDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/dhun_downloads');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<void> setMaxCacheMb(int mb) async {
    _maxCacheMb = mb;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_maxCacheMbKey, mb);
    await _enforceCacheLimit();
    await refreshStats();
  }

  Future<void> refreshStats() async {
    final cacheDir = await _getCacheDir();
    int cacheSum = 0;
    await for (final entity in cacheDir.list()) {
      if (entity is File) {
        cacheSum += await entity.length();
      }
    }
    _currentCacheBytes = cacheSum;

    final dlDir = await _getDownloadsDir();
    int dlSum = 0;
    _downloadedIds.clear();
    await for (final entity in dlDir.list()) {
      if (entity is File) {
        dlSum += await entity.length();
        final name = entity.uri.pathSegments.last;
        final id = name.replaceAll('.m4a', '');
        _downloadedIds.add(id);
      }
    }
    _currentDownloadsBytes = dlSum;
    notifyListeners();
  }

  /// Returns local file path if downloaded or cached, otherwise null.
  Future<String?> getLocalAudioPath(String songId) async {
    final dlDir = await _getDownloadsDir();
    final dlFile = File('${dlDir.path}/$songId.m4a');
    if (await dlFile.exists()) return dlFile.path;

    final cacheDir = await _getCacheDir();
    final cacheFile = File('${cacheDir.path}/$songId.m4a');
    if (await cacheFile.exists()) {
      // Touch modified time for LRU tracking
      await cacheFile.setLastModified(DateTime.now());
      return cacheFile.path;
    }
    return null;
  }

  /// Downloads stream into bounded LRU cache in the background.
  Future<void> cacheTrackInBackground(
    String songId,
    String streamUrl, {
    Map<String, String> headers = const {},
  }) async {
    try {
      final cacheDir = await _getCacheDir();
      final file = File('${cacheDir.path}/$songId.m4a');
      if (await file.exists()) return;

      final res = await http.get(
        Uri.parse(streamUrl),
        headers: headers.isNotEmpty ? headers : null,
      );
      if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
        await file.writeAsBytes(res.bodyBytes);
        await _enforceCacheLimit();
        await refreshStats();
      }
    } catch (_) {
      // Caching is best-effort; ignore network failures
    }
  }

  Future<void> downloadSong(
    String songId,
    String streamUrl, {
    Map<String, String> headers = const {},
  }) async {
    if (_downloadingIds.contains(songId) || _downloadedIds.contains(songId)) {
      return;
    }
    _downloadingIds.add(songId);
    notifyListeners();
    try {
      final dlDir = await _getDownloadsDir();
      final file = File('${dlDir.path}/$songId.m4a');
      final res = await http.get(
        Uri.parse(streamUrl),
        headers: headers.isNotEmpty ? headers : null,
      );
      if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
        await file.writeAsBytes(res.bodyBytes);
      }
    } finally {
      _downloadingIds.remove(songId);
      await refreshStats();
    }
  }

  Future<void> removeDownload(String songId) async {
    final dlDir = await _getDownloadsDir();
    final file = File('${dlDir.path}/$songId.m4a');
    if (await file.exists()) {
      await file.delete();
    }
    await refreshStats();
  }

  Future<void> clearCache() async {
    final cacheDir = await _getCacheDir();
    if (await cacheDir.exists()) {
      await for (final entity in cacheDir.list()) {
        if (entity is File) await entity.delete();
      }
    }
    await refreshStats();
  }

  Future<void> _enforceCacheLimit() async {
    final cacheDir = await _getCacheDir();
    final files = <File>[];
    int total = 0;

    await for (final entity in cacheDir.list()) {
      if (entity is File) {
        files.add(entity);
        total += await entity.length();
      }
    }

    if (total <= maxCacheBytes) return;

    // Sort oldest-modified first (LRU eviction)
    final stats = <File, DateTime>{};
    for (final f in files) {
      stats[f] = await f.lastModified();
    }
    files.sort((a, b) => stats[a]!.compareTo(stats[b]!));

    for (final f in files) {
      if (total <= maxCacheBytes) break;
      final len = await f.length();
      await f.delete();
      total -= len;
    }
  }

  static String formatBytes(int bytes) {
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}
