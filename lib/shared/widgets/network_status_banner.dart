import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/network_health_monitor.dart';
import '../providers/realtime_provider.dart';

/// Banner ramah berbahasa Indonesia yang muncul otomatis saat koneksi internet
/// terputus atau mengalami timeout, dan memberi notifikasi saat pulih kembali.
class NetworkStatusBanner extends ConsumerStatefulWidget {
  const NetworkStatusBanner({
    super.key,
    required this.child,
    this.onRetry,
  });

  final Widget child;
  final Future<void> Function()? onRetry;

  @override
  ConsumerState<NetworkStatusBanner> createState() =>
      _NetworkStatusBannerState();
}

class _NetworkStatusBannerState extends ConsumerState<NetworkStatusBanner> {
  bool _isRetrying = false;

  Future<void> _handleRetry() async {
    if (_isRetrying) return;
    setState(() => _isRetrying = true);
    try {
      if (widget.onRetry != null) {
        await widget.onRetry!();
      } else {
        NetworkHealthMonitor.instance.reportOnline();
      }
    } catch (_) {
      // Status jaringan tetap dikelola oleh NetworkHealthMonitor.
    } finally {
      if (mounted) setState(() => _isRetrying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<NetworkHealthState>>(
      networkHealthProvider,
      (previous, next) {
        final prev = previous?.valueOrNull;
        final curr = next.valueOrNull;
        if (prev != null &&
            prev != NetworkHealthState.online &&
            curr == NetworkHealthState.online &&
            mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(
                content: Text('Koneksi internet kembali terhubung.'),
                backgroundColor: AppColors.success,
                duration: Duration(seconds: 2),
              ),
            );
        }
      },
    );

    final state =
        ref.watch(networkHealthProvider).valueOrNull ?? NetworkHealthState.online;
    final isHealthy = state == NetworkHealthState.online;

    final (bgColor, icon, message) = switch (state) {
      NetworkHealthState.offline => (
          AppColors.danger,
          Icons.wifi_off_rounded,
          'Koneksi internet terputus. Periksa jaringan Anda.',
        ),
      NetworkHealthState.timeout => (
          AppColors.warning,
          Icons.schedule_send_rounded,
          'Koneksi ke server lambat (timeout). Silakan coba lagi.',
        ),
      NetworkHealthState.online => (
          AppColors.success,
          Icons.wifi_rounded,
          '',
        ),
    };

    return Column(
      children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: isHealthy
              ? const SizedBox.shrink()
              : Material(
                  color: bgColor,
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.xs,
                      ),
                      child: Row(
                        children: [
                          Icon(icon, color: Colors.white, size: 18),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              message,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium
                                  ?.copyWith(color: Colors.white),
                            ),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.white,
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: _isRetrying ? null : _handleRetry,
                            child: _isRetrying
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Coba Lagi'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
        Expanded(child: widget.child),
      ],
    );
  }
}
