import 'package:sap_video_downloader/data/services/ytdlp_channel.dart';
import 'package:shared_preferences/shared_preferences.dart';

class EnginePrefs {
  static const _kAria2c = 'engine_use_aria2c';
  static const _kAuto = 'engine_auto_update';
  static const _kChan = 'engine_update_channel';
  static const _kLast = 'engine_last_update_ms';
  static bool _busy = false;

  static Future<bool> getUseAria2c() async =>
      (await SharedPreferences.getInstance()).getBool(_kAria2c) ?? true;
  static Future<void> setUseAria2c(bool v) async =>
      (await SharedPreferences.getInstance()).setBool(_kAria2c, v);

  static Future<bool> getAutoUpdate() async =>
      (await SharedPreferences.getInstance()).getBool(_kAuto) ?? true;
  static Future<void> setAutoUpdate(bool v) async =>
      (await SharedPreferences.getInstance()).setBool(_kAuto, v);

  static Future<String> getUpdateChannel() async =>
      (await SharedPreferences.getInstance()).getString(_kChan) ?? 'nightly';
  static Future<void> setUpdateChannel(String v) async =>
      (await SharedPreferences.getInstance()).setString(_kChan, v);

  static Future<DateTime?> getLastUpdatedAt() async {
    final ms = (await SharedPreferences.getInstance()).getInt(_kLast);
    return (ms != null && ms > 0) ? DateTime.fromMillisecondsSinceEpoch(ms) : null;
  }

  static Future<YtDlpUpdateResult> updateNow({String? channel}) async {
    final res = await YtDlpChannel.updateYtDlp(
      channel: channel ?? await getUpdateChannel(),
    );
    if (res.isSuccess) {
      await (await SharedPreferences.getInstance())
          .setInt(_kLast, DateTime.now().millisecondsSinceEpoch);
    }
    return res;
  }

  static Future<YtDlpUpdateResult?> runAutoUpdateIfDue() async {
    if (_busy || !(await getAutoUpdate())) return null;
    final last = await getLastUpdatedAt();
    if (last != null && DateTime.now().difference(last) < const Duration(hours: 24)) {
      return null;
    }
    _busy = true;
    try {
      return await updateNow();
    } catch (_) {
      return null;
    } finally {
      _busy = false;
    }
  }
}
