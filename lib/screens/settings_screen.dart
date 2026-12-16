import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/auth_service.dart';
import '../services/cache_manager.dart';
import '../services/library_service.dart';
import '../services/ytmusic_api.dart';
import '../theme/dhun_theme.dart';
import 'yt_login_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  String _formatLimit(int mb) {
    if (mb >= 1024) return '${(mb / 1024).toStringAsFixed(0)} GB';
    return '$mb MB';
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final cache = context.watch<CacheManager>();
    final library = context.watch<LibraryService>();

    final cacheUsageRatio = cache.maxCacheBytes > 0
        ? (cache.currentCacheBytes / cache.maxCacheBytes).clamp(0.0, 1.0)
        : 0.0;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Account Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: DhunTheme.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: DhunTheme.green,
                  child: Text(
                    auth.userInitial,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        auth.userName,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (auth.userEmail.isNotEmpty)
                        Text(
                          auth.userEmail,
                          style: const TextStyle(
                            color: DhunTheme.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.pop(context);
                    auth.signOut();
                  },
                  child: const Text(
                    'Log out',
                    style: TextStyle(color: Colors.redAccent),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),
          // YouTube Music Google Connection Card
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: DhunTheme.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  auth.hasYouTubeSession
                      ? Icons.verified_user
                      : Icons.play_circle_outline,
                  color: auth.hasYouTubeSession
                      ? DhunTheme.green
                      : DhunTheme.textSecondary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Google / YouTube Music',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        auth.hasYouTubeSession
                            ? 'Connected (Direct YouTube streaming active)'
                            : 'Not connected — connect for personalized feed',
                        style: const TextStyle(
                          color: DhunTheme.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    if (auth.hasYouTubeSession) {
                      await auth.disconnectYouTube();
                    } else {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const YouTubeLoginScreen(),
                        ),
                      );
                    }
                  },
                  child: Text(
                    auth.hasYouTubeSession ? 'Disconnect' : 'Connect',
                    style: TextStyle(
                      color: auth.hasYouTubeSession
                          ? Colors.redAccent
                          : DhunTheme.green,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),
          const Text(
            'Audio Quality',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: DhunTheme.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: AudioQuality.values.map((q) {
                final label = switch (q) {
                  AudioQuality.low => 'Low (Data Saver)',
                  AudioQuality.medium => 'Normal (Balanced)',
                  AudioQuality.high => 'High (Best Quality)',
                };
                return RadioListTile<AudioQuality>(
                  title: Text(label),
                  value: q,
                  groupValue: library.audioQuality,
                  activeColor: DhunTheme.green,
                  onChanged: (val) {
                    if (val != null) library.setAudioQuality(val);
                  },
                );
              }).toList(),
            ),
          ),

          const SizedBox(height: 24),
          const Text(
            'Storage & Music Cache',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: DhunTheme.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Cached Music',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      '${CacheManager.formatBytes(cache.currentCacheBytes)} / ${_formatLimit(cache.maxCacheMb)}',
                      style: const TextStyle(
                        color: DhunTheme.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: cacheUsageRatio,
                    minHeight: 6,
                    backgroundColor: DhunTheme.surfaceLight,
                    valueColor:
                        const AlwaysStoppedAnimation<Color>(DhunTheme.green),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Offline Downloads',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      CacheManager.formatBytes(cache.currentDownloadsBytes),
                      style: const TextStyle(
                        color: DhunTheme.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                const Divider(height: 28, color: DhunTheme.divider),
                const Text(
                  'Max Cache Size Limit',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Older cached tracks are automatically removed when this limit is reached.',
                  style: TextStyle(
                    color: DhunTheme.textSecondary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: CacheManager.availableCacheLimitsMb.map((mb) {
                    final selected = cache.maxCacheMb == mb;
                    return ChoiceChip(
                      label: Text(_formatLimit(mb)),
                      selected: selected,
                      selectedColor: DhunTheme.green,
                      backgroundColor: DhunTheme.surfaceLight,
                      labelStyle: TextStyle(
                        color: selected ? Colors.black : Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                      side: BorderSide.none,
                      showCheckmark: false,
                      onSelected: (_) => cache.setMaxCacheMb(mb),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await cache.clearCache();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Music cache cleared')),
                        );
                      }
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white24),
                    ),
                    icon: const Icon(Icons.cleaning_services_outlined),
                    label: const Text('Clear Music Cache'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
