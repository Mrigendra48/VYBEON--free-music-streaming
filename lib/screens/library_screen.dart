import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/playlist.dart';
import '../models/song.dart';
import '../services/auth_service.dart';
import '../services/cache_manager.dart';
import '../services/library_service.dart';
import '../theme/dhun_theme.dart';
import '../widgets/song_tile.dart';
import 'liked_songs_screen.dart';
import 'playlist_screen.dart';
import 'settings_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  String _filter = 'All';

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final library = context.watch<LibraryService>();

    return SafeArea(
      child: Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 10, 8),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: DhunTheme.green,
                  child: Text(
                    auth.userInitial,
                    style: const TextStyle(
                      color: Colors.black,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Your Library',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.add, color: Colors.white, size: 28),
                  onPressed: () => _showCreatePlaylistDialog(context, library),
                ),
                IconButton(
                  icon: const Icon(Icons.settings_outlined, color: Colors.white),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  ),
                ),
              ],
            ),
          ),

          // Filter Chips (Playlists, Albums, Artists)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: ['All', 'Playlists', 'Downloaded'].map((f) {
                  final selected = _filter == f;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(f),
                      selected: selected,
                      onSelected: (_) => setState(() => _filter = f),
                      selectedColor: DhunTheme.green,
                      backgroundColor: DhunTheme.surfaceLight,
                      labelStyle: TextStyle(
                        color: selected ? Colors.black : Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                      shape: const StadiumBorder(),
                      side: BorderSide.none,
                      showCheckmark: false,
                    ),
                  );
                }).toList(),
              ),
            ),
          ),

          Expanded(
            child: _filter == 'Downloaded'
                ? _buildDownloadedList(context, library)
                : ListView(
                    children: [
                      // Pinned Liked Songs Tile
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 6),
                        leading: Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xFF00B894), Color(0xFF0984E3)],
                            ),
                          ),
                          child: const Icon(
                            Icons.favorite,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                        title: const Text(
                          'Liked Songs',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 15.5,
                          ),
                        ),
                        subtitle: Row(
                          children: [
                            const Icon(Icons.push_pin,
                                size: 14, color: DhunTheme.green),
                            const SizedBox(width: 4),
                            Text(
                              'Playlist • ${library.likedSongs.length} songs',
                              style: const TextStyle(
                                  color: DhunTheme.textSecondary),
                            ),
                          ],
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const LikedSongsScreen(),
                          ),
                        ),
                      ),

                      // User Playlists
                      ...library.userPlaylists.map(
                        (MusicPlaylist pl) => ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 6),
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: pl.thumbnailUrl.isNotEmpty
                                ? CachedNetworkImage(
                                    imageUrl: pl.thumbnailUrl,
                                    width: 56,
                                    height: 56,
                                    fit: BoxFit.cover,
                                  )
                                : Container(
                                    width: 56,
                                    height: 56,
                                    color: DhunTheme.surfaceLight,
                                    child: const Icon(Icons.music_note,
                                        color: Colors.white54),
                                  ),
                          ),
                          title: Text(
                            pl.title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            pl.subtitle,
                            style:
                                const TextStyle(color: DhunTheme.textSecondary),
                          ),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => PlaylistScreen(
                                playlistId: pl.id,
                                initialPlaylist: pl,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildDownloadedList(BuildContext context, LibraryService library) {
    final cache = context.watch<CacheManager>();
    final allKnown = <String, Song>{};
    for (final s in [...library.likedSongs, ...library.recentSongs]) {
      allKnown[s.id] = s;
    }
    for (final pl in library.userPlaylists) {
      for (final s in pl.songs) {
        allKnown[s.id] = s;
      }
    }
    final downloaded =
        allKnown.values.where((s) => cache.isDownloaded(s.id)).toList();

    if (downloaded.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No offline downloads yet.\nTap the download icon on any song to save it.',
            textAlign: TextAlign.center,
            style: TextStyle(color: DhunTheme.textSecondary),
          ),
        ),
      );
    }

    return ListView.builder(
      itemCount: downloaded.length,
      itemBuilder: (ctx, idx) => SongTile(
        song: downloaded[idx],
        contextQueue: downloaded,
      ),
    );
  }

  void _showCreatePlaylistDialog(
    BuildContext context,
    LibraryService library,
  ) {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: DhunTheme.surfaceLight,
        title: const Text('Give your playlist a name'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'My VYBEON Mix',
            focusedBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: DhunTheme.green),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel',
                style: TextStyle(color: DhunTheme.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: DhunTheme.green,
              foregroundColor: Colors.black,
            ),
            onPressed: () {
              if (ctrl.text.trim().isNotEmpty) {
                library.createPlaylist(ctrl.text);
              }
              Navigator.pop(ctx);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }
}
