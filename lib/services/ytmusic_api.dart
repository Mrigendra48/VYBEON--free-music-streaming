import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../models/artist.dart';
import '../models/playlist.dart';
import '../models/song.dart';

enum AudioQuality { low, medium, high }

class AudioStreamResult {
  final String url;
  final Map<String, String> headers;
  const AudioStreamResult({required this.url, this.headers = const {}});
}

class YTMusicApi {
  static const String _baseUrl = 'https://music.youtube.com/youtubei/v1';
  static const Map<String, dynamic> _clientContext = {
    'context': {
      'client': {
        'clientName': 'WEB_REMIX',
        'clientVersion': '1.20241118.01.00',
        'hl': 'en',
        'gl': 'IN',
      }
    }
  };

  final http.Client _http = http.Client();
  final YoutubeExplode _ytExplode = YoutubeExplode();
  Map<String, String> Function()? authHeadersProvider;

  YTMusicApi({this.authHeadersProvider});

  Map<String, String> get _headers {
    final auth = authHeadersProvider?.call() ?? const {};
    return {
      'Content-Type': 'application/json',
      'User-Agent':
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/129.0.0.0 Safari/537.36',
      'Origin': 'https://music.youtube.com',
      'Referer': 'https://music.youtube.com/',
      ...auth,
    };
  }

