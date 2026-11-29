import 'package:flutter/material.dart';
import 'package:sap_video_downloader/core/theme/theme_controller.dart';
import 'package:sap_video_downloader/data/models/media_info.dart';
import 'package:sap_video_downloader/data/services/download_manager.dart';
import 'package:sap_video_downloader/ui/screens/downloads_screen.dart';
import 'package:sap_video_downloader/ui/screens/home_screen.dart';
import 'package:sap_video_downloader/ui/screens/settings_screen.dart';
import 'package:sap_video_downloader/ui/widgets/app_header.dart';

class MainShell extends StatefulWidget {
  final ThemeController themeController;

  const MainShell({super.key, required this.themeController});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late final DownloadManager _downloadManager;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _downloadManager = DownloadManager();
  }

  @override
  void dispose() {
    _downloadManager.dispose();
    super.dispose();
  }

  Future<void> _handleDownloadRequest(MediaInfo info, MediaFormat format) async {
    await _downloadManager.enqueue(info, format);
    if (!mounted) return;
    await Navigator.of(context).maybePop();
    if (!mounted) return;
    setState(() => _index = 1);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Download started: ${info.title}')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      HomeScreen(onDownloadRequested: _handleDownloadRequest),
      DownloadsScreen(downloadManager: _downloadManager),
      const _PlaceholderTab(
        title: 'History',
        subtitle: 'Saved videos and audio files',
        icon: Icons.history_rounded,
      ),
      SettingsScreen(themeController: widget.themeController),
    ];

    return Scaffold(
      body: IndexedStack(index: _index, children: screens),
      bottomNavigationBar: ListenableBuilder(
        listenable: _downloadManager,
        builder: (context, _) {
          final active = _downloadManager.activeCount;
          return NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() => _index = i),
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Home',
              ),
              NavigationDestination(
                icon: Badge.count(
                  isLabelVisible: active > 0,
                  count: active,
                  child: const Icon(Icons.downloading_outlined),
                ),
                selectedIcon: Badge.count(
                  isLabelVisible: active > 0,
                  count: active,
                  child: const Icon(Icons.downloading_rounded),
                ),
                label: 'Downloads',
              ),
              const NavigationDestination(
                icon: Icon(Icons.history_outlined),
                selectedIcon: Icon(Icons.history_rounded),
                label: 'History',
              ),
              const NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings_rounded),
                label: 'Settings',
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PlaceholderTab extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;

  const _PlaceholderTab({
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AppHeader(title: title, subtitle: subtitle),
        Expanded(
          child: Center(
            child: Icon(
              icon,
              size: 64,
              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.35),
            ),
          ),
        ),
      ],
    );
  }
}
