import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:palette_generator/palette_generator.dart';
import 'package:provider/provider.dart';
import '../services/audio_player_service.dart';
import '../services/cache_manager.dart';
import '../services/library_service.dart';
import '../theme/dhun_theme.dart';

class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({super.key});

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  Color _bgColor = const Color(0xFF2E1E3E);
  String? _lastThumb;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final thumb = context.read<AudioPlayerService>().currentSong?.highResThumbnail;
    if (thumb != null && thumb.isNotEmpty && thumb != _lastThumb) {
      _lastThumb = thumb;
      _updatePalette(thumb);
    }
  }

  Future<void> _updatePalette(String url) async {
    try {
      final palette = await PaletteGenerator.fromImageProvider(
        CachedNetworkImageProvider(url),
        maximumColorCount: 8,
      );
      final c = palette.darkVibrantColor?.color ??
          palette.dominantColor?.color ??
          const Color(0xFF2E1E3E);
      if (mounted) {
        setState(() => _bgColor = c);
      }
    } catch (_) {}
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(1, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<AudioPlayerService>();
    final library = context.watch<LibraryService>();
    final cache = context.watch<CacheManager>();
    final song = player.currentSong;

    if (song == null) {
      return const Scaffold(body: Center(child: Text('Nothing playing')));
    }

    if (song.highResThumbnail != _lastThumb && song.highResThumbnail.isNotEmpty) {
      _lastThumb = song.highResThumbnail;
      _updatePalette(song.highResThumbnail);
    }

    final isLiked = library.isLiked(song.id);
    final isDownloaded = cache.isDownloaded(song.id);
    final isDownloading = cache.isDownloading(song.id);
    final totalMs = player.duration.inMilliseconds.toDouble();

    return Scaffold(
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 500),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_bgColor, DhunTheme.background],
            stops: const [0.0, 0.85],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Column(
              children: [
                // Top Bar
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.keyboard_arrow_down, size: 32),
                      onPressed: () => Navigator.pop(context),
                    ),
                    Column(
                      children: [
                        const Text(
                          'PLAYING FROM VYBEON',
                          style: TextStyle(
                            fontSize: 10.5,
                            letterSpacing: 1.2,
                            color: DhunTheme.textSecondary,
                          ),
                        ),
                        Text(
                          song.album ?? 'VYBEON Mix',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.timer_outlined),
                      onPressed: () => _showSleepTimerSheet(context, player),
                    ),
                  ],
                ),

                const Spacer(),

                // Album Art
                AspectRatio(
                  aspectRatio: 1,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: song.highResThumbnail.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: song.highResThumbnail,
                            fit: BoxFit.cover,
                          )
                        : Container(
                            color: DhunTheme.surfaceLight,
                            child: const Icon(Icons.music_note, size: 80),
                          ),
                  ),
                ),

                const Spacer(),

                // Title, Artist & Like
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            song.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              color: DhunTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        isLiked ? Icons.favorite : Icons.favorite_border,
                        color: isLiked ? DhunTheme.green : Colors.white,
                        size: 28,
                      ),
                      onPressed: () => library.toggleLike(song),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // Seek Bar
                StreamBuilder<Duration>(
                  stream: player.positionStream,
                  initialData: player.position,
                  builder: (_, snap) {
                    final pos = snap.data ?? Duration.zero;
                    final posMs = pos.inMilliseconds
                        .toDouble()
                        .clamp(0.0, totalMs > 0 ? totalMs : 1.0);
                    return Column(
                      children: [
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 3,
                            thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 6),
                            overlayShape: const RoundSliderOverlayShape(
                                overlayRadius: 12),
                            activeTrackColor: Colors.white,
                            inactiveTrackColor: Colors.white24,
                            thumbColor: Colors.white,
                          ),
                          child: Slider(
                            value: posMs,
                            max: totalMs > 0 ? totalMs : 1.0,
                            onChanged: (v) =>
                                player.seek(Duration(milliseconds: v.round())),
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _fmt(pos),
                              style: const TextStyle(
                                  fontSize: 12, color: DhunTheme.textSecondary),
                            ),
                            Text(
                              _fmt(player.duration),
                              style: const TextStyle(
                                  fontSize: 12, color: DhunTheme.textSecondary),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),

                const SizedBox(height: 8),

                // Main Transport Controls
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: Icon(
                        Icons.shuffle,
                        color: player.shuffle ? DhunTheme.green : Colors.white,
                      ),
                      onPressed: player.toggleShuffle,
                    ),
                    IconButton(
                      icon: const Icon(Icons.skip_previous, size: 38),
                      onPressed: player.previous,
                    ),
                    GestureDetector(
                      onTap: player.togglePlayPause,
                      child: Container(
                        width: 66,
                        height: 66,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: player.isLoading
                            ? const Padding(
                                padding: EdgeInsets.all(18),
                                child: CircularProgressIndicator(
                                  strokeWidth: 3,
                                  color: Colors.black,
                                ),
                              )
                            : Icon(
                                player.isPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                color: Colors.black,
                                size: 40,
                              ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.skip_next, size: 38),
                      onPressed: player.next,
                    ),
                    IconButton(
                      icon: Icon(
                        player.repeatMode == RepeatMode.one
                            ? Icons.repeat_one
                            : Icons.repeat,
                        color: player.repeatMode != RepeatMode.off
                            ? DhunTheme.green
                            : Colors.white,
                      ),
                      onPressed: player.cycleRepeat,
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Bottom Utility Row: Download, Lyrics, Queue
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: isDownloading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              isDownloaded
                                  ? Icons.download_done_rounded
                                  : Icons.download_for_offline_outlined,
                              color:
                                  isDownloaded ? DhunTheme.green : Colors.white,
                            ),
                      onPressed: isDownloaded
                          ? () => cache.removeDownload(song.id)
                          : player.downloadCurrentSong,
                    ),
                    TextButton.icon(
                      onPressed: () {
                        player.fetchLyricsForCurrent();
                        _showLyricsSheet(context);
                      },
                      icon: const Icon(Icons.lyrics_outlined,
                          color: Colors.white, size: 18),
                      label: const Text(
                        'LYRICS',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.queue_music),
                      onPressed: () => _showQueueSheet(context, player),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showLyricsSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: _bgColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) {
        return DraggableScrollableSheet(
          initialChildSize: 0.75,
          minChildSize: 0.4,
          maxChildSize: 0.92,
          expand: false,
          builder: (ctx, scrollCtrl) {
            final p = ctx.watch<AudioPlayerService>();
            return Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white38,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Lyrics',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: p.loadingLyrics
                        ? const Center(
                            child: CircularProgressIndicator(
                              color: Colors.white,
                            ),
                          )
                        : SingleChildScrollView(
                            controller: scrollCtrl,
                            child: Text(
                              p.lyrics ?? 'Loading lyrics...',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                height: 1.6,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showQueueSheet(BuildContext context, AudioPlayerService player) {
    showModalBottomSheet(
      context: context,
      backgroundColor: DhunTheme.surface,
      builder: (ctx) => SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Up Next',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: player.queue.length,
                itemBuilder: (_, idx) {
                  final s = player.queue[idx];
                  final active = idx == player.currentIndex;
                  return ListTile(
                    title: Text(
                      s.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: active ? DhunTheme.green : Colors.white,
                        fontWeight: active ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                    subtitle: Text(s.artist, maxLines: 1),
                    onTap: () {
                      player.playSong(s, contextQueue: player.queue);
                      Navigator.pop(ctx);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showSleepTimerSheet(BuildContext context, AudioPlayerService player) {
    showModalBottomSheet(
      context: context,
      backgroundColor: DhunTheme.surfaceLight,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Sleep Timer',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ),
            ...[15, 30, 45, 60].map(
              (mins) => ListTile(
                title: Text('$mins minutes'),
                onTap: () {
                  player.setSleepTimer(Duration(minutes: mins));
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Sleep timer set for $mins min')),
                  );
                },
              ),
            ),
            if (player.sleepRemaining != null)
              ListTile(
                title: const Text(
                  'Turn off timer',
                  style: TextStyle(color: Colors.redAccent),
                ),
                onTap: () {
                  player.setSleepTimer(null);
                  Navigator.pop(ctx);
                },
              ),
          ],
        ),
      ),
    );
  }
}
