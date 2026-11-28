import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_helper.dart';
import '../../core/utils/whatsapp_helper.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/models/models.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/providers/core_providers.dart';
import '../../shared/providers/tenant_providers.dart';
import '../../shared/widgets/widgets.dart';
import '../auth/splash_screen.dart';
import 'tenant_invoice_detail_screen.dart';
import 'tenant_main_shell.dart';

/// Halaman Beranda Portal Penghuni Kost.
class TenantHomeScreen extends ConsumerStatefulWidget {
  const TenantHomeScreen({super.key});

  @override
  ConsumerState<TenantHomeScreen> createState() => _TenantHomeScreenState();
}

class _TenantHomeScreenState extends ConsumerState<TenantHomeScreen> {
  String? _lastSyncedKostId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncOverdueOnOpen());
  }

  Future<void> _syncOverdueOnOpen() async {
    final kostId = ref.read(currentTenancyProvider)?.kostId;
    if (kostId == null || _lastSyncedKostId == kostId) return;
    _lastSyncedKostId = kostId;
    try {
      final updated =
          await ref.read(pmsRepositoryProvider).refreshOverdueInvoices(kostId);
      if (updated > 0 && mounted) {
        ref.invalidate(tenantMyInvoicesProvider);
      }
    } catch (_) {}
  }

  Future<void> _refresh() async {
    try {
      await ref.read(tenantDataControllerProvider).refreshAll(syncOverdue: true);
    } on PmsException catch (e) {
      if (mounted) _showSnackBar(e.message, isError: true);
    }
  }

  Future<void> _chatOwner(
    KostProfile? kost,
    TenantModel? tenancy,
    UserProfile? profile,
  ) async {
    final phone = kost?.whatsappNumber ?? '';
    if (phone.trim().isEmpty) {
      _showSnackBar('Nomor WhatsApp pemilik belum diatur.', isError: true);
      return;
    }
    await WhatsAppHelper.launchWithFeedback(
      context,
      () => WhatsAppHelper.contactOwner(
        ownerPhone: phone,
        tenantName: tenancy?.fullName ?? profile?.fullName ?? 'Penghuni',
        roomNumber: tenancy?.roomNumber,
      ),
    );
  }

  void _openInvoiceDetail(InvoiceModel invoice) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TenantInvoiceDetailScreen(invoiceId: invoice.id),
      ),
    );
  }

  void _showSnackBar(String message, {required bool isError}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? AppColors.danger : AppColors.success,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final tenancy = ref.watch(currentTenancyProvider);
    final kost = ref.watch(currentKostProfileProvider);
    final profile = ref.watch(currentUserProfileProvider);

    final invoicesAsync = ref.watch(tenantMyInvoicesProvider);
    final announcementsAsync = ref.watch(tenantAnnouncementsProvider);
    final primaryInvoice = ref.watch(tenantPrimaryActiveInvoiceProvider);
    final activeCount = ref.watch(tenantActiveInvoicesCountProvider);

    final displayName = tenancy?.fullName.trim().isNotEmpty == true
        ? tenancy!.fullName.trim()
        : (profile?.fullName ?? 'Penghuni');

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _refresh,
        color: AppColors.primary,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // 1. Header Sapaan Penghuni
            SliverToBoxAdapter(
              child: _TenantHomeHeader(
                tenantName: displayName,
                kost: kost,
                roomNumber: tenancy?.roomNumber ?? '-',
              ),
            ),

            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.xxl,
              ),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  // 2. Kartu Tagihan Aktif
                  FadeSlideIn(
                    index: 0,
                    child: _ActiveInvoiceHighlightCard(
                      invoicesAsync: invoicesAsync,
                      primaryInvoice: primaryInvoice,
                      activeCount: activeCount,
                      onPayNow: primaryInvoice == null
                          ? null
                          : () => _openInvoiceDetail(primaryInvoice),
                      onViewAllInvoices: () =>
                          ref.read(tenantTabIndexProvider.notifier).state = 1,
                      onRetry: _refresh,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // 3. Pintasan Cepat (Lapor Kerusakan & Chat Pemilik WA)
                  FadeSlideIn(
                    index: 1,
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: _ShortcutActionCard(
                              icon: Icons.report_problem_outlined,
                              color: AppColors.warning,
                              title: 'Lapor Kerusakan',
                              subtitle: 'Kirim keluhan kamar',
                              onTap: () => ref
                                  .read(tenantTabIndexProvider.notifier)
                                  .state = 3,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: _ShortcutActionCard(
                              icon: Icons.chat_rounded,
                              color: AppColors.success,
                              title: 'Chat Pemilik (WA)',
                              subtitle: 'Hubungi via WhatsApp',
                              onTap: () => _chatOwner(kost, tenancy, profile),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),

                  // 4. Daftar Pengumuman Terbaru (yang di-pin tampil paling atas)
                  FadeSlideIn(
                    index: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.campaign_rounded,
                              size: 20,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                'Pengumuman Kost',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        _AnnouncementsSection(
                          announcementsAsync: announcementsAsync,
                          onRetry: () =>
                              ref.invalidate(tenantAnnouncementsProvider),
                        ),
                      ],
                    ),
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TenantHomeHeader extends StatelessWidget {
  const _TenantHomeHeader({
    required this.tenantName,
    required this.kost,
    required this.roomNumber,
  });

  final String tenantName;
  final KostProfile? kost;
  final String roomNumber;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final logoUrl = kost?.logoUrl;

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF062021),
            AppColors.primary,
            AppColors.primaryLight,
          ],
          stops: [0.0, 0.62, 1.0],
        ),
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(30),
        ),
        boxShadow: AppShadows.elevated,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: -34,
            top: -30,
            child: IgnorePointer(
              child: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.accent.withValues(alpha: 0.24),
                      AppColors.accent.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.xl,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Baris Identitas Aplikasi KostUs
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: AppColors.accent.withValues(alpha: 0.55),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: AppColors.accent,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'KostUs',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusXl),
                        ),
                        child: Text(
                          'Kamar $roomNumber',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.primaryDark,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(
                            color: AppColors.accent.withValues(alpha: 0.85),
                            width: 1.6,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: (logoUrl != null && logoUrl.isNotEmpty)
                            ? CachedNetworkImage(
                                imageUrl: logoUrl,
                                fit: BoxFit.cover,
                                errorWidget: (context, url, error) =>
                                    const KostUsBrandLogo(size: 52),
                              )
                            : const Padding(
                                padding: EdgeInsets.all(6),
                                child: KostUsBrandLogo(size: 40),
                              ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Halo, $tenantName 👋',
                              style: theme.textTheme.titleLarge?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              kost?.name ?? 'Kost Saya',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: Colors.white.withValues(alpha: 0.85),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActiveInvoiceHighlightCard extends StatelessWidget {
  const _ActiveInvoiceHighlightCard({
    required this.invoicesAsync,
    required this.primaryInvoice,
    required this.activeCount,
    required this.onPayNow,
    required this.onViewAllInvoices,
    required this.onRetry,
  });

  final AsyncValue<List<InvoiceModel>> invoicesAsync;
  final InvoiceModel? primaryInvoice;
  final int activeCount;
  final VoidCallback? onPayNow;
  final VoidCallback onViewAllInvoices;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (invoicesAsync.isLoading && !invoicesAsync.hasValue) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.xl),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (invoicesAsync.hasError && !invoicesAsync.hasValue) {
      final err = invoicesAsync.error!;
      return Card(
        child: EmptyStateView.error(
          compact: true,
          message:
              err is PmsException ? err.message : PmsErrorMapper.map(err).message,
          onRetry: onRetry,
        ),
      );
    }

    final invoice = primaryInvoice;
    if (invoice == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.tint(AppColors.success),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.verified_rounded,
                      color: AppColors.success,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Tidak Ada Tagihan Aktif',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: AppColors.success,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Seluruh tagihan kamar Anda saat ini telah lunas.',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if ((invoicesAsync.valueOrNull ?? const []).isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: onViewAllInvoices,
                    child: const Text('Lihat Riwayat Kwitansi →'),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final countdown = invoice.dueCountdown;
    final countdownColor = countdown.isOverdue
        ? AppColors.danger
        : (countdown.severity == DueSeverity.approaching || countdown.isDueToday)
            ? AppColors.warning
            : AppColors.primary;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tagihan Aktif • ${invoice.periodLabel}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          CurrencyFormatter.format(invoice.totalAmount),
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                StatusBadge.invoice(invoice.status),
              ],
            ),

            if (invoice.isPartial) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.tint(AppColors.info, 0.09),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.pie_chart_rounded,
                      size: 18,
                      color: AppColors.info,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'Sudah DP ${CurrencyFormatter.format(invoice.paidAmount)} • '
                        'Sisa Bayar: ${CurrencyFormatter.format(invoice.remainingAmount)}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: AppColors.info,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: AppSpacing.md),

            // Hitung mundur jatuh tempo
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: AppColors.tint(countdownColor, 0.1),
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              ),
              child: Row(
                children: [
                  Icon(
                    countdown.isOverdue
                        ? Icons.error_outline_rounded
                        : Icons.schedule_rounded,
                    size: 17,
                    color: countdownColor,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      '${countdown.longLabel} (${DateHelper.formatMedium(invoice.dueDate)})',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: countdownColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Alasan penolakan bukti sebelumnya (jika ada)
            if (invoice.rejectionNote != null &&
                invoice.rejectionNote!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.tint(AppColors.danger, 0.1),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  border: Border.all(
                    color: AppColors.tint(AppColors.danger, 0.35),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: AppColors.danger,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'Bukti sebelumnya ditolak: ${invoice.rejectionNote}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.danger,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: AppSpacing.lg),
            FilledButton.icon(
              onPressed: onPayNow,
              icon: Icon(
                invoice.isPendingVerification
                    ? Icons.hourglass_top_rounded
                    : Icons.payments_outlined,
              ),
              label: Text(
                invoice.isPendingVerification
                    ? 'Lihat Bukti / Status Pembayaran'
                    : 'Bayar Sekarang',
              ),
            ),

            if (activeCount > 1) ...[
              const SizedBox(height: AppSpacing.xs),
              TextButton(
                onPressed: onViewAllInvoices,
                child: Text('Lihat semua $activeCount tagihan aktif →'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ShortcutActionCard extends StatelessWidget {
  const _ShortcutActionCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PressableScale(
      pressedScale: 0.95,
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          border: Border.all(color: const Color(0xFFECE6DC)),
          boxShadow: AppShadows.card,
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.tint(color, 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(icon, size: 20, color: color),
                      ),
                      const Spacer(),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: AppColors.textMuted,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AnnouncementsSection extends StatelessWidget {
  const _AnnouncementsSection({
    required this.announcementsAsync,
    required this.onRetry,
  });

  final AsyncValue<List<AnnouncementModel>> announcementsAsync;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return announcementsAsync.when(
      loading: () => const Card(
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.xl),
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
      error: (error, _) => EmptyStateView.error(
        compact: true,
        message: error is PmsException
            ? error.message
            : PmsErrorMapper.map(error).message,
        onRetry: onRetry,
      ),
      data: (items) {
        if (items.isEmpty) {
          return const Card(
            child: EmptyStateView(
              compact: true,
              icon: Icons.campaign_outlined,
              title: 'Belum Ada Pengumuman',
              message:
                  'Informasi penting atau pemberitahuan dari pemilik kost akan '
                  'muncul di sini.',
            ),
          );
        }

        // Pastikan pengumuman yang di-pin tampil paling atas.
        final sorted = [...items]
          ..sort((a, b) {
            if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
            return b.createdAt.compareTo(a.createdAt);
          });

        return Column(
          children: [
            for (final ann in sorted) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (ann.isPinned) ...[
                            const Icon(
                              Icons.push_pin_rounded,
                              size: 16,
                              color: AppColors.accent,
                            ),
                            const SizedBox(width: 6),
                          ],
                          Expanded(
                            child: Text(
                              ann.title,
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                          if (ann.isPinned)
                            const StatusBadge(
                              label: 'Penting',
                              color: AppColors.accent,
                              dense: true,
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        ann.body,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.textSecondary,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        DateHelper.formatDateTime(ann.createdAt),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
          ],
        );
      },
    );
  }
}
