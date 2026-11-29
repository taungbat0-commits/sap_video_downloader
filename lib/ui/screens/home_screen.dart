import 'package:sap_video_downloader/ui/widgets/vpn_notice_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sap_video_downloader/core/theme/app_theme.dart';
import 'package:sap_video_downloader/core/utils/platform_detector.dart';
import 'package:sap_video_downloader/data/engines/extraction_coordinator.dart';
import 'package:sap_video_downloader/data/engines/extraction_engine.dart';
import 'package:sap_video_downloader/data/models/media_info.dart';
import 'package:sap_video_downloader/data/models/platform_info.dart';
import 'package:sap_video_downloader/ui/screens/video_preview_screen.dart';
import 'package:sap_video_downloader/ui/widgets/app_header.dart';
import 'package:sap_video_downloader/ui/widgets/gradient_button.dart';

class HomeScreen extends StatefulWidget {
  final Future<void> Function(MediaInfo info, MediaFormat format)?
      onDownloadRequested;

  const HomeScreen({super.key, this.onDownloadRequested});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final TextEditingController _urlController = TextEditingController();
  final ExtractionCoordinator _coordinator = ExtractionCoordinator();

  String? _clipboardUrl;
  String? _dismissedUrl;
  String? _errorText;
  String? _extractionError;
  PlatformInfo? _detectedPlatform;
  bool _isAnalyzing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkClipboard());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _urlController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkClipboard();
    }
  }

  void _updateDetection(String raw) {
    if (raw.trim().isEmpty) {
      _detectedPlatform = null;
      return;
    }
    final info = PlatformDetector.detect(raw);
    _detectedPlatform = info.isSupported ? info : null;
  }

  Future<void> _checkClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final found = PlatformDetector.extractUrl(data?.text ?? '');
      if (!mounted) return;

      final currentInput = _urlController.text.trim();
      if (found != null && found != _dismissedUrl && found != currentInput) {
        setState(() => _clipboardUrl = found);
      } else {
        setState(() => _clipboardUrl = null);
      }
    } catch (_) {
      // Clipboard access may be restricted when app is not focused.
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final raw = data?.text ?? '';
    final found = PlatformDetector.extractUrl(raw);
    if (!mounted) return;

    if (found != null) {
      _applyUrl(found);
    } else if (raw.trim().isNotEmpty) {
      _applyUrl(raw.trim());
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Clipboard is empty')),
      );
    }
  }

  void _applyUrl(String url) {
    setState(() {
      _urlController.text = url;
      _urlController.selection = TextSelection.fromPosition(
        TextPosition(offset: url.length),
      );
      _clipboardUrl = null;
      _errorText = null;
      _extractionError = null;
      _updateDetection(url);
    });
  }

  void _clearUrl() {
    setState(() {
      _urlController.clear();
      _detectedPlatform = null;
      _errorText = null;
      _extractionError = null;
    });
  }

  Future<void> _onAnalyzePressed() async {
    if (_isAnalyzing) return;
    FocusScope.of(context).unfocus();
    final info = PlatformDetector.detect(_urlController.text);

    if (!info.isSupported) {
      setState(() {
        _detectedPlatform = null;
        _errorText = 'Please enter a valid http:// or https:// video URL';
        _extractionError = null;
      });
      return;
    }

    setState(() {
      _urlController.text = info.normalizedUrl;
      _detectedPlatform = info;
      _errorText = null;
      _extractionError = null;
      _isAnalyzing = true;
    });

    try {
      final mediaInfo = await _coordinator.extract(info);
      if (!mounted) return;
      setState(() => _isAnalyzing = false);

      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => VideoPreviewScreen(
            mediaInfo: mediaInfo,
            onDownload: widget.onDownloadRequested,
          ),
        ),
      );
    } on ExtractionException catch (e) {
      if (!mounted) return;
      setState(() {
        _isAnalyzing = false;
        _extractionError = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isAnalyzing = false;
        _extractionError = 'Unexpected error: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      children: [
        const AppHeader(
          title: 'SAP Downloader',
          subtitle: 'Paste a supported video link to download',
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: _clipboardUrl == null
                    ? const SizedBox.shrink()
                    : _ClipboardBanner(
                        url: _clipboardUrl!,
                        onUse: () => _applyUrl(_clipboardUrl!),
                        onDismiss: () {
                          setState(() {
                            _dismissedUrl = _clipboardUrl;
                            _clipboardUrl = null;
                          });
                        },
                      ),
              ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'Video Link',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            child: _detectedPlatform == null
                                ? const SizedBox.shrink()
                                : _DetectedBadge(info: _detectedPlatform!),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _urlController,
                        keyboardType: TextInputType.url,
                        textInputAction: TextInputAction.go,
                        onSubmitted: (_) => _onAnalyzePressed(),
                        onChanged: (value) {
                          setState(() {
                            _errorText = null;
                            _extractionError = null;
                            _updateDetection(value);
                          });
                        },
                        decoration: InputDecoration(
                          hintText: 'https://...',
                          errorText: _errorText,
                          prefixIcon: Icon(
                            _detectedPlatform?.icon ?? Icons.link_rounded,
                            color: _detectedPlatform?.color ?? colorScheme.primary,
                          ),
                          suffixIcon: _urlController.text.isNotEmpty
                              ? IconButton(
                                  tooltip: 'Clear',
                                  icon: const Icon(Icons.close_rounded),
                                  onPressed: _clearUrl,
                                )
                              : IconButton(
                                  tooltip: 'Paste',
                                  icon: const Icon(Icons.content_paste_rounded),
                                  onPressed: _pasteFromClipboard,
                                ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          OutlinedButton.icon(
                            onPressed: _isAnalyzing ? null : _pasteFromClipboard,
                            icon: const Icon(Icons.content_paste_rounded, size: 18),
                            label: const Text('Paste'),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: GradientButton(
                              label: _isAnalyzing ? 'Analyzing...' : 'Fetch Video',
                              icon: Icons.search_rounded,
                              isLoading: _isAnalyzing,
                              onPressed: _onAnalyzePressed,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (_extractionError != null) ...[
                const SizedBox(height: 12),
                _ErrorBanner(
                  message: _extractionError!,
                  onDismiss: () => setState(() => _extractionError = null),
                ),
              ],
              const SizedBox(height: 16),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _urlController,
                builder: (_, v, __) => VpnNoticeBanner(url: v.text),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  'Supported Sources',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 10),
              const Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _PlatformChip(
                    label: 'TikTok',
                    icon: Icons.music_note_rounded,
                    color: Color(0xFFEC4899),
                  ),
                  _PlatformChip(
                    label: 'Facebook',
                    icon: Icons.facebook_rounded,
                    color: Color(0xFF2563EB),
                  ),
                  _PlatformChip(
                    label: 'YouTube',
                    icon: Icons.play_circle_fill_rounded,
                    color: Color(0xFFEF4444),
                  ),
                  _PlatformChip(
                    label: 'Instagram',
                    icon: Icons.camera_alt_rounded,
                    color: Color(0xFF9333EA),
                  ),
                  _PlatformChip(
                    label: 'MP4 / MP3',
                    icon: Icons.audio_file_rounded,
                    color: Color(0xFF0EA5E9),
                  ),
                  _PlatformChip(
                    label: 'Other Web',
                    icon: Icons.public_rounded,
                    color: Color(0xFF10B981),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;
  final VoidCallback onDismiss;

  const _ErrorBanner({required this.message, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: errorColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: errorColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, color: errorColor, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 13, color: errorColor),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            icon: Icon(Icons.close_rounded, size: 18, color: errorColor),
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}

class _DetectedBadge extends StatelessWidget {
  final PlatformInfo info;

  const _DetectedBadge({required this.info});

  @override
  Widget build(BuildContext context) {
    return Container(
      key: ValueKey(info.platform),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: info.color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: info.color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(info.icon, size: 14, color: info.color),
          const SizedBox(width: 5),
          Text(
            info.name,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: info.color,
            ),
          ),
        ],
      ),
    );
  }
}

class _ClipboardBanner extends StatelessWidget {
  final String url;
  final VoidCallback onUse;
  final VoidCallback onDismiss;

  const _ClipboardBanner({
    required this.url,
    required this.onUse,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.purple.withValues(alpha: 0.14),
            AppColors.blue.withValues(alpha: 0.14),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.purple.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.auto_awesome_rounded, color: AppColors.purple, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Link detected in clipboard',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                Text(
                  url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).textTheme.bodySmall?.color,
                  ),
                ),
              ],
            ),
          ),
          TextButton(onPressed: onUse, child: const Text('Paste')),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close_rounded, size: 18),
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}

class _PlatformChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;

  const _PlatformChip({
    required this.label,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
