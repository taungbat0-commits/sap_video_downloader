import 'dart:async';
import 'package:flutter/material.dart';
import 'package:sap_video_downloader/core/theme/theme_controller.dart';
import 'package:sap_video_downloader/core/utils/permission_service.dart';
import 'package:sap_video_downloader/data/models/media_info.dart';
import 'package:sap_video_downloader/data/services/download_manager.dart';
import 'package:sap_video_downloader/data/services/engine_prefs.dart';
import 'package:sap_video_downloader/data/services/history_controller.dart';
import 'package:sap_video_downloader/ui/screens/downloads_screen.dart';
import 'package:sap_video_downloader/ui/screens/history_screen.dart';
import 'package:sap_video_downloader/ui/screens/home_screen.dart';
import 'package:sap_video_downloader/ui/screens/settings_screen.dart';

class MainShell extends StatefulWidget {
  final ThemeController themeController;

  const MainShell({super.key, required this.themeController});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late final HistoryController _historyController;
  late final DownloadManager _downloadManager;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _historyController = HistoryController()..load();
    _downloadManager = DownloadManager(
      onTaskCompleted: _historyController.addFromTask,
    );
    unawaited(EnginePrefs.runAutoUpdateIfDue());
  }

  @override
  void dispose() {
    _downloadManager.dispose();
    _historyController.dispose();
    super.dispose();
  }

  Future<void> _handleDownloadRequest(MediaInfo info, MediaFormat format) async {
    final perm = await PermissionService.ensureStoragePermission();
    if (!mounted) return;

    if (perm != StoragePermissionResult.granted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Storage permission is required to save downloads.',
          ),
          action: perm == StoragePermissionResult.permanentlyDenied
              ? SnackBarAction(
                  label: 'Settings',
                  onPressed: PermissionService.openSettings,
                )
              : null,
        ),
      );
      return;
    }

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
      HistoryScreen(historyController: _historyController),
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
