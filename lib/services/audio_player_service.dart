import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import '../models/song.dart';
import 'cache_manager.dart';
import 'library_service.dart';
import 'local_stream_proxy.dart';
import 'ytmusic_api.dart';

enum RepeatMode { off, all, one }

class DhunAudioHandler extends BaseAudioHandler with SeekHandler {
  final AudioPlayer _player = AudioPlayer();
  VoidCallback? onNext;
  VoidCallback? onPrevious;

  DhunAudioHandler() {
    _player.playbackEventStream.map(_transformEvent).pipe(playbackState);
  }

  AudioPlayer get player => _player;

  PlaybackState _transformEvent(PlaybackEvent event) {
    return PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        if (_player.playing) MediaControl.pause else MediaControl.play,
        MediaControl.skipToNext,
      ],
      systemActions: const {
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
      },
      androidCompactActionIndices: const [0, 1, 2],
      processingState: const {
        ProcessingState.idle: AudioProcessingState.idle,
        ProcessingState.loading: AudioProcessingState.loading,
        ProcessingState.buffering: AudioProcessingState.buffering,
        ProcessingState.ready: AudioProcessingState.ready,
        ProcessingState.completed: AudioProcessingState.completed,
      }[_player.processingState]!,
      playing: _player.playing,
      updatePosition: _player.position,
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
    );
  }

  void updateCurrentMediaItem(Song song, Duration? duration) {
    mediaItem.add(MediaItem(
      id: song.id,
      title: song.title,
      artist: song.artist,
      album: song.album ?? 'VYBEON',
      duration: duration ?? song.duration,
      artUri: song.highResThumbnail.isNotEmpty
          ? Uri.tryParse(song.highResThumbnail)
          : null,
    ));
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() async => onNext?.call();

  @override
  Future<void> skipToPrevious() async => onPrevious?.call();
}

class AudioPlayerService extends ChangeNotifier {
  final DhunAudioHandler _handler;
  final YTMusicApi _api;
  final CacheManager _cache;
  final LibraryService _library;
  final LocalStreamProxy _proxy = LocalStreamProxy();

  final List<Song> _queue = [];
  int _currentIndex = -1;
  bool _isLoading = false;
  bool _shuffle = false;
  RepeatMode _repeatMode = RepeatMode.off;
  String? _lyrics;
  bool _loadingLyrics = false;
  String? _lastError;
  Timer? _sleepTimer;
  Duration? _sleepRemaining;

