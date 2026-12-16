import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/artist.dart';
import '../services/audio_player_service.dart';
import '../services/ytmusic_api.dart';
import '../theme/dhun_theme.dart';
import '../widgets/mini_player.dart';
import '../widgets/song_tile.dart';

class ArtistScreen extends StatefulWidget {
  final String artistId;
  const ArtistScreen({super.key, required this.artistId});

  @override
  State<ArtistScreen> createState() => _ArtistScreenState();
}

class _ArtistScreenState extends State<ArtistScreen> {
  Artist? _artist;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadArtist();
  }

  Future<void> _loadArtist() async {
    try {
      final api = context.read<YTMusicApi>();
      final a = await api.getArtistDetails(widget.artistId);
      if (mounted) {
        setState(() {
          _artist = a;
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

    return Scaffold(
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: DhunTheme.green),
            )
          : CustomScrollView(
              slivers: [
                SliverAppBar(
                  expandedHeight: 280,
                  pinned: true,
                  flexibleSpace: FlexibleSpaceBar(
                    title: Text(
                      _artist?.name ?? 'Artist',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    background: Stack(
                      fit: StackFit.expand,
                      children: [
                        if ((_artist?.thumbnailUrl ?? '').isNotEmpty)
                          CachedNetworkImage(
                            imageUrl: _artist!.thumbnailUrl,
                            fit: BoxFit.cover,
                          ),
                        Container(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                DhunTheme.background,
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_artist?.monthlyListeners != null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _artist!.monthlyListeners!,
                            style: const TextStyle(
                              color: DhunTheme.textSecondary,
                            ),
                          ),
                          if (_artist!.topSongs.isNotEmpty)
                            FloatingActionButton(
                              backgroundColor: DhunTheme.green,
                              foregroundColor: Colors.black,
                              onPressed: () => player.playSong(
                                _artist!.topSongs.first,
                                contextQueue: _artist!.topSongs,
                              ),
                              child: const Icon(Icons.play_arrow_rounded,
                                  size: 32),
                            ),
                        ],
                      ),
                    ),
                  ),
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Text(
                      'Popular',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (ctx, idx) => SongTile(
                      song: _artist!.topSongs[idx],
                      contextQueue: _artist!.topSongs,
                    ),
                    childCount: _artist?.topSongs.length ?? 0,
                  ),
                ),
              ],
            ),
      bottomNavigationBar: const MiniPlayer(),
    );
  }
}
