import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/artist.dart';
import '../models/playlist.dart';
import '../models/song.dart';
import '../services/library_service.dart';
import '../services/ytmusic_api.dart';
import '../theme/dhun_theme.dart';
import '../widgets/song_tile.dart';
import 'artist_screen.dart';
import 'playlist_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  bool _searching = false;
  bool _hasSearched = false;
  List<Song> _songs = [];
  List<MusicPlaylist> _playlists = [];
  List<Artist> _artists = [];
  List<String> _suggestions = [];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _runSearch(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _searching = true;
      _hasSearched = true;
      _suggestions = [];
    });

    final api = context.read<YTMusicApi>();
    final library = context.read<LibraryService>();
    await library.addSearchHistory(q);

    try {
      final results = await api.searchAll(q);
      if (mounted) {
        setState(() {
          _songs = (results['songs'] ?? []).cast<Song>();
          _playlists = (results['playlists'] ?? []).cast<MusicPlaylist>();
          _artists = (results['artists'] ?? []).cast<Artist>();
          _searching = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _onQueryChanged(String val) async {
    if (val.trim().isEmpty) {
      setState(() {
        _hasSearched = false;
        _suggestions = [];
      });
      return;
    }
    final api = context.read<YTMusicApi>();
    final s = await api.getSearchSuggestions(val);
    if (mounted && _controller.text.isNotEmpty && !_searching) {
      setState(() => _suggestions = s.take(6).toList());
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<YTMusicApi>();
    final library = context.watch<LibraryService>();
    final categories = api.getDefaultBrowseCategories();

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Text(
              'Search',
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          // White Spotify-style search bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              height: 46,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
              ),
              child: TextField(
                controller: _controller,
                style: const TextStyle(
                  color: Colors.black,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
                textInputAction: TextInputAction.search,
                onChanged: _onQueryChanged,
                onSubmitted: _runSearch,
                decoration: InputDecoration(
                  hintText: 'What do you want to listen to?',
                  hintStyle: const TextStyle(color: Colors.black54),
                  prefixIcon: const Icon(Icons.search, color: Colors.black87),
                  suffixIcon: _controller.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, color: Colors.black87),
                          onPressed: () {
                            _controller.clear();
                            setState(() {
                              _hasSearched = false;
                              _suggestions = [];
                            });
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 11),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          Expanded(
            child: _searching
                ? const Center(
                    child: CircularProgressIndicator(color: DhunTheme.green),
                  )
                : _hasSearched
                    ? _buildResults()
                    : _suggestions.isNotEmpty
                        ? _buildSuggestions()
                        : _buildBrowseAll(categories, library),
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestions() {
    return ListView.builder(
      itemCount: _suggestions.length,
      itemBuilder: (ctx, idx) {
        final s = _suggestions[idx];
        return ListTile(
          leading: const Icon(Icons.search, color: DhunTheme.textSecondary),
          title: Text(s, style: const TextStyle(color: Colors.white)),
          onTap: () {
            _controller.text = s;
            _runSearch(s);
          },
        );
      },
    );
  }

  Widget _buildBrowseAll(
    List<BrowseCategory> categories,
    LibraryService library,
  ) {
    return CustomScrollView(
      slivers: [
        if (library.recentSearches.isNotEmpty) ...[
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                'Recent searches',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (ctx, idx) {
                final q = library.recentSearches[idx];
                return ListTile(
                  leading: const Icon(Icons.history,
                      color: DhunTheme.textSecondary),
                  title: Text(q, style: const TextStyle(color: Colors.white)),
                  trailing: IconButton(
                    icon: const Icon(Icons.close,
                        color: DhunTheme.textSecondary, size: 18),
                    onPressed: () => library.removeSearchHistory(q),
                  ),
                  onTap: () {
                    _controller.text = q;
                    _runSearch(q);
                  },
                );
              },
              childCount: library.recentSearches.take(4).length,
            ),
          ),
        ],
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Text(
              'Browse all',
              style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          sliver: SliverGrid(
            delegate: SliverChildBuilderDelegate(
              (ctx, idx) {
                final cat = categories[idx];
                return GestureDetector(
                  onTap: () {
                    _controller.text = cat.params;
                    _runSearch(cat.params);
                  },
                  child: Container(
                    decoration: BoxDecoration(
                      color: Color(cat.colorValue),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    padding: const EdgeInsets.all(14),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: Text(
                        cat.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                );
              },
              childCount: categories.length,
            ),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.75,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildResults() {
    if (_songs.isEmpty && _artists.isEmpty && _playlists.isEmpty) {
      return const Center(
        child: Text(
          'No results found',
          style: TextStyle(color: DhunTheme.textSecondary),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (_artists.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 6),
            child: Text(
              'Artists',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          ..._artists.take(3).map(
                (a) => ListTile(
                  leading: CircleAvatar(
                    radius: 24,
                    backgroundImage: a.thumbnailUrl.isNotEmpty
                        ? CachedNetworkImageProvider(a.thumbnailUrl)
                        : null,
                    backgroundColor: DhunTheme.surfaceLight,
                  ),
                  title: Text(a.name),
                  subtitle: Text(a.monthlyListeners ?? 'Artist'),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ArtistScreen(artistId: a.id),
                    ),
                  ),
                ),
              ),
        ],
        if (_songs.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              'Songs',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          ..._songs.map((s) => SongTile(song: s, contextQueue: _songs)),
        ],
        if (_playlists.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Text(
              'Albums & Playlists',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          ..._playlists.map(
            (p) => ListTile(
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: p.thumbnailUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: p.thumbnailUrl,
                        width: 48,
                        height: 48,
                        fit: BoxFit.cover,
                      )
                    : Container(
                        width: 48,
                        height: 48,
                        color: DhunTheme.surfaceLight,
                        child: const Icon(Icons.album),
                      ),
              ),
              title: Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(p.subtitle, maxLines: 1),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PlaylistScreen(
                    playlistId: p.id,
                    initialPlaylist: p,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