  Future<Map<String, dynamic>> _post(
    String endpoint,
    Map<String, dynamic> body,
  ) async {
    final uri = Uri.parse('$_baseUrl/$endpoint?prettyPrint=false');
    final payload = {..._clientContext, ...body};
    final res = await _http
        .post(uri, headers: _headers, body: jsonEncode(payload))
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) {
      throw Exception('YT Music API error: ${res.statusCode}');
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  // ---------------------------------------------------------------------------
  // HOME FEED
  // ---------------------------------------------------------------------------
  Future<List<HomeSection>> getHomeFeed() async {
    try {
      final data = await _post('browse', {'browseId': 'FEmusic_home'});
      final sections = <HomeSection>[];

      final tabs = data['contents']?['singleColumnBrowseResultsRenderer']
          ?['tabs'] as List<dynamic>?;
      final sectionContents = tabs?[0]?['tabRenderer']?['content']
          ?['sectionListRenderer']?['contents'] as List<dynamic>?;

      if (sectionContents == null) return _fallbackHomeSections();

      for (final sec in sectionContents) {
        final carousel = sec['musicCarouselShelfRenderer'] as Map<String, dynamic>?;
        if (carousel == null) continue;

        final headerTitle = _extractText(
          carousel['header']?['musicCarouselShelfBasicHeaderRenderer']?['title'],
        );
        if (headerTitle.isEmpty) continue;

        final rawItems = carousel['contents'] as List<dynamic>? ?? [];
        final parsedItems = <dynamic>[];

        for (final item in rawItems) {
          final twoRow = item['musicTwoRowItemRenderer'] as Map<String, dynamic>?;
          final respItem =
              item['musicResponsiveListItemRenderer'] as Map<String, dynamic>?;

          if (twoRow != null) {
            final parsed = _parseTwoRowItem(twoRow);
            if (parsed != null) parsedItems.add(parsed);
          } else if (respItem != null) {
            final song = _parseResponsiveSong(respItem);
            if (song != null) parsedItems.add(song);
          }
        }

        if (parsedItems.isNotEmpty) {
          sections.add(HomeSection(title: headerTitle, items: parsedItems));
        }
      }

      return sections.isNotEmpty ? sections : _fallbackHomeSections();
    } catch (_) {
      return _fallbackHomeSections();
    }
  }

  List<HomeSection> _fallbackHomeSections() {
    // Minimal fallback if offline or rate-limited; replaced as soon as search/home loads
    return const [];
  }

  // ---------------------------------------------------------------------------
  // SEARCH
  // ---------------------------------------------------------------------------
  Future<List<String>> getSearchSuggestions(String query) async {
    if (query.trim().isEmpty) return [];
    try {
      final data = await _post('music/get_search_suggestions', {'input': query});
      final contents = data['contents'] as List<dynamic>? ?? [];
      final suggestions = <String>[];
      for (final section in contents) {
        final items = section['searchSuggestionsSectionRenderer']?['contents']
                as List<dynamic>? ??
            [];
        for (final item in items) {
          final runs = item['searchSuggestionRenderer']?['suggestion']?['runs']
              as List<dynamic>?;
          if (runs != null) {
            suggestions.add(runs.map((r) => r['text'] ?? '').join());
          }
        }
      }
      return suggestions;
    } catch (_) {
      return [];
    }
  }

  Future<Map<String, List<dynamic>>> searchAll(String query) async {
    final songs = <Song>[];
    final playlists = <MusicPlaylist>[];
    final artists = <Artist>[];

    final data = await _post('search', {'query': query});
    final tabs = data['contents']?['tabbedSearchResultsRenderer']?['tabs']
        as List<dynamic>?;
    final sections = tabs?[0]?['tabRenderer']?['content']
        ?['sectionListRenderer']?['contents'] as List<dynamic>?;

    if (sections == null) {
      return {'songs': songs, 'playlists': playlists, 'artists': artists};
    }

    for (final sec in sections) {
      final shelf = sec['musicShelfRenderer'] as Map<String, dynamic>?;
      final cardShelf = sec['musicCardShelfRenderer'] as Map<String, dynamic>?;

      if (cardShelf != null) {
        final topTitle = _extractText(cardShelf['title']);
        final topSubtitle = _extractText(cardShelf['subtitle']);
        final thumb = _extractThumb(cardShelf['thumbnail']);
        final nav = cardShelf['title']?['runs']?[0]?['navigationEndpoint'];
        final videoId = nav?['watchEndpoint']?['videoId'] as String?;
        final browseId = nav?['browseEndpoint']?['browseId'] as String?;

        if (videoId != null) {
          final subParts = topSubtitle
              .split('•')
              .map((e) => e.trim())
              .where((p) =>
                  p.isNotEmpty &&
                  p != 'Song' &&
                  p != 'Video' &&
                  !RegExp(r'^\d+:\d+$').hasMatch(p))
              .toList();
          songs.add(Song(
            id: videoId,
            title: topTitle,
            artist: subParts.isNotEmpty ? subParts.first : 'Unknown Artist',
            thumbnailUrl: thumb,
          ));
        } else if (browseId != null && browseId.startsWith('UC')) {
          artists.add(Artist(
            id: browseId,
            name: topTitle,
            thumbnailUrl: thumb,
            monthlyListeners: topSubtitle,
          ));
        } else if (browseId != null) {
          playlists.add(MusicPlaylist(
            id: browseId,
            title: topTitle,
            subtitle: topSubtitle,
            thumbnailUrl: thumb,
          ));
        }
      }

      if (shelf != null) {
        final contents = shelf['contents'] as List<dynamic>? ?? [];
        for (final item in contents) {
          final resp = item['musicResponsiveListItemRenderer']
              as Map<String, dynamic>?;
          if (resp == null) continue;

          final nav = resp['navigationEndpoint'] as Map<String, dynamic>?;
          final browseId = nav?['browseEndpoint']?['browseId'] as String?;

          if (browseId != null && browseId.startsWith('UC')) {
            final name = _extractFlexColumnText(resp, 0);
            final sub = _extractFlexColumnText(resp, 1);
            artists.add(Artist(
              id: browseId,
              name: name,
              thumbnailUrl: _extractThumb(resp['thumbnail']),
              monthlyListeners: sub,
            ));
          } else if (browseId != null &&
              (browseId.startsWith('MPRE') ||
                  browseId.startsWith('VL') ||
                  browseId.startsWith('PL'))) {
            playlists.add(MusicPlaylist(
              id: browseId,
              title: _extractFlexColumnText(resp, 0),
              subtitle: _extractFlexColumnText(resp, 1),
              thumbnailUrl: _extractThumb(resp['thumbnail']),
              isAlbum: browseId.startsWith('MPRE'),
            ));
          } else {
            final song = _parseResponsiveSong(resp);
            if (song != null) songs.add(song);
          }
        }
      }
    }

    return {'songs': songs, 'playlists': playlists, 'artists': artists};
  }

  // ---------------------------------------------------------------------------
  // PLAYLIST / ALBUM DETAILS
  // ---------------------------------------------------------------------------
  Future<MusicPlaylist> getPlaylistDetails(String browseId) async {
    final normalizedId =
        browseId.startsWith('PL') ? 'VL$browseId' : browseId;
    final data = await _post('browse', {'browseId': normalizedId});

    String title = 'Playlist';
    String subtitle = '';
    String thumb = '';
    final songs = <Song>[];

    // Header
    final twoCol = data['contents']?['twoColumnBrowseResultsRenderer']
        as Map<String, dynamic>?;
    final header = data['header']?['musicDetailHeaderRenderer'] ??
        twoCol?['tabs']?[0]?['tabRenderer']?['content']
                ?['sectionListRenderer']?['contents']?[0]
            ?['musicResponsiveHeaderRenderer'];

    if (header is Map<String, dynamic>) {
      title = _extractText(header['title']);
      subtitle = _extractText(header['subtitle']);
      thumb = _extractThumb(header['thumbnail']);
    }

    final secondaryContents = twoCol?['secondaryContents']
            ?['sectionListRenderer']?['contents'] as List<dynamic>? ??
        data['contents']?['singleColumnBrowseResultsRenderer']?['tabs']?[0]
            ?['tabRenderer']?['content']?['sectionListRenderer']?['contents']
            as List<dynamic>?;

    if (secondaryContents != null) {
      for (final sec in secondaryContents) {
        final shelf = sec['musicPlaylistShelfRenderer'] ?? sec['musicShelfRenderer'];
        if (shelf is Map<String, dynamic>) {
          final items = shelf['contents'] as List<dynamic>? ?? [];
          for (final item in items) {
            final resp = item['musicResponsiveListItemRenderer']
                as Map<String, dynamic>?;
            if (resp != null) {
              final song = _parseResponsiveSong(
                resp,
                fallbackThumb: thumb,
                fallbackAlbum: title,
              );
              if (song != null) songs.add(song);
            }
          }
        }
      }
    }

    return MusicPlaylist(
      id: browseId,
      title: title,
      subtitle: subtitle,
      thumbnailUrl: thumb,
      songs: songs,
      isAlbum: browseId.startsWith('MPRE'),
    );
  }

  // ---------------------------------------------------------------------------
  // ARTIST DETAILS
  // ---------------------------------------------------------------------------
  Future<Artist> getArtistDetails(String browseId) async {
    final data = await _post('browse', {'browseId': browseId});
    final header = data['header']?['musicImmersiveHeaderRenderer'] ??
        data['header']?['musicVisualHeaderRenderer'] ??
        {};

    final name = _extractText(header['title']);
    final desc = _extractText(header['description']);
    final listeners = _extractText(header['monthlyListenerCount']) .isNotEmpty
        ? _extractText(header['monthlyListenerCount'])
        : _extractText(header['subscriptionButton']?['subscribeButtonRenderer']
            ?['subscriberCountText']);
    final thumb = _extractThumb(header['thumbnail']);

    final topSongs = <Song>[];
    final albums = <MusicPlaylist>[];

    final sections = data['contents']?['singleColumnBrowseResultsRenderer']
            ?['tabs']?[0]?['tabRenderer']?['content']?['sectionListRenderer']
        ?['contents'] as List<dynamic>?;

    if (sections != null) {
      for (final sec in sections) {
        final shelf = sec['musicShelfRenderer'] as Map<String, dynamic>?;
        final carousel =
            sec['musicCarouselShelfRenderer'] as Map<String, dynamic>?;

        if (shelf != null) {
          final items = shelf['contents'] as List<dynamic>? ?? [];
          for (final item in items) {
            final resp = item['musicResponsiveListItemRenderer']
                as Map<String, dynamic>?;
            if (resp != null) {
              final song = _parseResponsiveSong(resp, fallbackArtist: name);
              if (song != null) topSongs.add(song);
            }
          }
        }

        if (carousel != null) {
          final items = carousel['contents'] as List<dynamic>? ?? [];
          for (final item in items) {
            final twoRow =
                item['musicTwoRowItemRenderer'] as Map<String, dynamic>?;
            if (twoRow != null) {
              final parsed = _parseTwoRowItem(twoRow);
              if (parsed is MusicPlaylist) albums.add(parsed);
            }
          }
        }
      }
    }

    return Artist(
      id: browseId,
      name: name.isNotEmpty ? name : 'Artist',
      thumbnailUrl: thumb,
      monthlyListeners: listeners.isNotEmpty ? listeners : null,
      description: desc.isNotEmpty ? desc : null,
      topSongs: topSongs,
      albums: albums,
    );
  }

  // ---------------------------------------------------------------------------
  // UP NEXT / RADIO & LYRICS
  // ---------------------------------------------------------------------------
  Future<List<Song>> getUpNext(String videoId) async {
    try {
      final data = await _post('next', {
        'videoId': videoId,
        'playlistId': 'RDAMVM$videoId',
      });
      final tabs = data['contents']?['singleColumnMusicWatchNextResultsRenderer']
              ?['tabbedRenderer']?['watchNextTabbedResultsRenderer']?['tabs']
          as List<dynamic>?;

      final queueItems = tabs?[0]?['tabRenderer']?['content']
              ?['musicQueueRenderer']?['content']?['playlistPanelRenderer']
          ?['contents'] as List<dynamic>?;

      if (queueItems == null) return [];
      final songs = <Song>[];
      for (final item in queueItems) {
        final panel = item['playlistPanelVideoRenderer'] as Map<String, dynamic>?;
        if (panel == null) continue;
        final id = panel['videoId'] as String?;
        if (id == null || id == videoId) continue;

        songs.add(Song(
          id: id,
          title: _extractText(panel['title']),
          artist: _extractText(panel['shortBylineText']),
          thumbnailUrl: _extractThumb(panel['thumbnail']),
          duration: _parseDuration(_extractText(panel['lengthText'])),
        ));
      }
      return songs;
    } catch (_) {
      return [];
    }
  }

  Future<String?> getLyrics(String videoId) async {
    try {
      final nextData = await _post('next', {'videoId': videoId});
      final tabs = nextData['contents']
                  ?['singleColumnMusicWatchNextResultsRenderer']
              ?['tabbedRenderer']?['watchNextTabbedResultsRenderer']?['tabs']
          as List<dynamic>?;
      if (tabs == null || tabs.length < 2) return null;

      final lyricsBrowseId = tabs[1]?['tabRenderer']?['endpoint']
          ?['browseEndpoint']?['browseId'] as String?;
      if (lyricsBrowseId == null) return null;

      final lyricsData = await _post('browse', {'browseId': lyricsBrowseId});
      final section = lyricsData['contents']?['sectionListRenderer']
          ?['contents']?[0]?['musicDescriptionShelfRenderer'];
      final text = _extractText(section?['description']);
      return text.isNotEmpty ? text : null;
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // AUDIO STREAM EXTRACTION
  // ---------------------------------------------------------------------------
  Future<String> getAudioStreamUrl(
    String videoId, {
    String? title,
    String? artist,
    AudioQuality quality = AudioQuality.high,
  }) async {
    final result = await getAudioStreamResult(
      videoId,
      title: title,
      artist: artist,
      quality: quality,
    );
    return result.url;
  }

  Future<AudioStreamResult?> getBackupAudioStream(
    String videoId, {
    AudioQuality quality = AudioQuality.high,
  }) async {
    // 1. Try IOS HLS manifest (.m3u8) which ExoPlayer plays natively
    try {
      const userAgent =
          'com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X)';
      final res = await _http
          .post(
            Uri.parse(
                'https://www.youtube.com/youtubei/v1/player?prettyPrint=false'),
            headers: {
              'Content-Type': 'application/json',
              'User-Agent': userAgent,
            },
            body: jsonEncode({
              'context': {'client': _playerClients.first},
              'videoId': videoId,
              'contentCheckOk': true,
              'racyCheckOk': true,
            }),
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final hlsUrl = data['streamingData']?['hlsManifestUrl'] as String?;
        if (hlsUrl != null && hlsUrl.isNotEmpty) {
          return AudioStreamResult(
            url: hlsUrl,
            headers: const {'User-Agent': userAgent},
          );
        }
      }
    } catch (_) {}

    // 2. Try YoutubeExplode 3.1.0
    try {
      final manifest = await _ytExplode.videos.streams
          .getManifest(
            videoId,
            ytClients: [
              YoutubeApiClient.ios,
              YoutubeApiClient.androidVr,
              YoutubeApiClient.tv,
            ],
          )
          .timeout(const Duration(seconds: 8));
      final audioStreams = manifest.audioOnly.toList()
        ..sort((a, b) =>
            a.bitrate.bitsPerSecond.compareTo(b.bitrate.bitsPerSecond));
      if (audioStreams.isNotEmpty) {
        final chosen = switch (quality) {
          AudioQuality.low => audioStreams.first,
          AudioQuality.medium => audioStreams[audioStreams.length ~/ 2],
          AudioQuality.high => audioStreams.last,
        };
        return AudioStreamResult(url: chosen.url.toString());
      }
    } catch (_) {}
    return null;
  }

  Future<AudioStreamResult> getAudioStreamResult(
    String videoId, {
    String? title,
    String? artist,
    AudioQuality quality = AudioQuality.high,
  }) async {
    // 1. Primary: Strict title+artist verified direct AAC/MP4 stream (~0.3s, HTTP 206)
    if (title != null && title.trim().isNotEmpty) {
      try {
        final direct = await _fetchStrictSaavnStream(title, artist, quality);
        if (direct != null) return direct;
      } catch (_) {}
    }

    // 2. Fallback: Direct YouTube IOS 20.10.4 (proxied via LocalStreamProxy to avoid 403)
    for (final client in _playerClients) {
      try {
        final result = await _fetchInnertubeStream(videoId, client, quality);
        if (result != null) return result;
      } catch (_) {}
    }

    // 3. Fallback: YoutubeExplode 3.1.0
    try {
      final manifest = await _ytExplode.videos.streams
          .getManifest(
            videoId,
            ytClients: [
              YoutubeApiClient.ios,
              YoutubeApiClient.androidVr,
              YoutubeApiClient.tv,
            ],
          )
          .timeout(const Duration(seconds: 8));
      final mp4Streams = manifest.audioOnly
          .where((s) => s.container.name.toLowerCase() == 'mp4')
          .toList()
        ..sort((a, b) =>
            a.bitrate.bitsPerSecond.compareTo(b.bitrate.bitsPerSecond));
      final audioStreams = mp4Streams.isNotEmpty
          ? mp4Streams
          : (manifest.audioOnly.toList()
            ..sort((a, b) =>
                a.bitrate.bitsPerSecond.compareTo(b.bitrate.bitsPerSecond)));

      if (audioStreams.isNotEmpty) {
        final chosen = switch (quality) {
          AudioQuality.low => audioStreams.first,
          AudioQuality.medium => audioStreams[audioStreams.length ~/ 2],
          AudioQuality.high => audioStreams.last,
        };
        return AudioStreamResult(url: chosen.url.toString());
      }
    } catch (_) {}

    throw Exception('No playable audio stream found for $videoId');
  }

  Future<AudioStreamResult?> _fetchStrictSaavnStream(
    String title,
    String? artist,
    AudioQuality quality,
  ) async {
    final cleanTitle = title
        .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), ' ')
        .split(RegExp(r'\||•'))
        .first
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleanTitle.isEmpty) return null;

    final cleanArtist = (artist ?? '').split(',').first.trim();
    final hasArtist = cleanArtist.isNotEmpty &&
        cleanArtist != 'Unknown Artist' &&
        !RegExp(r'^\d+:\d+$').hasMatch(cleanArtist);
    final query = hasArtist ? '$cleanTitle $cleanArtist' : cleanTitle;

    final searchUri = Uri.parse(
      'https://www.jiosaavn.com/api.php?__call=search.getResults&_format=json&_marker=0&api_version=4&ctx=web6dot0&q=${Uri.encodeQueryComponent(query)}&n=5&p=1',
    );
    final searchRes = await _http.get(
      searchUri,
      headers: {'User-Agent': 'Mozilla/5.0'},
    ).timeout(const Duration(seconds: 8));

    if (searchRes.statusCode != 200) return null;
    final searchJson = jsonDecode(searchRes.body) as Map<String, dynamic>;
    final results = searchJson['results'] as List<dynamic>? ?? [];
    if (results.isEmpty) return null;

    final bestMatch = _pickStrictSaavnMatch(
      results,
      cleanTitle,
      hasArtist ? cleanArtist : '',
    );
    if (bestMatch == null) return null;

    final encUrl = bestMatch['more_info']?['encrypted_media_url'] as String?;
    if (encUrl == null || encUrl.isEmpty) return null;

    final bitrate = switch (quality) {
      AudioQuality.low => '96',
      AudioQuality.medium => '160',
      AudioQuality.high => '320',
    };

    final tokenUri = Uri.parse(
      'https://www.jiosaavn.com/api.php?__call=song.generateAuthToken&url=${Uri.encodeQueryComponent(encUrl)}&bitrate=$bitrate&api_version=4&_format=json&ctx=web6dot0&_marker=0',
    );
    final tokenRes = await _http.get(
      tokenUri,
      headers: {'User-Agent': 'Mozilla/5.0'},
    ).timeout(const Duration(seconds: 8));

    if (tokenRes.statusCode != 200) return null;
    final tokenJson = jsonDecode(tokenRes.body) as Map<String, dynamic>;
    final authUrl = tokenJson['auth_url'] as String?;
    if (authUrl == null || authUrl.isEmpty) return null;

    final directUrl = authUrl
        .replaceFirst('web.saavncdn.com', 'aac.saavncdn.com')
        .split('?')
        .first;
    return AudioStreamResult(url: directUrl);
  }

