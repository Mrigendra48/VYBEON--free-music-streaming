import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/playlist.dart';
import '../models/song.dart';
import 'ytmusic_api.dart';

class LibraryService extends ChangeNotifier {
  static const String _likedKey = 'dhun_liked_songs';
  static const String _playlistsKey = 'dhun_user_playlists';
  static const String _recentSongsKey = 'dhun_recent_songs';
  static const String _recentSearchesKey = 'dhun_recent_searches';
  static const String _qualityKey = 'dhun_audio_quality';

  final List<Song> _likedSongs = [];
  final List<MusicPlaylist> _userPlaylists = [];
  final List<Song> _recentSongs = [];
  final List<String> _recentSearches = [];
  AudioQuality _audioQuality = AudioQuality.high;

  List<Song> get likedSongs => List.unmodifiable(_likedSongs);
  List<MusicPlaylist> get userPlaylists => List.unmodifiable(_userPlaylists);
  List<Song> get recentSongs => List.unmodifiable(_recentSongs);
  List<String> get recentSearches => List.unmodifiable(_recentSearches);
  AudioQuality get audioQuality => _audioQuality;

  bool isLiked(String songId) => _likedSongs.any((s) => s.id == songId);

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();

    final likedRaw = prefs.getString(_likedKey);
    if (likedRaw != null) {
      final list = jsonDecode(likedRaw) as List<dynamic>;
      _likedSongs.addAll(
        list.map((e) => Song.fromJson(e as Map<String, dynamic>)),
      );
    }

    final playlistsRaw = prefs.getString(_playlistsKey);
    if (playlistsRaw != null) {
      final list = jsonDecode(playlistsRaw) as List<dynamic>;
      _userPlaylists.addAll(
        list.map((e) => MusicPlaylist.fromJson(e as Map<String, dynamic>)),
      );
    }

    final recentRaw = prefs.getString(_recentSongsKey);
    if (recentRaw != null) {
      final list = jsonDecode(recentRaw) as List<dynamic>;
      _recentSongs.addAll(
        list.map((e) => Song.fromJson(e as Map<String, dynamic>)),
      );
    }

    _recentSearches.addAll(prefs.getStringList(_recentSearchesKey) ?? []);

    final qIdx = prefs.getInt(_qualityKey) ?? AudioQuality.high.index;
    _audioQuality = AudioQuality.values[qIdx.clamp(0, 2)];
    notifyListeners();
  }

  Future<void> toggleLike(Song song) async {
    final idx = _likedSongs.indexWhere((s) => s.id == song.id);
    if (idx >= 0) {
      _likedSongs.removeAt(idx);
    } else {
      _likedSongs.insert(0, song);
    }
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _likedKey,
      jsonEncode(_likedSongs.map((s) => s.toJson()).toList()),
    );
  }

  Future<void> createPlaylist(String title) async {
    final pl = MusicPlaylist(
      id: 'local_${DateTime.now().millisecondsSinceEpoch}',
      title: title.trim(),
      subtitle: 'Playlist • 0 songs',
      thumbnailUrl: '',
      songs: const [],
      isUserCreated: true,
    );
    _userPlaylists.insert(0, pl);
    notifyListeners();
    await _savePlaylists();
  }

  Future<void> addSongToPlaylist(String playlistId, Song song) async {
    final idx = _userPlaylists.indexWhere((p) => p.id == playlistId);
    if (idx < 0) return;
    final pl = _userPlaylists[idx];
    if (pl.songs.any((s) => s.id == song.id)) return;

    final updatedSongs = [...pl.songs, song];
    _userPlaylists[idx] = pl.copyWith(
      songs: updatedSongs,
      subtitle: 'Playlist • ${updatedSongs.length} songs',
      thumbnailUrl: pl.thumbnailUrl.isEmpty ? song.thumbnailUrl : pl.thumbnailUrl,
    );
    notifyListeners();
    await _savePlaylists();
  }

  Future<void> recordRecentSong(Song song) async {
    _recentSongs.removeWhere((s) => s.id == song.id);
    _recentSongs.insert(0, song);
    if (_recentSongs.length > 20) {
      _recentSongs.removeRange(20, _recentSongs.length);
    }
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _recentSongsKey,
      jsonEncode(_recentSongs.map((s) => s.toJson()).toList()),
    );
  }

  Future<void> addSearchHistory(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;
    _recentSearches.remove(q);
    _recentSearches.insert(0, q);
    if (_recentSearches.length > 10) {
      _recentSearches.removeRange(10, _recentSearches.length);
    }
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_recentSearchesKey, _recentSearches);
  }

  Future<void> removeSearchHistory(String query) async {
    _recentSearches.remove(query);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_recentSearchesKey, _recentSearches);
  }

  Future<void> setAudioQuality(AudioQuality quality) async {
    _audioQuality = quality;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_qualityKey, quality.index);
  }

  Future<void> _savePlaylists() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _playlistsKey,
      jsonEncode(_userPlaylists.map((p) => p.toJson()).toList()),
    );
  }
}
