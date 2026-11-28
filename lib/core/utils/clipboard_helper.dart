import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// Utilitas penyalinan teks ke Clipboard yang aman di APK Android, iOS,
/// maupun Flutter Web (termasuk saat berjalan di dalam iframe/preview yang
/// membatasi izin `navigator.clipboard`).
abstract final class ClipboardHelper {
  /// Menyalin [text] ke Clipboard sistem dengan aman tanpa melempar uncaught
  /// exception. Mengembalikan `true` jika berhasil disalin otomatis, atau
  /// `false` jika diblokir oleh izin browser/iframe.
  static Future<bool> copyText(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      try {
        await HapticFeedback.lightImpact();
      } catch (_) {}
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Menyalin [text] ke Clipboard lalu menampilkan SnackBar konfirmasi.
  /// Bila penyalinan otomatis diblokir oleh iframe/browser, menampilkan dialog
  /// berisi teks yang sudah siap diblok/disalin manual agar tidak pernah gagal
  /// diam-diam.
  static Future<bool> copyWithFeedback(
    BuildContext context, {
    required String text,
    required String successMessage,
    String fallbackTitle = 'Salin Teks Manual',
  }) async {
    final copied = await copyText(text);
    if (!context.mounted) return copied;

    if (copied) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.primaryDark,
            content: Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.accentLight,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(successMessage)),
              ],
            ),
          ),
        );
    } else {
      await showManualCopyDialog(
        context,
        title: fallbackTitle,
        text: text,
      );
    }
    return copied;
  }

  /// Menampilkan dialog teks yang dapat dipilih manual ketika izin Clipboard
  /// browser diblokir oleh lingkungan pratinjau/iframe.
  static Future<void> showManualCopyDialog(
    BuildContext context, {
    required String title,
    required String text,
    String? subtitle,
  }) {
    return showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (subtitle != null && subtitle.isNotEmpty) ...[
                Text(
                  subtitle,
                  style: Theme.of(dialogCtx).textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSoft,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(color: AppColors.border),
                ),
                child: SelectableText(
                  text,
                  style: Theme.of(dialogCtx).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }
}
