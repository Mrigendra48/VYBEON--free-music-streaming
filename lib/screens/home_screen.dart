import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/artist.dart';
import '../models/playlist.dart';
import '../models/song.dart';
import '../services/audio_player_service.dart';
import '../services/auth_service.dart';
import '../services/library_service.dart';
import '../services/ytmusic_api.dart';
import '../theme/dhun_theme.dart';
import 'artist_screen.dart';
import 'playlist_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<HomeSection> _sections = [];
  bool _loading = true;
  String _selectedFilter = 'All';

  @override
  void initState() {
    super.initState();
    _loadHome();
  }

  Future<void> _loadHome() async {
    setState(() => _loading = true);
    final api = context.read<YTMusicApi>();
    final sections = await api.getHomeFeed();
    if (mounted) {
      setState(() {
        _sections = sections;
        _loading = false;
      });
    }
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final library = context.watch<LibraryService>();
    final player = context.read<AudioPlayerService>();

    final visibleSections = _sections.where((sec) {
      if (_selectedFilter == 'Music') {
        return sec.items.any((i) => i is Song);
      }
      if (_selectedFilter == 'Mixes') {
        return sec.items.any((i) => i is MusicPlaylist);
      }
      return true;
    }).toList();

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF281144),
            DhunTheme.background,
            DhunTheme.background,
          ],
          stops: [0.0, 0.28, 1.0],
        ),
      ),
      child: SafeArea(
        child: RefreshIndicator(
          color: DhunTheme.green,
          onRefresh: _loadHome,
          child: CustomScrollView(
            slivers: [
              // Top Bar: Avatar + Greeting + Settings
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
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
                            fontSize: 15,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _greeting(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.settings_outlined,
                            color: Colors.white),
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const SettingsScreen(),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),

              // Filter Chips (All, Music, Moods)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                  child: Row(
                    children: ['All', 'Music', 'Mixes'].map((label) {
                      final selected = _selectedFilter == label;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(label),
                          selected: selected,
                          onSelected: (_) =>
                              setState(() => _selectedFilter = label),
                          selectedColor: DhunTheme.green,
                          backgroundColor: DhunTheme.surfaceLight,
                          labelStyle: TextStyle(
                            color: selected ? Colors.black : Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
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

              // 2-Column "Your recent rotation" Compact Grid (from screenshots)
              if (library.recentSongs.isNotEmpty) ...[
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, 4, 16, 10),
                    child: Text(
                      'Your recent rotation',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverGrid(
                    delegate: SliverChildBuilderDelegate(
                      (context, idx) {
                        final song = library.recentSongs[idx];
                        return GestureDetector(
                          onTap: () => player.playSong(
                            song,
                            contextQueue: library.recentSongs,
                          ),
                          child: Container(
                            decoration: BoxDecoration(
                              color: DhunTheme.surfaceLight,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: const BorderRadius.horizontal(
                                    left: Radius.circular(6),
                                  ),
                                  child: CachedNetworkImage(
                                    imageUrl: song.thumbnailUrl,
                                    width: 54,
                                    height: 54,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: Text(
                                      song.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                      childCount: library.recentSongs.take(6).length,
                    ),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 3.1,
                    ),
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 18)),
              ],

              // Dynamic YouTube Music Home Sections
              if (_loading)
                const SliverFillRemaining(
                  child: Center(
                    child: CircularProgressIndicator(color: DhunTheme.green),
                  ),
                )
              else if (visibleSections.isEmpty)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(
                      child: Text(
                        'Use Search to discover & play millions of songs!',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: DhunTheme.textSecondary),
                      ),
                    ),
                  ),
                )
              else
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, idx) {
                      final section = visibleSections[idx];
                      return _buildSection(context, section);
                    },
                    childCount: visibleSections.length,
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSection(BuildContext context, HomeSection section) {
    final player = context.read<AudioPlayerService>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Text(
            section.title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        SizedBox(
          height: 196,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: section.items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 14),
            itemBuilder: (context, idx) {
              final item = section.items[idx];
              if (item is Artist) {
                return GestureDetector(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ArtistScreen(artistId: item.id),
                    ),
                  ),
                  child: SizedBox(
                    width: 130,
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 62,
                          backgroundImage: item.thumbnailUrl.isNotEmpty
                              ? CachedNetworkImageProvider(item.thumbnailUrl)
                              : null,
                          backgroundColor: DhunTheme.surfaceLight,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              String title = '';
              String subtitle = '';
              String thumb = '';
              VoidCallback onTap = () {};

              if (item is Song) {
                title = item.title;
                subtitle = item.artist;
                thumb = item.thumbnailUrl;
                onTap = () {
                  final songs = section.items.whereType<Song>().toList();
                  player.playSong(item, contextQueue: songs);
                };
              } else if (item is MusicPlaylist) {
                title = item.title;
                subtitle = item.subtitle;
                thumb = item.thumbnailUrl;
                onTap = () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PlaylistScreen(
                          playlistId: item.id,
                          initialPlaylist: item,
                        ),
                      ),
                    );
              }

              return GestureDetector(
                onTap: onTap,
                child: SizedBox(
                  width: 140,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: thumb.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: thumb,
                                width: 140,
                                height: 140,
                                fit: BoxFit.cover,
                              )
                            : Container(
                                width: 140,
                                height: 140,
                                color: DhunTheme.surfaceLight,
                                child: const Icon(Icons.music_note, size: 42),
                              ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 13.5,
                        ),
                      ),
                      if (subtitle.isNotEmpty)
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: DhunTheme.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}
