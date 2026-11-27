import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Tampilan kosong/elegan saat data belum tersedia atau terjadi error.
class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    super.key,
    required this.title,
    this.message,
    this.icon = Icons.inbox_rounded,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
    this.iconColor = AppColors.primary,
    this.compact = false,
  });

  /// Varian siap pakai untuk menampilkan pesan error + tombol coba lagi.
  factory EmptyStateView.error({
    Key? key,
    required String message,
    VoidCallback? onRetry,
    bool compact = false,
  }) =>
      EmptyStateView(
        key: key,
        title: 'Terjadi Kendala',
        message: message,
        icon: Icons.cloud_off_rounded,
        iconColor: AppColors.danger,
        actionLabel: onRetry == null ? null : 'Coba Lagi',
        actionIcon: Icons.refresh_rounded,
        onAction: onRetry,
        compact: compact,
      );

  final String title;
  final String? message;
  final IconData icon;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;
  final Color iconColor;

  /// Versi ringkas untuk ditempatkan di dalam kartu/section.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final iconBox = compact ? 56.0 : 88.0;

    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(compact ? AppSpacing.lg : AppSpacing.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: iconBox,
                height: iconBox,
                decoration: BoxDecoration(
                  color: AppColors.tint(iconColor, 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: iconBox * 0.48, color: iconColor),
              ),
              SizedBox(height: compact ? AppSpacing.md : AppSpacing.xl),
              Text(
                title,
                textAlign: TextAlign.center,
                style: (compact ? theme.textTheme.titleMedium : theme.textTheme.titleLarge)
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (message != null && message!.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                    height: 1.5,
                  ),
                ),
              ],
              if (actionLabel != null && onAction != null) ...[
                SizedBox(height: compact ? AppSpacing.lg : AppSpacing.xl),
                FilledButton.icon(
                  onPressed: onAction,
                  icon: Icon(actionIcon ?? Icons.add_rounded),
                  label: Text(actionLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
