import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:provider/provider.dart';
import '../services/auth_service.dart';
import '../theme/dhun_theme.dart';

class YouTubeLoginScreen extends StatefulWidget {
  const YouTubeLoginScreen({super.key});

  @override
  State<YouTubeLoginScreen> createState() => _YouTubeLoginScreenState();
}

class _YouTubeLoginScreenState extends State<YouTubeLoginScreen> {
  static const String _loginUrl =
      'https://accounts.google.com/ServiceLogin?service=youtube&uilel=3&passive=true&continue=https%3A%2F%2Fmusic.youtube.com%2F';

  bool _checking = false;
  double _progress = 0;

  Future<void> _captureYouTubeCookies({bool manual = false}) async {
    if (_checking) return;
    _checking = true;
    try {
      final manager = CookieManager.instance();
      final musicCookies =
          await manager.getCookies(url: WebUri('https://music.youtube.com'));
      final ytCookies =
          await manager.getCookies(url: WebUri('https://www.youtube.com'));

      final merged = <String, String>{};
      for (final c in [...ytCookies, ...musicCookies]) {
        merged[c.name] = c.value.toString();
      }

      final sapisid =
          merged['SAPISID'] ?? merged['__Secure-3PAPISID'] ?? '';

      if (sapisid.isNotEmpty && merged.isNotEmpty) {
        final cookieHeader =
            merged.entries.map((e) => '${e.key}=${e.value}').join('; ');
        if (!mounted) return;
        await context.read<AuthService>().saveYouTubeSession(
              cookieHeader: cookieHeader,
              sapisid: sapisid,
            );
        if (mounted) {
          Navigator.of(context).pop(true);
        }
      } else if (manual && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Please finish signing into Google until YouTube Music loads.',
            ),
          ),
        );
      }
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Connect Google Account'),
        backgroundColor: DhunTheme.surface,
        actions: [
          TextButton(
            onPressed: () => _captureYouTubeCookies(manual: true),
            child: const Text(
              'Done',
              style: TextStyle(
                color: DhunTheme.green,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_progress < 1.0)
            LinearProgressIndicator(
              value: _progress,
              minHeight: 2.5,
              color: DhunTheme.green,
              backgroundColor: DhunTheme.surfaceLight,
            ),
          Expanded(
            child: InAppWebView(
              initialUrlRequest: URLRequest(url: WebUri(_loginUrl)),
              initialSettings: InAppWebViewSettings(
                javaScriptEnabled: true,
                thirdPartyCookiesEnabled: true,
                domStorageEnabled: true,
                userAgent:
                    'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/129.0.0.0 Mobile Safari/537.36',
              ),
              onProgressChanged: (_, p) {
                if (mounted) setState(() => _progress = p / 100.0);
              },
              onLoadStop: (_, url) async {
                final u = url?.toString() ?? '';
                if (u.contains('music.youtube.com') &&
                    !u.contains('accounts.google.com')) {
                  await _captureYouTubeCookies();
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}
