import 'package:flutter/material.dart';

class VpnNoticeBanner extends StatelessWidget {
  final String url;
  const VpnNoticeBanner({super.key, required this.url});

  @override
  Widget build(BuildContext context) {
    final u = url.toLowerCase();
    final isYt = u.contains('youtube.com') || u.contains('youtu.be');
    final isFb = u.contains('facebook.com') || u.contains('fb.watch') || u.contains('fb.com');

    if (!isYt && !isFb) return const SizedBox.shrink();

    final color = isYt ? const Color(0xFFD97706) : const Color(0xFF2563EB);
    final bg = isYt ? const Color(0xFFFFFBEB) : const Color(0xFFEFF6FF);
    final icon = isYt ? Icons.vpn_key_off_rounded : Icons.vpn_lock_rounded;
    final title = isYt
        ? 'YouTube အတွက် VPN ခဏပိတ်ပြီး ဆွဲပေးပါ'
        : 'Facebook အတွက် VPN ဖွင့်ပြီး ဆွဲပေးပါ';
    final sub = isYt
        ? 'VPN ဖွင့်ထားပါက Login error တက်နိုင်ပါသည်'
        : 'VPN ခံထားမှ Video Fetch နှင့် Download ရပါမည်';

    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: color)),
                  const SizedBox(height: 2),
                  Text(sub, style: TextStyle(fontSize: 11.5, color: color.withValues(alpha: 0.85))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
