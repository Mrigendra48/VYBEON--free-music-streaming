import 'song.dart';

class MusicPlaylist {
  final String id;
  final String title;
  final String subtitle;
  final String thumbnailUrl;
  final List<Song> songs;
  final bool isAlbum;
  final bool isUserCreated;

  const MusicPlaylist({
    required this.id,
    required this.title,
    this.subtitle = '',
    required this.thumbnailUrl,
    this.songs = const [],
    this.isAlbum = false,
    this.isUserCreated = false,
  });

  MusicPlaylist copyWith({
    String? id,
    String? title,
    String? subtitle,
    String? thumbnailUrl,
    List<Song>? songs,
    bool? isAlbum,
    bool? isUserCreated,
  }) {
    return MusicPlaylist(
      id: id ?? this.id,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      songs: songs ?? this.songs,
      isAlbum: isAlbum ?? this.isAlbum,
      isUserCreated: isUserCreated ?? this.isUserCreated,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'subtitle': subtitle,
        'thumbnailUrl': thumbnailUrl,
        'songs': songs.map((s) => s.toJson()).toList(),
        'isAlbum': isAlbum,
        'isUserCreated': isUserCreated,
      };

  factory MusicPlaylist.fromJson(Map<String, dynamic> json) => MusicPlaylist(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? 'Untitled Playlist',
        subtitle: json['subtitle'] as String? ?? '',
        thumbnailUrl: json['thumbnailUrl'] as String? ?? '',
        songs: (json['songs'] as List<dynamic>?)
                ?.map((e) => Song.fromJson(e as Map<String, dynamic>))
                .toList() ??
            [],
        isAlbum: json['isAlbum'] as bool? ?? false,
        isUserCreated: json['isUserCreated'] as bool? ?? false,
      );
}
