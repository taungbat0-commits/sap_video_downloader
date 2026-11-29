import 'package:sap_video_downloader/ui/widgets/engine_settings_card.dart';
import 'package:flutter/material.dart';
import 'package:sap_video_downloader/core/theme/theme_controller.dart';
import 'package:sap_video_downloader/data/services/ytdlp_channel.dart';
import 'package:sap_video_downloader/ui/widgets/app_header.dart';

class SettingsScreen extends StatefulWidget {
  final ThemeController themeController;

  const SettingsScreen({super.key, required this.themeController});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  EngineStatus? _status;
  bool _checking = false;

  Future<void> _checkEngine() async {
    if (_checking) return;
    setState(() => _checking = true);
    final status = await YtDlpChannel.initEngine();
    if (!mounted) return;
    setState(() {
      _status = status;
      _checking = false;
    });
  }

  String _engineSubtitle() {
    if (_checking) return 'Checking yt-dlp & FFmpeg...';
    final s = _status;
    if (s == null) return 'Tap to verify yt-dlp & FFmpeg engine';
    if (!s.initialized) return 'Error: ${s.error ?? "Initialization failed"}';
    final ff = s.ffmpegReady ? 'FFmpeg Ready' : 'FFmpeg Unavailable';
    return 'yt-dlp ${s.version} • $ff';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const AppHeader(
          title: 'Settings',
          subtitle: 'Appearance & engine preferences',
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
      const EngineSettingsCard(),
      const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Theme Mode',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ValueListenableBuilder<ThemeMode>(
                        valueListenable: widget.themeController,
                        builder: (context, mode, _) {
                          return SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<ThemeMode>(
                              segments: const [
                                ButtonSegment(
                                  value: ThemeMode.system,
                                  label: Text('System'),
                                  icon: Icon(Icons.brightness_auto_rounded),
                                ),
                                ButtonSegment(
                                  value: ThemeMode.light,
                                  label: Text('Light'),
                                  icon: Icon(Icons.light_mode_rounded),
                                ),
                                ButtonSegment(
                                  value: ThemeMode.dark,
                                  label: Text('Dark'),
                                  icon: Icon(Icons.dark_mode_rounded),
                                ),
                              ],
                              selected: {mode},
                              onSelectionChanged: (set) {
                                widget.themeController.setTheme(set.first);
                              },
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.memory_rounded),
                      title: const Text('Extraction Engine'),
                      subtitle: Text(_engineSubtitle()),
                      trailing: _checking
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded),
                      onTap: _checkEngine,
                    ),
                    const Divider(height: 1),
                    const ListTile(
                      leading: Icon(Icons.folder_rounded),
                      title: Text('Download Location'),
                      subtitle: Text('Movies/Downloader'),
                    ),
                    const Divider(height: 1),
                    const ListTile(
                      leading: Icon(Icons.info_outline_rounded),
                      title: Text('SAP Downloader'),
                      subtitle: Text('v1.0.0 • Standalone Engine'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
