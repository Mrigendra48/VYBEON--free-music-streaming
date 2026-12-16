import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/audio_player_service.dart';
import '../services/library_service.dart';
import '../theme/dhun_theme.dart';
import '../widgets/mini_player.dart';
import '../widgets/song_tile.dart';

class LikedSongsScreen extends StatelessWidget {
  const LikedSongsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryService>();
    final player = context.read<AudioPlayerService>();
    final songs = library.likedSongs;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 190,
            pinned: true,
            flexibleSpace: FlexibleSpaceBar(
              title: const Text(
                'Liked Songs',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              background: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF145C36), DhunTheme.background],
                  ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${songs.length} songs',
                    style: const TextStyle(color: DhunTheme.textSecondary),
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
          if (songs.isEmpty)
            const SliverFillRemaining(
              child: Center(
                child: Text(
                  'Tap the heart icon on any song to save it here.',
                  style: TextStyle(color: DhunTheme.textSecondary),
                ),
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
