import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'screens/auth_screen.dart';
import 'screens/main_shell.dart';
import 'screens/splash_screen.dart';
import 'services/audio_player_service.dart';
import 'services/auth_service.dart';
import 'services/cache_manager.dart';
import 'services/library_service.dart';
import 'services/ytmusic_api.dart';
import 'theme/dhun_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final cache = CacheManager();
  final auth = AuthService();
  final library = LibraryService();

  await Future.wait([
    cache.init(),
    auth.init(),
    library.init(),
  ]);

  final api = YTMusicApi(
    authHeadersProvider: auth.buildYouTubeAuthHeaders,
  );

  final audioHandler = await AudioService.init(
    builder: () => DhunAudioHandler(),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.dhun.app.channel.audio',
      androidNotificationChannelName: 'VYBEON Playback',
      androidNotificationOngoing: true,
    ),
  );

  final playerService = AudioPlayerService(
    handler: audioHandler,
    api: api,
    cache: cache,
    library: library,
  );

  runApp(
    MultiProvider(
      providers: [
        Provider<YTMusicApi>.value(value: api),
        ChangeNotifierProvider<CacheManager>.value(value: cache),
        ChangeNotifierProvider<AuthService>.value(value: auth),
        ChangeNotifierProvider<LibraryService>.value(value: library),
        ChangeNotifierProvider<AudioPlayerService>.value(value: playerService),
      ],
      child: const VybeonApp(),
    ),
  );
}

class VybeonApp extends StatefulWidget {
  const VybeonApp({super.key});

  @override
  State<VybeonApp> createState() => _VybeonAppState();
}

class _VybeonAppState extends State<VybeonApp> {
  bool _splashDone = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _splashDone = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isLoggedIn = context.watch<AuthService>().isLoggedIn;

    return MaterialApp(
      title: 'VYBEON',
      debugShowCheckedModeBanner: false,
      theme: DhunTheme.darkTheme,
      home: !_splashDone
          ? const SplashScreen()
          : (isLoggedIn ? const MainShell() : const AuthScreen()),
    );
  }
}