  AudioPlayerService({
    required DhunAudioHandler handler,
    required YTMusicApi api,
    required CacheManager cache,
    required LibraryService library,
  })  : _handler = handler,
        _api = api,
        _cache = cache,
        _library = library {
    _handler.onNext = next;
    _handler.onPrevious = previous;

    _initSession();
    _handler.player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
        _onTrackCompleted();
      }
      _syncHomeWidget();
      notifyListeners();
    });
    _handler.player.durationStream.listen((d) {
      if (currentSong != null && d != null) {
        _handler.updateCurrentMediaItem(currentSong!, d);
      }
      notifyListeners();
    });
  }

  Stream<Duration> get positionStream => _handler.player.positionStream;

  static const MethodChannel _widgetChannel =
      MethodChannel('com.dhun.app/widget');

  Future<void> _syncHomeWidget() async {
    if (kIsWeb || !Platform.isAndroid) return;
    final song = currentSong;
    if (song == null) return;
    try {
      await _widgetChannel.invokeMethod('updateWidget', {
        'title': song.title,
        'artist': song.artist,
        'isPlaying': _handler.player.playing,
      });
    } catch (_) {}
  }

  Future<void> _initSession() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
  }

  AudioPlayer get player => _handler.player;
  List<Song> get queue => List.unmodifiable(_queue);
  int get currentIndex => _currentIndex;
  Song? get currentSong =>
      (_currentIndex >= 0 && _currentIndex < _queue.length)
          ? _queue[_currentIndex]
          : null;
  bool get isPlaying => _handler.player.playing;
  bool get isLoading => _isLoading;
  bool get shuffle => _shuffle;
  RepeatMode get repeatMode => _repeatMode;
  Duration get position => _handler.player.position;
  Duration get duration =>
      _handler.player.duration ?? currentSong?.duration ?? Duration.zero;
  String? get lyrics => _lyrics;
  bool get loadingLyrics => _loadingLyrics;
  String? get lastError => _lastError;
  Duration? get sleepRemaining => _sleepRemaining;

  void clearError() {
    _lastError = null;
    notifyListeners();
  }

  Future<void> playSong(Song song, {List<Song>? contextQueue}) async {
    if (contextQueue != null && contextQueue.isNotEmpty) {
      _queue
        ..clear()
        ..addAll(contextQueue);
      _currentIndex = _queue.indexWhere((s) => s.id == song.id);
      if (_currentIndex < 0) {
        _queue.insert(0, song);
        _currentIndex = 0;
      }
    } else {
      final existing = _queue.indexWhere((s) => s.id == song.id);
      if (existing >= 0) {
        _currentIndex = existing;
      } else {
        _queue.insert(_currentIndex + 1, song);
        _currentIndex = _currentIndex + 1;
      }
    }

    await _loadAndPlayCurrent();

    // Fetch Up Next / Radio songs if queue has no upcoming tracks
    if (_currentIndex == _queue.length - 1) {
      _api.getUpNext(song.id).then((upNext) {
        for (final s in upNext) {
          if (!_queue.any((q) => q.id == s.id)) {
            _queue.add(s);
          }
        }
        notifyListeners();
      });
    }
  }

  Future<void> _loadAndPlayCurrent() async {
    final song = currentSong;
    if (song == null) return;

    _isLoading = true;
    _lyrics = null;
    _lastError = null;
    notifyListeners();

    try {
      _handler.updateCurrentMediaItem(song, song.duration);
      unawaited(_syncHomeWidget());
      await _library.recordRecentSong(song);

      final localPath = await _cache.getLocalAudioPath(song.id);
      if (localPath != null) {
        await _handler.player.setFilePath(localPath);
      } else {
        final stream = await _api.getAudioStreamResult(
          song.id,
          title: song.title,
          artist: song.artist,
          quality: _library.audioQuality,
        );
        try {
          final playUrl = stream.headers.isNotEmpty &&
                  !stream.url.contains('.m3u8')
              ? await _proxy.registerUrl(stream.url, headers: stream.headers)
              : stream.url;
          await _handler.player.setAudioSource(
            AudioSource.uri(
              Uri.parse(playUrl),
              headers: (playUrl == stream.url && stream.headers.isNotEmpty)
                  ? stream.headers
                  : null,
            ),
          );
          // Cache track in background respecting max cache size
          unawaited(_cache.cacheTrackInBackground(
            song.id,
            stream.url,
            headers: stream.headers,
          ));
        } catch (_) {
          final backup = await _api.getBackupAudioStream(
            song.id,
            quality: _library.audioQuality,
          );
          if (backup == null) rethrow;
          final backupPlayUrl = backup.headers.isNotEmpty &&
                  !backup.url.contains('.m3u8')
              ? await _proxy.registerUrl(backup.url, headers: backup.headers)
              : backup.url;
          await _handler.player.setAudioSource(
            AudioSource.uri(
              Uri.parse(backupPlayUrl),
              headers: (backupPlayUrl == backup.url &&
                      backup.headers.isNotEmpty)
                  ? backup.headers
                  : null,
            ),
          );
        }
      }

      await _handler.player.play();
    } catch (e) {
      debugPrint('Playback error: $e');
      _lastError = 'Could not play "${song.title}": $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> togglePlayPause() async {
    if (_handler.player.playing) {
      await _handler.pause();
    } else {
      await _handler.play();
    }
    notifyListeners();
  }

  Future<void> seek(Duration pos) async {
    await _handler.seek(pos);
  }

  Future<void> next() async {
    if (_queue.isEmpty) return;
    if (_shuffle && _queue.length > 1) {
      int nextIdx;
      do {
        nextIdx = Random().nextInt(_queue.length);
      } while (nextIdx == _currentIndex);
      _currentIndex = nextIdx;
    } else if (_currentIndex < _queue.length - 1) {
      _currentIndex++;
    } else if (_repeatMode == RepeatMode.all) {
      _currentIndex = 0;
    } else {
      return;
    }
    await _loadAndPlayCurrent();
  }

  Future<void> previous() async {
    if (_queue.isEmpty) return;
    if (position.inSeconds > 3) {
      await seek(Duration.zero);
      return;
    }
    if (_currentIndex > 0) {
      _currentIndex--;
      await _loadAndPlayCurrent();
    } else {
      await seek(Duration.zero);
    }
  }

  Future<void> _onTrackCompleted() async {
    if (_repeatMode == RepeatMode.one) {
      await seek(Duration.zero);
      await _handler.play();
    } else {
      await next();
    }
  }

  void toggleShuffle() {
    _shuffle = !_shuffle;
    notifyListeners();
  }

  void cycleRepeat() {
    _repeatMode =
        RepeatMode.values[(_repeatMode.index + 1) % RepeatMode.values.length];
    notifyListeners();
  }

  void addToQueue(Song song) {
    _queue.add(song);
    notifyListeners();
  }

  Future<void> fetchLyricsForCurrent() async {
    final song = currentSong;
    if (song == null || _lyrics != null || _loadingLyrics) return;
    _loadingLyrics = true;
    notifyListeners();
    _lyrics = await _api.getLyrics(song.id) ??
        'Lyrics not available for this track.';
    _loadingLyrics = false;
    notifyListeners();
  }

  Future<void> downloadCurrentSong() async {
    final song = currentSong;
    if (song == null) return;
    final stream = await _api.getAudioStreamResult(
      song.id,
      title: song.title,
      artist: song.artist,
      quality: _library.audioQuality,
    );
    await _cache.downloadSong(song.id, stream.url, headers: stream.headers);
  }

  void setSleepTimer(Duration? duration) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepRemaining = duration;
    notifyListeners();
    if (duration == null) return;

    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_sleepRemaining == null || _sleepRemaining!.inSeconds <= 1) {
        t.cancel();
        _sleepRemaining = null;
        _handler.pause();
        notifyListeners();
      } else {
        _sleepRemaining = _sleepRemaining! - const Duration(seconds: 1);
        notifyListeners();
      }
    });
  }
}
