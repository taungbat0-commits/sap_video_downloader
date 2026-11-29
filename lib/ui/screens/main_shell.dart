import 'package:flutter/material.dart';
import 'package:sap_video_downloader/core/theme/theme_controller.dart';
import 'package:sap_video_downloader/ui/screens/settings_screen.dart';
import 'package:sap_video_downloader/ui/widgets/app_header.dart';

class MainShell extends StatefulWidget {
  final ThemeController themeController;

  const MainShell({super.key, required this.themeController});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final screens = [
      const _PlaceholderTab(
        title: 'SAP Downloader',
        subtitle: 'Paste a supported video link to begin',
        icon: Icons.home_rounded,
      ),
      const _PlaceholderTab(
        title: 'Downloads',
        subtitle: 'Active download tasks',
        icon: Icons.download_rounded,
      ),
      const _PlaceholderTab(
        title: 'History',
        subtitle: 'Saved videos and audio files',
        icon: Icons.history_rounded,
      ),
      SettingsScreen(themeController: widget.themeController),
    ];

    return Scaffold(
      body: IndexedStack(index: _index, children: screens),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.downloading_outlined),
            selectedIcon: Icon(Icons.downloading_rounded),
            label: 'Downloads',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_outlined),
            selectedIcon: Icon(Icons.history_rounded),
            label: 'History',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'Settings',
          ),
        ],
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
