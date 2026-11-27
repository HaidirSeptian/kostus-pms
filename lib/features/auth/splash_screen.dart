import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Tampilan pembuka mewah bergaya Modern Minimalist Hospitality yang tampil
/// selama pengecekan sesi & profil akun Supabase berlangsung.
class SplashScreen extends StatelessWidget {
  const SplashScreen({
    super.key,
    this.statusText = 'Menyiapkan ruang kerja Anda...',
  });

  final String statusText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.primaryDark,
              AppColors.primary,
              Color(0xFF144E4F),
            ],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xl,
              vertical: AppSpacing.xxl,
            ),
            child: Column(
              children: [
                const Spacer(flex: 2),
                // Bingkai logo elegan beraksen Warm Champagne Gold
                Container(
                  width: 112,
                  height: 112,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: AppColors.accent.withValues(alpha: 0.7),
                      width: 2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.28),
                        blurRadius: 28,
                        offset: const Offset(0, 14),
                      ),
                    ],
                  ),
                  child: const KostUsBrandLogo(size: 84),
                ),
                const SizedBox(height: AppSpacing.xl),
                Text(
                  'KostUs',
                  style: theme.textTheme.headlineLarge?.copyWith(
                    color: Colors.white,
                    letterSpacing: 0.6,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
                    border: Border.all(
                      color: AppColors.accent.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    'Manajemen Kost Modern',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: AppColors.accentLight,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                const Spacer(flex: 2),
                const SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: AppColors.accent,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  statusText,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.78),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Logo resmi KostUs (`assets/images/logo_kostus.png`) dengan fallback ikon
/// rumah kost vector jika aset gagal dimuat.
class KostUsBrandLogo extends StatelessWidget {
  const KostUsBrandLogo({
    super.key,
    this.size = 64,
    this.borderRadius = AppSpacing.radiusMd,
  });

  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Image.asset(
        'assets/images/logo_kostus.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: AppColors.tint(AppColors.primary, 0.1),
            borderRadius: BorderRadius.circular(borderRadius),
          ),
          child: Icon(
            Icons.home_work_rounded,
            size: size * 0.55,
            color: AppColors.primary,
          ),
        ),
      ),
    );
  }
}
