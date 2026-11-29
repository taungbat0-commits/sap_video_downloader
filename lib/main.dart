import 'package:flutter/material.dart';
import 'package:sap_video_downloader/core/theme/app_theme.dart';
import 'package:sap_video_downloader/core/theme/theme_controller.dart';
import 'package:sap_video_downloader/ui/screens/main_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final themeController = ThemeController();
  await themeController.load();
  runApp(SapDownloaderApp(themeController: themeController));
}

class SapDownloaderApp extends StatelessWidget {
  final ThemeController themeController;

  const SapDownloaderApp({super.key, required this.themeController});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeController,
      builder: (context, mode, _) {
        return MaterialApp(
          title: 'SAP Downloader',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: mode,
          home: MainShell(themeController: themeController),
        );
      },
    );
  }
}
