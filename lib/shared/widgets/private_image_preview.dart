import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../data/pms_exception.dart';
import '../providers/core_providers.dart';

/// Menampilkan gambar dari bucket privat `kost-private-docs` (KTP, bukti
/// transfer, foto keluhan, nota) dengan Signed URL yang dibuat otomatis.
///
/// Gambar di-cache berdasarkan **path** (bukan URL bertoken) sehingga tidak
/// diunduh ulang setiap kali Signed URL diperbarui.
class PrivateImagePreview extends ConsumerWidget {
  const PrivateImagePreview({
    super.key,
    required this.path,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = AppSpacing.radiusMd,
    this.enableFullscreen = true,
    this.emptyLabel = 'Belum ada foto',
    this.heroTag,
  });

  /// Path objek di bucket privat. `null`/kosong menampilkan placeholder.
  final String? path;
  final double? width;
  final double? height;
  final BoxFit fit;
  final double borderRadius;

  /// Ketuk untuk membuka tampilan layar penuh yang dapat di-zoom.
  final bool enableFullscreen;
  final String emptyLabel;
  final Object? heroTag;

  static String _cacheKey(String path) => 'kost-private-docs/$path';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cleanPath = path?.trim() ?? '';
    final radius = BorderRadius.circular(borderRadius);

    Widget content;
    if (cleanPath.isEmpty) {
      content = _Placeholder(icon: Icons.image_not_supported_outlined, label: emptyLabel);
    } else if (cleanPath.toLowerCase().endsWith('.pdf')) {
      content = const _Placeholder(icon: Icons.picture_as_pdf_rounded, label: 'Dokumen PDF');
    } else {
      final signedUrl = ref.watch(signedUrlProvider(cleanPath));
      content = signedUrl.when(
        loading: () => const _Loading(),
        error: (error, _) => _ErrorView(
          message: error is PmsException ? error.message : 'Gagal memuat gambar.',
          onRetry: () => ref.invalidate(signedUrlProvider(cleanPath)),
        ),
        data: (url) {
          final image = CachedNetworkImage(
            imageUrl: url,
            cacheKey: _cacheKey(cleanPath),
            width: width,
            height: height,
            fit: fit,
            fadeInDuration: const Duration(milliseconds: 200),
            placeholder: (context, url) => const _Loading(),
            errorWidget: (context, url, error) => _ErrorView(
              message: 'Gagal memuat gambar.',
              onRetry: () => ref.invalidate(signedUrlProvider(cleanPath)),
            ),
          );
          if (!enableFullscreen) return image;
          return Semantics(
            button: true,
            label: 'Perbesar gambar',
            child: GestureDetector(
              onTap: () => _openFullscreen(context, url, cleanPath),
              child: heroTag == null ? image : Hero(tag: heroTag!, child: image),
            ),
          );
        },
      );
    }

    return ClipRRect(
      borderRadius: radius,
      child: Container(
        width: width,
        height: height,
        color: AppColors.background,
        child: content,
      ),
    );
  }

  void _openFullscreen(BuildContext context, String url, String cleanPath) {
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black,
        pageBuilder: (context, animation, secondaryAnimation) => _FullscreenImage(
          url: url,
          cacheKey: _cacheKey(cleanPath),
          heroTag: heroTag,
        ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }
}

class _FullscreenImage extends StatelessWidget {
  const _FullscreenImage({required this.url, required this.cacheKey, this.heroTag});

  final String url;
  final String cacheKey;
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final image = CachedNetworkImage(
      imageUrl: url,
      cacheKey: cacheKey,
      fit: BoxFit.contain,
      placeholder: (context, url) => const Center(
        child: CircularProgressIndicator(color: Colors.white),
      ),
      errorWidget: (context, url, error) => const Center(
        child: Icon(Icons.broken_image_outlined, color: Colors.white54, size: 48),
      ),
    );
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        leading: IconButton(
          tooltip: 'Tutup',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: InteractiveViewer(
        minScale: 1,
        maxScale: 5,
        child: Center(
          child: heroTag == null ? image : Hero(tag: heroTag!, child: image),
        ),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2.4),
        ),
      );
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: AppColors.textMuted, size: 28),
              const SizedBox(height: AppSpacing.xs),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      );
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.broken_image_outlined, color: AppColors.danger, size: 26),
              const SizedBox(height: AppSpacing.xs),
              Text(
                message,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              TextButton(onPressed: onRetry, child: const Text('Muat ulang')),
            ],
          ),
        ),
      );
}
