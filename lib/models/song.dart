class Song {
  final String id;
  final String title;
  final String artist;
  final String? artistId;
  final String? album;
  final String? albumId;
  final String thumbnailUrl;
  final Duration duration;
  final bool isExplicit;

  const Song({
    required this.id,
    required this.title,
    required this.artist,
    this.artistId,
    this.album,
    this.albumId,
    required this.thumbnailUrl,
    this.duration = Duration.zero,
    this.isExplicit = false,
  });

  String get highResThumbnail {
    if (thumbnailUrl.contains('lh3.googleusercontent.com') ||
        thumbnailUrl.contains('ytimg.com')) {
      return thumbnailUrl
          .replaceAll(RegExp(r'=w\d+-h\d+[^&]*'), '=w544-h544-l90-rj')
          .replaceAll('hqdefault.jpg', 'maxresdefault.jpg');
    }
    return thumbnailUrl;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'artistId': artistId,
        'album': album,
        'albumId': albumId,
        'thumbnailUrl': thumbnailUrl,
        'durationMs': duration.inMilliseconds,
        'isExplicit': isExplicit,
      };

  factory Song.fromJson(Map<String, dynamic> json) => Song(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? 'Unknown Title',
        artist: json['artist'] as String? ?? 'Unknown Artist',
        artistId: json['artistId'] as String?,
        album: json['album'] as String?,
        albumId: json['albumId'] as String?,
        thumbnailUrl: json['thumbnailUrl'] as String? ?? '',
        duration: Duration(milliseconds: json['durationMs'] as int? ?? 0),
        isExplicit: json['isExplicit'] as bool? ?? false,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is Song && other.id == id);

  @override
  int get hashCode => id.hashCode;
}
