import 'playlist.dart';
import 'song.dart';

class Artist {
  final String id;
  final String name;
  final String thumbnailUrl;
  final String? monthlyListeners;
  final String? description;
  final List<Song> topSongs;
  final List<MusicPlaylist> albums;

  const Artist({
    required this.id,
    required this.name,
    required this.thumbnailUrl,
    this.monthlyListeners,
    this.description,
    this.topSongs = const [],
    this.albums = const [],
  });
}

class BrowseCategory {
  final String title;
  final String params;
  final int colorValue;

  const BrowseCategory({
    required this.title,
    required this.params,
    required this.colorValue,
  });
}

class HomeSection {
  final String title;
  final List<dynamic> items; // Song, MusicPlaylist, or Artist

  const HomeSection({
    required this.title,
    required this.items,
  });
}
