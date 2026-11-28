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
    try {
      await WhatsAppHelper.sendInvoiceReminder(
        tenantPhone: phone,
        tenantName: invoice.tenantName ?? 'Penghuni',
        roomNumber: invoice.roomNumber ?? '-',
        periodLabel: invoice.periodLabel,
        amountDue: invoice.remainingAmount,
        dueDate: invoice.dueDate,
        kost: kost,
        lateFee: invoice.lateFee,
        invoiceNumber: invoice.invoiceNumber,
      );
    } on WhatsAppLaunchException catch (e) {
      if (mounted) _showSnackBar(e.message, isError: true);
    }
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
                    // 4 Kartu KPI Nyata
                    _KpiGridSection(
                      metrics: metrics,
                      currentMonthName: currentMonthName,
                      isLoading: isInitialLoading,
                      onTapRooms: () =>
                          ref.read(ownerTabIndexProvider.notifier).state = 1,
                      onTapBilling: () =>
                          ref.read(ownerTabIndexProvider.notifier).state = 2,
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    // Grafik Arus Kas 6 Bulan Terakhir (fl_chart)
                    _CashflowChartCard(
                      metrics: metrics,
                      isLoading: isInitialLoading,
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    // Bagian "Perlu Tindakan Segera"
                    _UrgentActionsSection(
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
  });

  final KostProfile? kost;
  final String ownerName;
  final String periodLabel;
  final VoidCallback onAddRoom;
  final VoidCallback onCheckIn;
  final VoidCallback onGenerateInvoices;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final logoUrl = kost?.logoUrl;

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primaryDark, AppColors.primary],
        ),
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(AppSpacing.radiusXl),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.xl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  // Logo Kost
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppColors.accent.withValues(alpha: 0.7),
                        width: 1.5,
                      ),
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
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            ),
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
                          kost?.name ?? 'KostUs',
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Halo, $ownerName • $periodLabel',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.white.withValues(alpha: 0.8),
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

              // Pintasan Cepat (scroll horizontal agar tidak pernah overflow di 360dp)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _QuickActionChip(
                      icon: Icons.add_home_work_rounded,
                      label: '+ Tambah Kamar',
                      highlighted: true,
                      onTap: onAddRoom,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    _QuickActionChip(
                      icon: Icons.person_add_alt_1_rounded,
                      label: '+ Check-in Penghuni',
                      onTap: onCheckIn,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    _QuickActionChip(
                      icon: Icons.receipt_long_rounded,
                      label: 'Buat Tagihan Bulan Ini',
                      onTap: onGenerateInvoices,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickActionChip extends StatelessWidget {
  const _QuickActionChip({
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
    return Material(
      color: highlighted
          ? AppColors.accent
          : Colors.white.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 10,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 17,
                color: highlighted ? AppColors.primaryDark : Colors.white,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: highlighted ? AppColors.primaryDark : Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ],
          ),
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

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Arus Kas 6 Bulan Terakhir',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Perbandingan Pemasukan Lunas vs Pengeluaran',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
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
                height: 200,
                child: Center(child: CircularProgressIndicator()),
              )
            else if (!metrics.hasCashflowData)
              const EmptyStateView(
                compact: true,
                icon: Icons.bar_chart_rounded,
                iconColor: AppColors.accent,
                title: 'Belum Ada Transaksi Arus Kas',
                message:
                    'Grafik pemasukan dan pengeluaran 6 bulan terakhir akan '
                    'muncul otomatis setelah ada tagihan lunas atau catatan pengeluaran.',
              )
            else
              SizedBox(
                height: 220,
                child: _buildBarChart(context, points),
              ),
          ],
        ),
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
              getTitlesWidget: (value, _) {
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
                  color: AppColors.success,
                  width: 11,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(4),
                  ),
                ),
                BarChartRodData(
                  toY: points[i].expense.toDouble(),
                  color: AppColors.danger,
                  width: 11,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(4),
                  ),
                ),
              ],
            ),
        ],
      ),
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
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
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
                          'Semua Terkendali',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: AppColors.success,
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
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: AppColors.tint(color),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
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
