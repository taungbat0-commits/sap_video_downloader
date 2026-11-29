import 'dart:io';
import 'package:permission_handler/permission_handler.dart';
import 'package:sap_video_downloader/data/services/ytdlp_channel.dart';

enum StoragePermissionResult {
  granted,
  denied,
  permanentlyDenied,
}

class PermissionService {
  static Future<StoragePermissionResult> ensureStoragePermission() async {
    if (!Platform.isAndroid) return StoragePermissionResult.granted;

    final sdkInt = await YtDlpChannel.getAndroidSdkInt();
    // Android 10+ (API 29+) writes via MediaStore Scoped Storage.
    if (sdkInt >= 29) {
      return StoragePermissionResult.granted;
    }

    final current = await Permission.storage.status;
    if (current.isGranted) {
      return StoragePermissionResult.granted;
    }

    final requested = await Permission.storage.request();
    if (requested.isGranted) {
      return StoragePermissionResult.granted;
    }
    if (requested.isPermanentlyDenied) {
      return StoragePermissionResult.permanentlyDenied;
    }
    return StoragePermissionResult.denied;
  }

  static Future<void> openSettings() async {
    await openAppSettings();
  }
}
