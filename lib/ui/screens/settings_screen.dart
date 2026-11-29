import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sap_video_downloader/core/theme/theme_controller.dart';
import 'package:sap_video_downloader/data/services/ytdlp_channel.dart';
import 'package:sap_video_downloader/ui/widgets/app_header.dart';
import 'package:sap_video_downloader/ui/widgets/engine_settings_card.dart';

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

  Future<void> _copyTelegram(BuildContext context) async {
    await Clipboard.setData(const ClipboardData(text: '@ngashein528'));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Copied @ngashein528 to clipboard'),
        duration: Duration(seconds: 2),
      ),
    );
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
                              showSelectedIcon: false,
                              style: const ButtonStyle(
                                visualDensity: VisualDensity.compact,
                                padding: WidgetStatePropertyAll(
                                  EdgeInsets.symmetric(horizontal: 6),
                                ),
                                textStyle: WidgetStatePropertyAll(
                                  TextStyle(fontSize: 13),
                                ),
                              ),
                              segments: const [
                                ButtonSegment(
                                  value: ThemeMode.system,
                                  label: Text(
                                    'System',
                                    maxLines: 1,
                                    softWrap: false,
                                  ),
                                  icon: Icon(
                                    Icons.brightness_auto_rounded,
                                    size: 18,
                                  ),
                                ),
                                ButtonSegment(
                                  value: ThemeMode.light,
                                  label: Text(
                                    'Light',
                                    maxLines: 1,
                                    softWrap: false,
                                  ),
                                  icon: Icon(
                                    Icons.light_mode_rounded,
                                    size: 18,
                                  ),
                                ),
                                ButtonSegment(
                                  value: ThemeMode.dark,
                                  label: Text(
                                    'Dark',
                                    maxLines: 1,
                                    softWrap: false,
                                  ),
                                  icon: Icon(
                                    Icons.dark_mode_rounded,
                                    size: 18,
                                  ),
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
                      title: Text('ShweDL'),
                      subtitle: Text('v1.0.0 • Standalone Engine'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 14, 16, 4),
                      child: Text(
                        'Developer Info',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const ListTile(
                      leading: Icon(Icons.person_rounded),
                      title: Text('Developer'),
                      subtitle: Text('NgaShein'),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.send_rounded),
                      title: const Text('Telegram'),
                      subtitle: const Text('@ngashein528'),
                      trailing: IconButton(
                        tooltip: 'Copy username',
                        icon: const Icon(Icons.copy_rounded, size: 20),
                        onPressed: () => _copyTelegram(context),
                      ),
                      onTap: () => _copyTelegram(context),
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