  Map<String, dynamic>? _pickStrictSaavnMatch(
    List<dynamic> results,
    String targetTitle,
    String targetArtist,
  ) {
    Set<String> tokenize(String s) {
      return s
          .toLowerCase()
          .replaceAll('&quot;', '"')
          .replaceAll('&amp;', '&')
          .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
          .split(RegExp(r'\s+'))
          .where((w) => w.length >= 2)
          .toSet();
    }

    final targetWords = tokenize(targetTitle);
    final artistWords = tokenize(targetArtist);
    if (targetWords.isEmpty) return null;

    for (final raw in results) {
      if (raw is! Map<String, dynamic>) continue;
      final candidateTitle = (raw['title'] as String? ?? '')
          .replaceAll('&quot;', '"')
          .replaceAll('&amp;', '&');
      final candidateWords = tokenize(candidateTitle);
      if (candidateWords.isEmpty) continue;

      final titleOverlap = targetWords.intersection(candidateWords).length;
      if (titleOverlap / targetWords.length < 0.7) continue;

      // Require artist match too whenever artist is known so wrong songs never play
      if (artistWords.isNotEmpty) {
        final subWords = tokenize(raw['subtitle'] as String? ?? '');
        if (artistWords.intersection(subWords).isEmpty) continue;
      }

      return raw;
    }
    return null;
  }

