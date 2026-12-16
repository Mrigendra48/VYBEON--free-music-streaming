import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/song.dart';
import '../services/audio_player_service.dart';
import '../services/cache_manager.dart';
import '../services/library_service.dart';
import '../services/ytmusic_api.dart';
import '../theme/dhun_theme.dart';

class SongTile extends StatelessWidget {
  final Song song;
  final List<Song>? contextQueue;
  final VoidCallback? onTap;

  const SongTile({
    super.key,
    required this.song,
    this.contextQueue,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isPlayingThis = context.select<AudioPlayerService, bool>(
      (p) => p.currentSong?.id == song.id,
    );
    final isDownloaded = context.select<CacheManager, bool>(
      (c) => c.isDownloaded(song.id),
    );

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      onTap: onTap ??
          () => context
              .read<AudioPlayerService>()
              .playSong(song, contextQueue: contextQueue),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: song.thumbnailUrl.isNotEmpty
            ? CachedNetworkImage(
                imageUrl: song.thumbnailUrl,
                width: 48,
                height: 48,
                fit: BoxFit.cover,
              )
            : Container(
                width: 48,
                height: 48,
                color: DhunTheme.surfaceLight,
                child: const Icon(Icons.music_note),
              ),
      ),
      title: Text(
        song.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: isPlayingThis ? DhunTheme.green : Colors.white,
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
      ),
      subtitle: Row(
        children: [
          if (isDownloaded) ...[
            const Icon(
              Icons.download_for_offline,
              color: DhunTheme.green,
              size: 14,
            ),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Text(
              song.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: DhunTheme.textSecondary,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
      trailing: IconButton(
        icon: const Icon(Icons.more_vert, color: DhunTheme.textSecondary),
        onPressed: () => _showSongOptions(context),
      ),
    );
  }

  void _showSongOptions(BuildContext context) {
    final library = context.read<LibraryService>();
    final player = context.read<AudioPlayerService>();
    final cache = context.read<CacheManager>();
    final api = context.read<YTMusicApi>();
    final isLiked = library.isLiked(song.id);
    final isDownloaded = cache.isDownloaded(song.id);

    showModalBottomSheet(
      context: context,
      backgroundColor: DhunTheme.surfaceLight,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: song.thumbnailUrl.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: song.thumbnailUrl,
                          width: 44,
                          height: 44,
                          fit: BoxFit.cover,
                        )
                      : const Icon(Icons.music_note),
                ),
                title: Text(
                  song.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(song.artist, maxLines: 1),
              ),
              const Divider(color: DhunTheme.divider),
              ListTile(
                leading: Icon(
                  isLiked ? Icons.favorite : Icons.favorite_border,
                  color: isLiked ? DhunTheme.green : Colors.white,
                ),
                title: Text(isLiked ? 'Remove from Liked Songs' : 'Like'),
                onTap: () {
                  library.toggleLike(song);
                  Navigator.pop(ctx);
                },
              ),
              ListTile(
                leading: const Icon(Icons.playlist_add, color: Colors.white),
                title: const Text('Add to Playlist'),
                onTap: () {
                  Navigator.pop(ctx);
                  _showAddToPlaylistDialog(context, library);
                },
              ),
              ListTile(
                leading: const Icon(Icons.queue_music, color: Colors.white),
                title: const Text('Add to Queue'),
                onTap: () {
                  player.addToQueue(song);
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Added to queue')),
                  );
                },
              ),
              ListTile(
                leading: Icon(
                  isDownloaded
                      ? Icons.delete_outline
                      : Icons.download_for_offline_outlined,
                  color: isDownloaded ? Colors.redAccent : Colors.white,
                ),
                title: Text(
                  isDownloaded ? 'Remove Download' : 'Download for Offline',
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  if (isDownloaded) {
                    await cache.removeDownload(song.id);
                  } else {
                    final stream = await api.getAudioStreamResult(
                      song.id,
                      title: song.title,
                      artist: song.artist,
                      quality: library.audioQuality,
                    );
                    await cache.downloadSong(
                      song.id,
                      stream.url,
                      headers: stream.headers,
                    );
                  }
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _showAddToPlaylistDialog(BuildContext context, LibraryService library) {
    showModalBottomSheet(
      context: context,
      backgroundColor: DhunTheme.surfaceLight,
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Add to Playlist',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
              ),
              if (library.userPlaylists.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'No playlists yet. Create one in Your Library!',
                    style: TextStyle(color: DhunTheme.textSecondary),
                  ),
                )
              else
                ...library.userPlaylists.map(
                  (pl) => ListTile(
                    leading: const Icon(Icons.music_note, color: Colors.white),
                    title: Text(pl.title),
                    onTap: () {
                      library.addSongToPlaylist(pl.id, song);
                      Navigator.pop(ctx);
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
