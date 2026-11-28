import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_helper.dart';
import '../../core/utils/receipt_pdf_generator.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/models/models.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/providers/tenant_providers.dart';
import '../../shared/widgets/widgets.dart';
import 'tenant_invoice_detail_screen.dart';

/// Halaman Tagihan & Pembayaran Penghuni Kost dengan 2 tab:
/// - `Tagihan Aktif`
/// - `Riwayat Lunas` (dilengkapi tombol Unduh / Bagikan Kwitansi PDF).
class TenantBillingScreen extends ConsumerWidget {
  const TenantBillingScreen({super.key});

  Future<void> _refresh(WidgetRef ref) =>
      ref.read(tenantDataControllerProvider).refreshAll(syncOverdue: true);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invoicesAsync = ref.watch(tenantMyInvoicesProvider);
    final kost = ref.watch(currentKostProfileProvider);
    final allInvoices = invoicesAsync.valueOrNull ?? const <InvoiceModel>[];

    final activeInvoices = allInvoices.where((i) => !i.isPaid).toList();
    final paidInvoices = allInvoices.where((i) => i.isPaid).toList();

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Tagihan & Pembayaran'),
          bottom: TabBar(
            tabs: [
              Tab(text: 'Tagihan Aktif (${activeInvoices.length})'),
              Tab(text: 'Riwayat Lunas (${paidInvoices.length})'),
            ],
          ),
        ),
        body: invoicesAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => EmptyStateView.error(
            message: error is PmsException
                ? error.message
                : PmsErrorMapper.map(error).message,
            onRetry: () => _refresh(ref),
          ),
          data: (_) => TabBarView(
            children: [
              _TenantInvoiceList(
                invoices: activeInvoices,
                kost: kost,
                emptyIcon: Icons.check_circle_outline_rounded,
                emptyTitle: 'Tidak Ada Tagihan Aktif',
                emptyMessage:
                    'Semua tagihan Anda saat ini sudah lunas. Tagihan bulan '
                    'berikutnya akan langsung muncul di sini.',
                onRefresh: () => _refresh(ref),
              ),
              _TenantInvoiceList(
                invoices: paidInvoices,
                kost: kost,
                emptyIcon: Icons.receipt_long_outlined,
                emptyTitle: 'Belum Ada Riwayat Lunas',
                emptyMessage:
                    'Setelah pembayaran Anda diverifikasi oleh pemilik kost, '
                    'kwitansi PDF resmi dapat diunduh di sini.',
                onRefresh: () => _refresh(ref),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TenantInvoiceList extends StatelessWidget {
  const _TenantInvoiceList({
    required this.invoices,
    required this.kost,
    required this.emptyIcon,
    required this.emptyTitle,
    required this.emptyMessage,
    required this.onRefresh,
  });

  final List<InvoiceModel> invoices;
  final KostProfile? kost;
  final IconData emptyIcon;
  final String emptyTitle;
  final String emptyMessage;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    if (invoices.isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(
              height: MediaQuery.of(context).size.height * 0.52,
              child: EmptyStateView(
                icon: emptyIcon,
                title: emptyTitle,
                message: emptyMessage,
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      color: AppColors.primary,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        itemCount: invoices.length,
        separatorBuilder: (context, index) =>
            const SizedBox(height: AppSpacing.sm),
        itemBuilder: (context, index) {
          final inv = invoices[index];
          return _TenantInvoiceCard(invoice: inv, kost: kost);
        },
      ),
    );
  }
}

class _TenantInvoiceCard extends StatelessWidget {
  const _TenantInvoiceCard({required this.invoice, required this.kost});

  final InvoiceModel invoice;
  final KostProfile? kost;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final countdown = invoice.dueCountdown;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => TenantInvoiceDetailScreen(invoiceId: invoice.id),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          invoice.periodLabel,
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${invoice.invoiceNumber} • Tempo ${DateHelper.formatShort(invoice.dueDate)}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  StatusBadge.invoice(invoice.status, dense: true),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          invoice.isPaid
                              ? 'Total Dibayar'
                              : (invoice.isPartial
                                  ? 'Sisa Tagihan (DP ${CurrencyFormatter.format(invoice.paidAmount)})'
                                  : 'Total Tagihan'),
                          style: theme.textTheme.bodySmall,
                        ),
                        Text(
                          CurrencyFormatter.format(
                            invoice.isPaid
                                ? invoice.paidAmount
                                : invoice.remainingAmount,
                          ),
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: invoice.isPaid
                                ? AppColors.success
                                : AppColors.primary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!invoice.isPaid)
                    Text(
                      countdown.shortLabel,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: countdown.isOverdue
                            ? AppColors.danger
                            : AppColors.warning,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
              if (invoice.rejectionNote != null &&
                  invoice.rejectionNote!.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Ditolak: ${invoice.rejectionNote}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.danger,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const Divider(height: AppSpacing.lg),
              if (invoice.isPaid && kost != null)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: () => ReceiptPdfGenerator.previewOrPrint(
                      context,
                      invoice: invoice,
                      kost: kost!,
                    ),
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                    label: const Text('Unduh / Bagikan Kwitansi PDF'),
                  ),
                )
              else
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (invoice.hasReceipt && kost != null)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 40),
                        ),
                        onPressed: () => ReceiptPdfGenerator.previewOrPrint(
                          context,
                          invoice: invoice,
                          kost: kost!,
                        ),
                        icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                        label: const Text('Kwitansi DP'),
                      ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              TenantInvoiceDetailScreen(invoiceId: invoice.id),
                        ),
                      ),
                      child: Text(
                        invoice.isPendingVerification
                            ? 'Lihat Status'
                            : 'Bayar & Unggah Bukti',
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