  static const List<Map<String, dynamic>> _playerClients = [
    {
      'clientName': 'IOS',
      'clientVersion': '20.10.4',
      'deviceMake': 'Apple',
      'deviceModel': 'iPhone16,2',
      'osName': 'iPhone',
      'osVersion': '18.3.2.22D82',
      'hl': 'en',
      'gl': 'IN',
    },
  ];

  Future<AudioStreamResult?> _fetchInnertubeStream(
    String videoId,
    Map<String, dynamic> client,
    AudioQuality quality,
  ) async {
    const userAgent =
        'com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X)';

    final uri = Uri.parse(
      'https://www.youtube.com/youtubei/v1/player?prettyPrint=false',
    );
    final res = await _http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'User-Agent': userAgent,
          },
          body: jsonEncode({
            'context': {'client': client},
            'videoId': videoId,
            'contentCheckOk': true,
            'racyCheckOk': true,
          }),
        )
        .timeout(const Duration(seconds: 12));

    if (res.statusCode != 200) return null;
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final streamingData = data['streamingData'] as Map<String, dynamic>?;
    if (streamingData == null) return null;

    final formats = (streamingData['adaptiveFormats'] as List<dynamic>?) ?? [];

    // Prefer audio/mp4 (itag 140/139) for rock-solid ExoPlayer compatibility
    final mp4Audio = formats.where((f) {
      final mime = (f['mimeType'] as String? ?? '');
      final url = (f['url'] as String? ?? '');
      return mime.startsWith('audio/mp4') && url.isNotEmpty;
    }).toList();

    final audioFormats = mp4Audio.isNotEmpty
        ? mp4Audio
        : formats.where((f) {
            final mime = (f['mimeType'] as String? ?? '');
            final url = (f['url'] as String? ?? '');
            return mime.startsWith('audio/') && url.isNotEmpty;
          }).toList();

    if (audioFormats.isNotEmpty) {
      audioFormats.sort((a, b) {
        final ba = (a['bitrate'] as int?) ?? 0;
        final bb = (b['bitrate'] as int?) ?? 0;
        return ba.compareTo(bb);
      });

      final chosenUrl = switch (quality) {
        AudioQuality.low => audioFormats.first['url'] as String,
        AudioQuality.medium =>
          audioFormats[audioFormats.length ~/ 2]['url'] as String,
        AudioQuality.high => audioFormats.last['url'] as String,
      };

      return AudioStreamResult(
        url: chosenUrl,
        headers: const {'User-Agent': userAgent},
      );
    }

    final hlsUrl = streamingData['hlsManifestUrl'] as String?;
    if (hlsUrl != null && hlsUrl.isNotEmpty) {
      return AudioStreamResult(
        url: hlsUrl,
        headers: const {'User-Agent': userAgent},
      );
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // BROWSE CATEGORIES (Spotify-style colorful tiles)
  // ---------------------------------------------------------------------------
  List<BrowseCategory> getDefaultBrowseCategories() {
    return const [
      BrowseCategory(title: 'Bollywood', params: 'Bollywood hits', colorValue: 0xFFE13300),
      BrowseCategory(title: 'Pop', params: 'Top Pop hits', colorValue: 0xFF1E3264),
      BrowseCategory(title: 'Punjabi', params: 'Punjabi hits', colorValue: 0xFF8D67AB),
      BrowseCategory(title: 'Hip-Hop', params: 'Hip Hop hits', colorValue: 0xFFBA5D07),
      BrowseCategory(title: 'Chill', params: 'Chill lofi music', colorValue: 0xFF0D73EC),
      BrowseCategory(title: 'Workout', params: 'Workout motivation', colorValue: 0xFF777777),
      BrowseCategory(title: 'Indie', params: 'Indie India', colorValue: 0xFFE91429),
      BrowseCategory(title: 'Romance', params: 'Romantic songs', colorValue: 0xFFE61E32),
      BrowseCategory(title: 'Party', params: 'Party dance hits', colorValue: 0xFF503750),
      BrowseCategory(title: 'Devotional', params: 'Sufi devotional', colorValue: 0xFF148A08),
      BrowseCategory(title: 'K-Pop', params: 'K-Pop hits', colorValue: 0xFFBC5900),
      BrowseCategory(title: 'Rock', params: 'Classic Rock', colorValue: 0xFF477D95),
    ];
  }

  // ---------------------------------------------------------------------------
  // HELPERS
  // ---------------------------------------------------------------------------
  dynamic _parseTwoRowItem(Map<String, dynamic> item) {
    final title = _extractText(item['title']);
    final subtitle = _extractText(item['subtitle']);
    final thumb = _extractThumb(item['thumbnailRenderer']);
    final nav = item['navigationEndpoint'] as Map<String, dynamic>?;
    final videoId = nav?['watchEndpoint']?['videoId'] as String?;
    final browseId = nav?['browseEndpoint']?['browseId'] as String?;

    if (videoId != null) {
      return Song(
        id: videoId,
        title: title,
        artist: subtitle.replaceAll('Song • ', '').trim(),
        thumbnailUrl: thumb,
      );
    }
    if (browseId != null) {
      if (browseId.startsWith('UC')) {
        return Artist(
          id: browseId,
          name: title,
          thumbnailUrl: thumb,
          monthlyListeners: subtitle,
        );
      }
      return MusicPlaylist(
        id: browseId,
        title: title,
        subtitle: subtitle,
        thumbnailUrl: thumb,
        isAlbum: browseId.startsWith('MPRE'),
      );
    }
    return null;
  }

  Song? _parseResponsiveSong(
    Map<String, dynamic> resp, {
    String? fallbackThumb,
    String? fallbackArtist,
    String? fallbackAlbum,
  }) {
    final title = _extractFlexColumnText(resp, 0);
    if (title.isEmpty) return null;

    String? videoId = resp['playlistItemData']?['videoId'] as String?;
    videoId ??= resp['overlay']?['musicItemThumbnailOverlayRenderer']?['content']
            ?['musicPlayButtonRenderer']?['playNavigationEndpoint']
        ?['watchEndpoint']?['videoId'] as String?;
    videoId ??= resp['flexColumns']?[0]?['musicResponsiveListItemFlexColumnRenderer']
            ?['text']?['runs']?[0]?['navigationEndpoint']?['watchEndpoint']
        ?['videoId'] as String?;

    if (videoId == null || videoId.isEmpty) return null;

    final col1 = _extractFlexColumnText(resp, 1);
    final parts = col1.split('•').map((e) => e.trim()).toList();
    String artist = fallbackArtist ?? 'Unknown Artist';
    Duration duration = Duration.zero;

    if (parts.isNotEmpty) {
      // Filter out type labels like "Song", "Video"
      final filtered = parts
          .where((p) =>
              p != 'Song' &&
              p != 'Video' &&
              !RegExp(r'^\d+:\d+$').hasMatch(p))
          .toList();
      if (filtered.isNotEmpty) artist = filtered.first;

      for (final p in parts) {
        if (RegExp(r'^\d+:\d+$').hasMatch(p)) {
          duration = _parseDuration(p);
        }
      }
    }

    final thumb = _extractThumb(resp['thumbnail']);
    return Song(
      id: videoId,
      title: title,
      artist: artist,
      album: fallbackAlbum,
      thumbnailUrl: thumb.isNotEmpty ? thumb : (fallbackThumb ?? ''),
      duration: duration,
    );
  }

  String _extractFlexColumnText(Map<String, dynamic> resp, int index) {
    final cols = resp['flexColumns'] as List<dynamic>?;
    if (cols == null || index >= cols.length) return '';
    return _extractText(
      cols[index]?['musicResponsiveListItemFlexColumnRenderer']?['text'],
    );
  }

  String _extractText(dynamic node) {
    if (node is! Map<String, dynamic>) return '';
    if (node['simpleText'] is String) return node['simpleText'] as String;
    final runs = node['runs'] as List<dynamic>?;
    if (runs == null) return '';
    return runs.map((r) => r['text']?.toString() ?? '').join().trim();
  }

  String _extractThumb(dynamic node) {
    if (node is! Map<String, dynamic>) return '';
    final list = node['musicThumbnailRenderer']?['thumbnail']?['thumbnails']
            as List<dynamic>? ??
        node['thumbnails'] as List<dynamic>?;
    if (list == null || list.isEmpty) return '';
    return (list.last['url'] as String?) ?? '';
  }

  Duration _parseDuration(String text) {
    final parts = text.split(':').map((e) => int.tryParse(e) ?? 0).toList();
    if (parts.length == 2) {
      return Duration(minutes: parts[0], seconds: parts[1]);
    } else if (parts.length == 3) {
      return Duration(hours: parts[0], minutes: parts[1], seconds: parts[2]);
    }
    return Duration.zero;
  }

  void dispose() {
    _http.close();
    _ytExplode.close();
  }
}
