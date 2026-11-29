import 'package:flutter/material.dart';
import 'package:sap_video_downloader/data/services/engine_prefs.dart';
import 'package:sap_video_downloader/data/services/ytdlp_channel.dart';

class EngineSettingsCard extends StatefulWidget {
  const EngineSettingsCard({super.key});

  @override
  State<EngineSettingsCard> createState() => _EngineSettingsCardState();
}

class _EngineSettingsCardState extends State<EngineSettingsCard> {
  EngineStatus? _status;
  bool _loading = true;
  bool _useAria2c = true;
  bool _autoUpdate = true;
  String _channel = 'nightly';
  DateTime? _lastUpdated;
  bool _updating = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final aria = await EnginePrefs.getUseAria2c();
    final auto = await EnginePrefs.getAutoUpdate();
    final chan = await EnginePrefs.getUpdateChannel();
    final last = await EnginePrefs.getLastUpdatedAt();
    final st = await YtDlpChannel.initEngine();
    if (!mounted) return;
    setState(() {
      _useAria2c = aria;
      _autoUpdate = auto;
      _channel = chan;
      _lastUpdated = last;
      _status = st;
      _loading = false;
    });
  }

  Future<void> _updateNow() async {
    if (_updating) return;
    setState(() => _updating = true);
    final res = await EnginePrefs.updateNow(channel: _channel);
    final last = await EnginePrefs.getLastUpdatedAt();
    final st = await YtDlpChannel.initEngine();
    if (!mounted) return;
    setState(() {
      _updating = false;
      _lastUpdated = last;
      _status = st;
    });
    final msg = res.isUpdated
        ? 'Updated yt-dlp to ${res.version}'
        : res.isAlreadyLatest
            ? 'Already latest (${res.version})'
            : 'Update failed: ${res.error ?? res.status}';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String _fmtDate(DateTime? dt) {
    if (dt == null) return 'Never';
    final p = (int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${p(dt.month)}-${p(dt.day)} ${p(dt.hour)}:${p(dt.minute)}';
  }

  Widget _pill(String label, bool ok) {
    final c = ok ? const Color(0xFF10B981) : Theme.of(context).colorScheme.error;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.withValues(alpha: 0.35)),
      ),
      child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = _status;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Download Engine & Updates',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            if (_loading)
              const LinearProgressIndicator()
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _pill(st?.initialized == true ? 'yt-dlp ${st!.version}' : 'yt-dlp Error', st?.initialized == true),
                  _pill(st?.ffmpegReady == true ? 'FFmpeg Ready' : 'FFmpeg Off', st?.ffmpegReady == true),
                  _pill(st?.aria2cReady == true ? 'aria2c Ready' : 'aria2c Off', st?.aria2cReady == true),
                ],
              ),
            const Divider(height: 22),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Turbo Download (aria2c)'),
              subtitle: const Text('8x multi-connection speed boost'),
              value: _useAria2c,
              onChanged: (v) async {
                setState(() => _useAria2c = v);
                await EnginePrefs.setUseAria2c(v);
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Auto-Update yt-dlp (24h)'),
              subtitle: Text('Last check: ${_fmtDate(_lastUpdated)}'),
              value: _autoUpdate,
              onChanged: (v) async {
                setState(() => _autoUpdate = v);
                await EnginePrefs.setAutoUpdate(v);
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Text('Channel', style: TextStyle(fontWeight: FontWeight.w600)),
                const Spacer(),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'nightly', label: Text('Nightly')),
                    ButtonSegment(value: 'stable', label: Text('Stable')),
                  ],
                  selected: {_channel},
                  onSelectionChanged: (s) async {
                    setState(() => _channel = s.first);
                    await EnginePrefs.setUpdateChannel(s.first);
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _updating ? null : _updateNow,
                icon: _updating
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.system_update_rounded, size: 18),
                label: Text(_updating ? 'Updating yt-dlp...' : 'Update yt-dlp Now'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
