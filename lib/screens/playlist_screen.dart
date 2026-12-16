import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/playlist.dart';
import '../services/audio_player_service.dart';
import '../services/ytmusic_api.dart';
import '../theme/dhun_theme.dart';
import '../widgets/mini_player.dart';
import '../widgets/song_tile.dart';

class PlaylistScreen extends StatefulWidget {
  final String playlistId;
  final MusicPlaylist? initialPlaylist;

  const PlaylistScreen({
    super.key,
    required this.playlistId,
    this.initialPlaylist,
  });

  @override
  State<PlaylistScreen> createState() => _PlaylistScreenState();
}

class _PlaylistScreenState extends State<PlaylistScreen> {
  MusicPlaylist? _playlist;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _playlist = widget.initialPlaylist;
    if (widget.playlistId.startsWith('local_')) {
      _loading = false;
    } else {
      _loadDetails();
    }
  }

  Future<void> _loadDetails() async {
    try {
      final api = context.read<YTMusicApi>();
      final pl = await api.getPlaylistDetails(widget.playlistId);
      if (mounted) {
        setState(() {
          _playlist = pl;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = context.read<AudioPlayerService>();
    final songs = _playlist?.songs ?? [];

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 260,
            pinned: true,
            flexibleSpace: FlexibleSpaceBar(
              title: Text(
                _playlist?.title ?? 'Playlist',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              background: Stack(
                fit: StackFit.expand,
                children: [
                  if ((_playlist?.thumbnailUrl ?? '').isNotEmpty)
                    CachedNetworkImage(
                      imageUrl: _playlist!.thumbnailUrl,
                      fit: BoxFit.cover,
                    ),
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, DhunTheme.background],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      _playlist?.subtitle ?? '',
                      style: const TextStyle(color: DhunTheme.textSecondary),
                    ),
                  ),
                  if (songs.isNotEmpty)
                    FloatingActionButton(
                      backgroundColor: DhunTheme.green,
                      foregroundColor: Colors.black,
                      onPressed: () =>
                          player.playSong(songs.first, contextQueue: songs),
                      child: const Icon(Icons.play_arrow_rounded, size: 32),
                    ),
                ],
              ),
            ),
          ),
          if (_loading)
            const SliverFillRemaining(
              child: Center(
                child: CircularProgressIndicator(color: DhunTheme.green),
              ),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (ctx, idx) => SongTile(song: songs[idx], contextQueue: songs),
                childCount: songs.length,
              ),
            ),
        ],
      ),
      bottomNavigationBar: const MiniPlayer(),
    );
  }
}
