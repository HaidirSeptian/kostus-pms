import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:fl_chart/fl_chart.dart';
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
import '../../shared/providers/owner_providers.dart';
import '../../shared/widgets/widgets.dart';
import '../auth/splash_screen.dart';
import '../billing_finance/invoice_detail_owner_screen.dart';
import '../owner_settings/edit_kost_profile_screen.dart';
import '../room_management/room_form_screen.dart';
import '../tenant_management/tenant_check_in_screen.dart';
import 'owner_main_shell.dart';

/// Dashboard Eksekutif Pemilik Kost yang membaca data langsung dari Supabase.
class OwnerDashboardScreen extends ConsumerStatefulWidget {
  const OwnerDashboardScreen({super.key});

  @override
  ConsumerState<OwnerDashboardScreen> createState() =>
      _OwnerDashboardScreenState();
}

class _OwnerDashboardScreenState extends ConsumerState<OwnerDashboardScreen> {
  String? _lastSyncedKostId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncOverdueOnOpen());
  }

  /// Otomatis panggil RPC `refresh_overdue_invoices(kostId)` saat Dashboard
  /// dibuka agar status menunggak & denda keterlambatan selalu akurat.
  Future<void> _syncOverdueOnOpen() async {
    final kostId = ref.read(ownerKostIdProvider);
    if (kostId == null || _lastSyncedKostId == kostId) return;
    _lastSyncedKostId = kostId;
    try {
      final updatedCount =
          await ref.read(pmsRepositoryProvider).refreshOverdueInvoices(kostId);
      if (updatedCount > 0 && mounted) {
        ref.invalidate(ownerInvoicesProvider);
      }
    } catch (_) {
      // Abaikan diam-diam saat background sync; pengguna tetap bisa pull-to-refresh.
    }
  }

  Future<void> _handleRefresh() async {
    try {
      await ref.read(ownerDataControllerProvider).refreshAll(syncOverdue: true);
    } on PmsException catch (e) {
      if (mounted) _showSnackBar(e.message, isError: true);
    }
  }

  Future<void> _openAddRoom() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const RoomFormScreen()),
    );
    if (saved == true && mounted) {
      ref.read(ownerDataControllerProvider).invalidateRoomsAndTenants();
    }
  }

  Future<void> _openCheckIn() async {
    final checkedIn = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const TenantCheckInScreen()),
    );
    if (checkedIn == true && mounted) {
      ref.read(ownerDataControllerProvider).invalidateRoomsAndTenants();
    }
  }

  Future<void> _openGenerateMonthlyInvoicesSheet() async {
    final kost = ref.read(currentKostProfileProvider);
    if (kost == null) return;

    final createdCount = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _QuickGenerateInvoicesSheet(kost: kost),
    );
    if (createdCount != null && mounted) {
      ref.read(ownerDataControllerProvider).invalidateInvoices();
      _showSnackBar(
        createdCount == 0
            ? 'Seluruh penghuni aktif sudah memiliki tagihan untuk periode tersebut.'
            : '$createdCount tagihan baru berhasil diterbitkan!',
        isError: false,
      );
    }
  }

  Future<void> _sendOverdueReminder(
    InvoiceModel invoice,
    KostProfile kost,
  ) async {
    final phone = invoice.tenantPhone;
    if (phone == null || phone.trim().isEmpty) {
      _showSnackBar('Nomor WhatsApp penghuni tidak tersedia.', isError: true);
      return;
    }
    await WhatsAppHelper.launchWithFeedback(
      context,
      () => WhatsAppHelper.sendInvoiceReminder(
        tenantPhone: phone,
        tenantName: invoice.tenantName ?? 'Penghuni',
        roomNumber: invoice.roomNumber ?? '-',
        periodLabel: invoice.periodLabel,
        amountDue: invoice.remainingAmount,
        dueDate: invoice.dueDate,
        kost: kost,
        lateFee: invoice.lateFee,
        invoiceNumber: invoice.invoiceNumber,
      ),
    );
  }

  void _openEditKostProfile(KostProfile? kost) {
    if (kost == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EditKostProfileScreen(kost: kost),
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
    final kost = ref.watch(currentKostProfileProvider);
    final profile = ref.watch(currentUserProfileProvider);

    final roomsAsync = ref.watch(ownerRoomsProvider);
    final invoicesAsync = ref.watch(ownerInvoicesProvider);
    final expensesAsync = ref.watch(ownerExpensesProvider);
    final ticketsAsync = ref.watch(ownerTicketsProvider);

    final isInitialLoading =
        (roomsAsync.isLoading && !roomsAsync.hasValue) ||
        (invoicesAsync.isLoading && !invoicesAsync.hasValue) ||
        (expensesAsync.isLoading && !expensesAsync.hasValue) ||
        (ticketsAsync.isLoading && !ticketsAsync.hasValue);

    final firstError = roomsAsync.error ??
        invoicesAsync.error ??
        expensesAsync.error ??
        ticketsAsync.error;

    final metrics = ref.watch(ownerDashboardMetricsProvider);
    final currentMonthName = DateHelper.formatMonthYear(DateHelper.clock());

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _handleRefresh,
        color: AppColors.primary,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Header Premium Pemilik Kost
            SliverToBoxAdapter(
              child: _DashboardHeader(
                kost: kost,
                ownerName: (kost?.ownerName.isNotEmpty == true)
                    ? kost!.ownerName
                    : (profile?.fullName ?? 'Pemilik Kost'),
                periodLabel: currentMonthName,
                onEditKost:
                    kost == null ? null : () => _openEditKostProfile(kost),
                onAddRoom: _openAddRoom,
                onCheckIn: _openCheckIn,
                onGenerateInvoices: _openGenerateMonthlyInvoicesSheet,
              ),
            ),

            if (firstError != null && !roomsAsync.hasValue)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyStateView.error(
                  message: firstError is PmsException
                      ? firstError.message
                      : PmsErrorMapper.map(firstError).message,
                  onRetry: _handleRefresh,
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.xxl,
                ),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    // Label Seksi Ringkasan
                    FadeSlideIn(
                      index: 0,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Ringkasan Operasional',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.tint(AppColors.success, 0.12),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: const BoxDecoration(
                                      color: AppColors.success,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Realtime Aktif',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: AppColors.success,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // 4 Kartu KPI Nyata
                    FadeSlideIn(
                      index: 1,
                      child: _KpiGridSection(
                        metrics: metrics,
                        currentMonthName: currentMonthName,
                        isLoading: isInitialLoading,
                        onTapRooms: () =>
                            ref.read(ownerTabIndexProvider.notifier).state = 1,
                        onTapBilling: () =>
                            ref.read(ownerTabIndexProvider.notifier).state = 2,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    // Grafik Arus Kas 6 Bulan Terakhir (fl_chart)
                    FadeSlideIn(
                      index: 2,
                      child: _CashflowChartCard(
                        metrics: metrics,
                        isLoading: isInitialLoading,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    // Bagian "Perlu Tindakan Segera"
                    FadeSlideIn(
                      index: 3,
                      child: _UrgentActionsSection(
                        metrics: metrics,
                        kost: kost,
                        isLoading: isInitialLoading,
                        onOpenInvoice: (inv) => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                InvoiceDetailOwnerScreen(invoiceId: inv.id),
                          ),
                        ),
                        onOpenTickets: () =>
                            ref.read(ownerTabIndexProvider.notifier).state = 3,
                        onSendOverdueWa: (inv) {
                          if (kost != null) _sendOverdueReminder(inv, kost);
                        },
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

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({
    required this.kost,
    required this.ownerName,
    required this.periodLabel,
    required this.onAddRoom,
    required this.onCheckIn,
    required this.onGenerateInvoices,
    this.onEditKost,
  });

  final KostProfile? kost;
  final String ownerName;
  final String periodLabel;
  final VoidCallback onAddRoom;
  final VoidCallback onCheckIn;
  final VoidCallback onGenerateInvoices;
  final VoidCallback? onEditKost;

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
          // Ornamen cahaya dekoratif agar header tampil mewah & berdimensi
          Positioned(
            right: -38,
            top: -34,
            child: IgnorePointer(
              child: Container(
                width: 150,
                height: 150,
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
          Positioned(
            left: -28,
            bottom: -44,
            child: IgnorePointer(
              child: Container(
                width: 130,
                height: 130,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Colors.white.withValues(alpha: 0.10),
                      Colors.white.withValues(alpha: 0.0),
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
                  // Baris Identitas Aplikasi KostUs (membedakan jelas Nama Aplikasi vs Nama Properti Kost)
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
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.accent.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: AppColors.accent.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Text(
                            periodLabel,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.accentLight,
                              fontWeight: FontWeight.w700,
                              fontSize: 10.5,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),

                  Row(
                    children: [
                      // Logo Kost dengan bingkai Champagne Gold
                      Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: AppColors.accent.withValues(alpha: 0.85),
                            width: 1.8,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x33000000),
                              blurRadius: 12,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: (logoUrl != null && logoUrl.isNotEmpty)
                            ? CachedNetworkImage(
                                imageUrl: logoUrl,
                                fit: BoxFit.cover,
                                placeholder: (context, url) => const Center(
                                  child: SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                ),
                                errorWidget: (context, url, error) =>
                                    const KostUsBrandLogo(size: 54),
                              )
                            : const Padding(
                                padding: EdgeInsets.all(7),
                                child: KostUsBrandLogo(size: 40),
                              ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'PROPERTI KOST ANDA',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: AppColors.accentLight,
                                fontWeight: FontWeight.w700,
                                fontSize: 10,
                                letterSpacing: 0.8,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    kost?.name ?? 'Kost Saya',
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 20,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (onEditKost != null) ...[
                                  const SizedBox(width: 6),
                                  PressableScale(
                                    pressedScale: 0.9,
                                    onTap: onEditKost,
                                    child: Tooltip(
                                      message: 'Ubah Nama & Profil Kost',
                                      child: Container(
                                        padding: const EdgeInsets.all(4),
                                        decoration: BoxDecoration(
                                          color: Colors.white
                                              .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: const Icon(
                                          Icons.edit_outlined,
                                          size: 14,
                                          color: AppColors.accentLight,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Halo, $ownerName',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: Colors.white.withValues(alpha: 0.84),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // Dock 3 Aksi Cepat Simetris (tidak terpotong di layar sempit)
                  Row(
                    children: [
                      Expanded(
                        child: _QuickActionTile(
                          icon: Icons.add_home_work_rounded,
                          label: 'Tambah Kamar',
                          highlighted: true,
                          onTap: onAddRoom,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: _QuickActionTile(
                          icon: Icons.person_add_alt_1_rounded,
                          label: 'Check-In',
                          onTap: onCheckIn,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: _QuickActionTile(
                          icon: Icons.receipt_long_rounded,
                          label: 'Buat Tagihan',
                          onTap: onGenerateInvoices,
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

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PressableScale(
      pressedScale: 0.94,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
        decoration: BoxDecoration(
          gradient: highlighted
              ? const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [ Color(0xFFE5B774), AppColors.accent ],
                )
              : null,
          color: highlighted ? null : Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: highlighted
                ? AppColors.accentLight.withValues(alpha: 0.8)
                : Colors.white.withValues(alpha: 0.2),
          ),
          boxShadow: highlighted ? AppShadows.goldGlow : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: highlighted
                    ? AppColors.primaryDark.withValues(alpha: 0.12)
                    : Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                size: 18,
                color: highlighted ? AppColors.primaryDark : Colors.white,
              ),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: highlighted ? AppColors.primaryDark : Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 11.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KpiGridSection extends StatelessWidget {
  const _KpiGridSection({
    required this.metrics,
    required this.currentMonthName,
    required this.isLoading,
    required this.onTapRooms,
    required this.onTapBilling,
  });

  final OwnerDashboardMetrics metrics;
  final String currentMonthName;
  final bool isLoading;
  final VoidCallback onTapRooms;
  final VoidCallback onTapBilling;

  @override
  Widget build(BuildContext context) {
    final cards = [
      KpiSummaryCard(
        title: 'Tingkat Okupansi',
        value: '${metrics.occupancyPercent}%',
        subtitle: '${metrics.occupiedRooms} / ${metrics.totalRooms} kamar terisi',
        icon: Icons.meeting_room_rounded,
        color: AppColors.primary,
        progress: metrics.occupancyRate,
        isLoading: isLoading,
        onTap: onTapRooms,
      ),
      KpiSummaryCard(
        title: 'Pemasukan Lunas',
        value: CurrencyFormatter.format(metrics.monthlyPaidIncome),
        subtitle: currentMonthName,
        icon: Icons.payments_rounded,
        color: AppColors.success,
        isLoading: isLoading,
        onTap: onTapBilling,
      ),
      KpiSummaryCard(
        title: 'Tunggakan Aktif',
        value: CurrencyFormatter.format(metrics.totalOutstandingAmount),
        subtitle: metrics.overdueCount > 0
            ? '${metrics.overdueCount} menunggak • ${metrics.outstandingCount} tagihan'
            : '${metrics.outstandingCount} tagihan belum lunas',
        icon: Icons.warning_amber_rounded,
        color: metrics.overdueCount > 0 ? AppColors.danger : AppColors.warning,
        isLoading: isLoading,
        onTap: onTapBilling,
      ),
      KpiSummaryCard(
        title: 'Menunggu Verifikasi',
        value: '${metrics.pendingVerificationInvoices.length} Bukti',
        subtitle: metrics.pendingVerificationInvoices.isEmpty
            ? 'Semua bukti sudah diperiksa'
            : 'Perlu dicek & disetujui',
        icon: Icons.fact_check_rounded,
        color: metrics.pendingVerificationInvoices.isNotEmpty
            ? AppColors.warning
            : AppColors.info,
        isLoading: isLoading,
        onTap: onTapBilling,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 720;
        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                Expanded(child: cards[i]),
                if (i < cards.length - 1) const SizedBox(width: AppSpacing.md),
              ],
            ],
          );
        }
        return Column(
          children: [
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: cards[0]),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(child: cards[1]),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: cards[2]),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(child: cards[3]),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CashflowChartCard extends StatelessWidget {
  const _CashflowChartCard({
    required this.metrics,
    required this.isLoading,
  });

  final OwnerDashboardMetrics metrics;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final points = metrics.cashflow6Months;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: const Color(0xFFECE6DC)),
        boxShadow: AppShadows.card,
      ),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: AppColors.tint(AppColors.primary, 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.insights_rounded,
                  size: 20,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Arus Kas 6 Bulan Terakhir',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'Perbandingan Pemasukan Lunas vs Pengeluaran',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          const Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.xs,
            children: [
              _LegendDot(color: AppColors.success, label: 'Pemasukan'),
              _LegendDot(color: AppColors.danger, label: 'Pengeluaran'),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          if (isLoading)
            const SizedBox(
              height: 180,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (!metrics.hasCashflowData)
            _CashflowEmptyPreview(points: points)
          else
            SizedBox(
              height: 220,
              child: _buildBarChart(context, points),
            ),
        ],
      ),
    );
  }

  Widget _buildBarChart(
    BuildContext context,
    List<MonthlyCashflowPoint> points,
  ) {
    var maxValue = 0;
    for (final p in points) {
      maxValue = math.max(maxValue, math.max(p.income, p.expense));
    }
    final maxY = maxValue <= 0 ? 1000000.0 : (maxValue * 1.2).ceilToDouble();

    return BarChart(
      BarChartData(
        maxY: maxY,
        minY: 0,
        alignment: BarChartAlignment.spaceAround,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: maxY / 4,
          getDrawingHorizontalLine: (_) => const FlLine(
            color: AppColors.divider,
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        barTouchData: BarTouchData(
          enabled: true,
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => AppColors.primaryDark,
            tooltipRoundedRadius: 10,
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              final point = points[group.x.toInt()];
              final label = rodIndex == 0 ? 'Pemasukan' : 'Pengeluaran';
              final value = rodIndex == 0 ? point.income : point.expense;
              return BarTooltipItem(
                '${point.period.label}\n$label: ${CurrencyFormatter.format(value)}',
                const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              );
            },
          ),
        ),
        titlesData: FlTitlesData(
          topTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 52,
              interval: maxY / 4,
              getTitlesWidget: (value, meta) {
                if (value == meta.max) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    CurrencyFormatter.compact(value),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: 10.5,
                        ),
                    textAlign: TextAlign.right,
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              getTitlesWidget: (value, meta) {
                final idx = value.toInt();
                if (idx < 0 || idx >= points.length) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    DateHelper.monthShortName(points[idx].period.month),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                );
              },
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < points.length; i++)
            BarChartGroupData(
              x: i,
              barsSpace: 4,
              barRods: [
                BarChartRodData(
                  toY: points[i].income.toDouble(),
                  gradient: const LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Color(0xFF136348), Color(0xFF24A87B)],
                  ),
                  width: 11,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(5),
                  ),
                ),
                BarChartRodData(
                  toY: points[i].expense.toDouble(),
                  gradient: const LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Color(0xFFA82E2E), Color(0xFFE05252)],
                  ),
                  width: 11,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(5),
                  ),
                ),
              ],
            ),
        ],
      ),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }
}

/// Tampilan pratinjau grafik 6 bulan yang ringkas & proporsional saat kost baru
/// belum memiliki transaksi lunas/pengeluaran (menggantikan ruang kosong besar).
class _CashflowEmptyPreview extends StatelessWidget {
  const _CashflowEmptyPreview({required this.points});

  final List<MonthlyCashflowPoint> points;

  static const List<double> _ghostHeights = [0.35, 0.52, 0.44, 0.68, 0.58, 0.82];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 10),
          decoration: BoxDecoration(
            color: AppColors.surfaceSoft,
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            border: Border.all(color: AppColors.divider),
          ),
          child: Column(
            children: [
              SizedBox(
                height: 78,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0.0, end: 1.0),
                  duration: const Duration(milliseconds: 550),
                  curve: Curves.easeOutCubic,
                  builder: (context, factor, child) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        for (var i = 0; i < points.length; i++)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Container(
                                width: 9,
                                height: 68 *
                                    _ghostHeights[i % _ghostHeights.length] *
                                    factor,
                                decoration: BoxDecoration(
                                  color: AppColors.tint(AppColors.success, 0.16),
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(4),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 3),
                              Container(
                                width: 9,
                                height: 42 *
                                    _ghostHeights[
                                        (i + 2) % _ghostHeights.length] *
                                    factor,
                                decoration: BoxDecoration(
                                  color: AppColors.tint(AppColors.accent, 0.22),
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(4),
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              const Divider(height: 1),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  for (final p in points)
                    Text(
                      DateHelper.monthShortName(p.period.month),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 10,
          ),
          decoration: BoxDecoration(
            color: AppColors.tint(AppColors.accent, 0.14),
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            border: Border.all(
              color: AppColors.accent.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.auto_graph_rounded,
                size: 20,
                color: AppColors.accentDark,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Belum ada arus kas. Grafik terisi otomatis setelah ada tagihan lunas atau pengeluaran.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.text,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _UrgentActionsSection extends StatelessWidget {
  const _UrgentActionsSection({
    required this.metrics,
    required this.kost,
    required this.isLoading,
    required this.onOpenInvoice,
    required this.onOpenTickets,
    required this.onSendOverdueWa,
  });

  final OwnerDashboardMetrics metrics;
  final KostProfile? kost;
  final bool isLoading;
  final ValueChanged<InvoiceModel> onOpenInvoice;
  final VoidCallback onOpenTickets;
  final ValueChanged<InvoiceModel> onSendOverdueWa;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.notifications_active_outlined,
              size: 20,
              color: AppColors.primary,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                'Perlu Tindakan Segera',
                style: theme.textTheme.titleMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (isLoading)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(AppSpacing.xl),
              child: Center(child: CircularProgressIndicator()),
            ),
          )
        else if (!metrics.hasUrgentActions)
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
              border: Border.all(
                color: AppColors.success.withValues(alpha: 0.28),
              ),
              boxShadow: AppShadows.card,
            ),
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: AppColors.tint(AppColors.success, 0.14),
                    borderRadius: BorderRadius.circular(14),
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
                        'Semua Terkendali',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: AppColors.success,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Tidak ada bukti transfer tertunda, tunggakan, atau '
                        'keluhan kerusakan baru saat ini.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          )
        else
          Column(
            children: [
              // 1. Bukti Bayar Menunggu ACC
              for (final inv
                  in metrics.pendingVerificationInvoices.take(5)) ...[
                _UrgentItemCard(
                  icon: Icons.hourglass_top_rounded,
                  color: AppColors.warning,
                  title:
                      'Verifikasi Bukti • Kamar ${inv.roomNumber ?? '-'}',
                  subtitle:
                      '${inv.tenantName ?? 'Penghuni'} • ${inv.periodLabel} • '
                      '${CurrencyFormatter.format(inv.remainingAmount)}',
                  badge: StatusBadge.invoice(inv.status, dense: true),
                  onTap: () => onOpenInvoice(inv),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],

              // 2. Tagihan Menunggak
              for (final inv in metrics.overdueInvoices.take(5)) ...[
                _UrgentItemCard(
                  icon: Icons.error_outline_rounded,
                  color: AppColors.danger,
                  title:
                      'Menunggak • Kamar ${inv.roomNumber ?? '-'} (${inv.dueCountdown.shortLabel})',
                  subtitle:
                      '${inv.tenantName ?? 'Penghuni'} • Sisa '
                      '${CurrencyFormatter.format(inv.remainingAmount)}',
                  badge: StatusBadge.invoice(inv.status, dense: true),
                  trailingAction: IconButton(
                    tooltip: 'Kirim Pengingat WhatsApp',
                    icon: const Icon(
                      Icons.chat_rounded,
                      color: AppColors.success,
                    ),
                    onPressed: () => onSendOverdueWa(inv),
                  ),
                  onTap: () => onOpenInvoice(inv),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],

              // 3. Keluhan Kerusakan Pending
              for (final ticket in metrics.pendingTickets.take(5)) ...[
                _UrgentItemCard(
                  icon: Icons.build_circle_outlined,
                  color: AppColors.danger,
                  title:
                      'Keluhan Kamar ${ticket.roomNumber ?? '-'} • ${ticket.title}',
                  subtitle:
                      '${ticket.tenantName ?? 'Penghuni'} • '
                      '${DateHelper.relative(ticket.createdAt)}',
                  badge: StatusBadge.priority(ticket.priority, dense: true),
                  onTap: onOpenTickets,
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
            ],
          ),
      ],
    );
  }
}

class _UrgentItemCard extends StatelessWidget {
  const _UrgentItemCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.onTap,
    this.trailingAction,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final Widget badge;
  final VoidCallback onTap;
  final Widget? trailingAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PressableScale(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          border: Border.all(color: color.withValues(alpha: 0.25)),
          boxShadow: AppShadows.card,
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.tint(color, 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, size: 20, color: color),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleSmall,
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
                        const SizedBox(height: 6),
                        badge,
                      ],
                    ),
                  ),
                  if (trailingAction != null)
                    trailingAction!
                  else
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.textMuted,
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

/// Bottom sheet pintasan cepat untuk menerbitkan tagihan bulanan massal
/// langsung dari Dashboard melalui RPC `generate_monthly_invoices`.
class _QuickGenerateInvoicesSheet extends ConsumerStatefulWidget {
  const _QuickGenerateInvoicesSheet({required this.kost});

  final KostProfile kost;

  @override
  ConsumerState<_QuickGenerateInvoicesSheet> createState() =>
      _QuickGenerateInvoicesSheetState();
}

class _QuickGenerateInvoicesSheetState
    extends ConsumerState<_QuickGenerateInvoicesSheet> {
  late BillingPeriod _selectedPeriod;
  late final List<BillingPeriod> _periodOptions;
  late final TextEditingController _electricityController;
  late final TextEditingController _waterController;
  late final TextEditingController _wifiController;
  bool _isGenerating = false;

  @override
  void initState() {
    super.initState();
    _selectedPeriod = DateHelper.currentPeriod();
    _periodOptions = DateHelper.periodOptions(monthsBack: 3, monthsForward: 2);
    _electricityController = TextEditingController(
      text: CurrencyFormatter.formatPlain(widget.kost.defaultElectricityFee),
    );
    _waterController = TextEditingController(
      text: CurrencyFormatter.formatPlain(widget.kost.defaultWaterFee),
    );
    _wifiController = TextEditingController(
      text: CurrencyFormatter.formatPlain(widget.kost.defaultWifiFee),
    );
  }

  @override
  void dispose() {
    _electricityController.dispose();
    _waterController.dispose();
    _wifiController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isGenerating) return;
    setState(() => _isGenerating = true);
    try {
      final count = await ref
          .read(pmsRepositoryProvider)
          .generateMonthlyInvoices(
            kostId: widget.kost.id,
            billingYear: _selectedPeriod.year,
            billingMonth: _selectedPeriod.month,
            periodLabel: _selectedPeriod.label,
            electricityFee: CurrencyFormatter.parse(_electricityController.text),
            waterFee: CurrencyFormatter.parse(_waterController.text),
            wifiFee: CurrencyFormatter.parse(_wifiController.text),
          );
      if (mounted) Navigator.of(context).pop(count);
    } on PmsException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: AppColors.danger),
        );
      }
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.sm,
        AppSpacing.xl,
        AppSpacing.xl + bottomInset,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Buat Tagihan Bulanan Massal',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Sistem akan menerbitkan tagihan otomatis untuk seluruh penghuni '
              'aktif yang belum ditagih pada periode terpilih.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.lg),
            DropdownButtonFormField<BillingPeriod>(
              initialValue: _selectedPeriod,
              decoration: const InputDecoration(
                labelText: 'Periode Tagihan',
                prefixIcon: Icon(Icons.calendar_month_outlined),
              ),
              items: _periodOptions
                  .map(
                    (p) => DropdownMenuItem(value: p, child: Text(p.label)),
                  )
                  .toList(),
              onChanged: _isGenerating
                  ? null
                  : (v) {
                      if (v != null) setState(() => _selectedPeriod = v);
                    },
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _electricityController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [RupiahInputFormatter(maxDigits: 9)],
                    decoration: const InputDecoration(
                      labelText: 'Listrik',
                      prefixText: 'Rp ',
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: TextFormField(
                    controller: _waterController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [RupiahInputFormatter(maxDigits: 9)],
                    decoration: const InputDecoration(
                      labelText: 'Air',
                      prefixText: 'Rp ',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _wifiController,
              keyboardType: TextInputType.number,
              inputFormatters: [RupiahInputFormatter(maxDigits: 9)],
              decoration: const InputDecoration(
                labelText: 'WiFi',
                prefixText: 'Rp ',
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            FilledButton.icon(
              onPressed: _isGenerating ? null : _submit,
              icon: _isGenerating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.bolt_rounded),
              label: Text(
                _isGenerating
                    ? 'Menerbitkan Tagihan...'
                    : 'Terbitkan Tagihan ${_selectedPeriod.label}',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
