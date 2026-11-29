import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_helper.dart';
import '../../core/utils/receipt_pdf_generator.dart';
import '../../core/utils/whatsapp_helper.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/models/models.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/providers/core_providers.dart';
import '../../shared/providers/owner_providers.dart';
import '../../shared/widgets/widgets.dart';
import 'finance_report_screen.dart';
import 'invoice_detail_owner_screen.dart';

/// Halaman Manajemen Tagihan Pemilik Kost:
/// - 5 tab filter nyata: `Menunggu Verifikasi` (dengan badge angka),
///   `Belum Bayar & Menunggak`, `DP / Cicilan`, `Lunas`, dan `Semua`.
/// - Tombol "Buat Tagihan Massal" (RPC `generate_monthly_invoices`) &
///   "Buat Tagihan Satuan".
/// - Pintasan 1-klik Pengingat WhatsApp, Kwitansi PDF, dan Laporan Laba Rugi.
class BillingScreen extends ConsumerStatefulWidget {
  const BillingScreen({super.key});

  @override
  ConsumerState<BillingScreen> createState() => _BillingScreenState();
}

class _BillingScreenState extends ConsumerState<BillingScreen> {
  Future<void> _refresh() =>
      ref.read(ownerDataControllerProvider).refreshAll(syncOverdue: true);

  Future<void> _openBulkInvoiceSheet() async {
    final kost = ref.read(currentKostProfileProvider);
    if (kost == null) return;
    final created = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _BulkInvoiceSheet(kost: kost),
    );
    if (created != null && mounted) {
      ref.read(ownerDataControllerProvider).invalidateInvoices();
      _showSnackBar(
        created == 0
            ? 'Semua penghuni aktif sudah memiliki tagihan untuk periode tersebut.'
            : '$created tagihan baru berhasil dibuat!',
        isError: false,
      );
    }
  }

  Future<void> _openSingleInvoiceSheet() async {
    final kost = ref.read(currentKostProfileProvider);
    if (kost == null) return;
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _SingleInvoiceSheet(kost: kost),
    );
    if (created == true && mounted) {
      ref.read(ownerDataControllerProvider).invalidateInvoices();
      _showSnackBar('Tagihan satuan berhasil dibuat!', isError: false);
    }
  }

  Future<void> _sendReminderWa(InvoiceModel invoice, KostProfile kost) async {
    final phone = invoice.tenantPhone;
    if (phone == null || phone.trim().isEmpty) {
      _showSnackBar('Nomor WhatsApp penghuni belum tercatat.', isError: true);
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

  void _openFinanceReport() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const FinanceReportScreen()),
    );
  }

  void _openDetail(InvoiceModel invoice) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => InvoiceDetailOwnerScreen(invoiceId: invoice.id),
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
    final invoicesAsync = ref.watch(ownerInvoicesProvider);
    final kost = ref.watch(currentKostProfileProvider);
    final allInvoices = invoicesAsync.valueOrNull ?? const <InvoiceModel>[];

    final pendingList = allInvoices
        .where((i) => i.status == InvoiceStatus.pendingVerification)
        .toList();
    final unpaidAndOverdueList = allInvoices
        .where((i) =>
            i.status == InvoiceStatus.overdue ||
            i.status == InvoiceStatus.unpaid)
        .toList()
      ..sort((a, b) {
        // Prioritaskan yang menunggak di paling atas.
        if (a.isOverdue != b.isOverdue) return a.isOverdue ? -1 : 1;
        return a.dueDate.compareTo(b.dueDate);
      });
    final partialList =
        allInvoices.where((i) => i.status == InvoiceStatus.partial).toList();
    final paidList =
        allInvoices.where((i) => i.status == InvoiceStatus.paid).toList();

    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Tagihan & Keuangan'),
          actions: [
            TextButton.icon(
              onPressed: _openFinanceReport,
              icon: const Icon(Icons.analytics_outlined, size: 18),
              label: const Text('Laba Rugi'),
            ),
            const SizedBox(width: AppSpacing.xs),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Menunggu Verifikasi'),
                    if (pendingList.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.warning,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${pendingList.length}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Tab(text: 'Belum Bayar & Menunggak (${unpaidAndOverdueList.length})'),
              Tab(text: 'DP / Cicilan (${partialList.length})'),
              Tab(text: 'Lunas (${paidList.length})'),
              Tab(text: 'Semua (${allInvoices.length})'),
            ],
          ),
        ),
        body: Column(
          children: [
            // Bar Aksi Utama: Tagihan Massal & Tagihan Satuan
            Container(
              color: AppColors.surface,
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                        ),
                      ),
                      onPressed: _openBulkInvoiceSheet,
                      icon: const Icon(Icons.bolt_rounded, size: 18),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Buat Tagihan Massal'),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                        ),
                      ),
                      onPressed: _openSingleInvoiceSheet,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Buat Tagihan Satuan'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Daftar Tagihan per Tab
            Expanded(
              child: invoicesAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => EmptyStateView.error(
                  message: error is PmsException
                      ? error.message
                      : PmsErrorMapper.map(error).message,
                  onRetry: _refresh,
                ),
                data: (_) => TabBarView(
                  children: [
                    _InvoiceListTab(
                      invoices: pendingList,
                      kost: kost,
                      emptyTitle: 'Tidak Ada Bukti Menunggu',
                      emptyMessage:
                          'Bukti transfer baru yang diunggah penghuni akan '
                          'muncul di sini untuk Anda verifikasi.',
                      emptyIcon: Icons.fact_check_outlined,
                      onRefresh: _refresh,
                      onTapInvoice: _openDetail,
                      onSendWa: (inv) {
                        if (kost != null) _sendReminderWa(inv, kost);
                      },
                    ),
                    _InvoiceListTab(
                      invoices: unpaidAndOverdueList,
                      kost: kost,
                      emptyTitle: 'Tidak Ada Tagihan Tertunggak',
                      emptyMessage:
                          'Seluruh tagihan aktif sudah lunas atau sedang menunggu '
                          'verifikasi. Anda dapat membuat tagihan bulan baru di atas.',
                      emptyIcon: Icons.check_circle_outline_rounded,
                      onRefresh: _refresh,
                      onTapInvoice: _openDetail,
                      onSendWa: (inv) {
                        if (kost != null) _sendReminderWa(inv, kost);
                      },
                    ),
                    _InvoiceListTab(
                      invoices: partialList,
                      kost: kost,
                      emptyTitle: 'Tidak Ada Pembayaran DP / Cicilan',
                      emptyMessage:
                          'Tagihan yang baru dibayar sebagian (DP) akan tampil di sini.',
                      emptyIcon: Icons.pie_chart_outline_rounded,
                      onRefresh: _refresh,
                      onTapInvoice: _openDetail,
                      onSendWa: (inv) {
                        if (kost != null) _sendReminderWa(inv, kost);
                      },
                    ),
                    _InvoiceListTab(
                      invoices: paidList,
                      kost: kost,
                      emptyTitle: 'Belum Ada Tagihan Lunas',
                      emptyMessage:
                          'Tagihan yang sudah disetujui lunas akan tampil lengkap '
                          'dengan tombol cetak Kwitansi PDF.',
                      emptyIcon: Icons.receipt_long_outlined,
                      onRefresh: _refresh,
                      onTapInvoice: _openDetail,
                      onSendWa: (inv) {
                        if (kost != null) _sendReminderWa(inv, kost);
                      },
                    ),
                    _InvoiceListTab(
                      invoices: allInvoices,
                      kost: kost,
                      emptyTitle: 'Belum Ada Tagihan',
                      emptyMessage:
                          'Klik "Buat Tagihan Massal" untuk menerbitkan tagihan '
                          'seluruh penghuni aktif dalam 1 klik.',
                      emptyIcon: Icons.receipt_long_outlined,
                      onRefresh: _refresh,
                      onTapInvoice: _openDetail,
                      onSendWa: (inv) {
                        if (kost != null) _sendReminderWa(inv, kost);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InvoiceListTab extends StatelessWidget {
  const _InvoiceListTab({
    required this.invoices,
    required this.kost,
    required this.emptyTitle,
    required this.emptyMessage,
    required this.emptyIcon,
    required this.onRefresh,
    required this.onTapInvoice,
    required this.onSendWa,
  });

  final List<InvoiceModel> invoices;
  final KostProfile? kost;
  final String emptyTitle;
  final String emptyMessage;
  final IconData emptyIcon;
  final Future<void> Function() onRefresh;
  final ValueChanged<InvoiceModel> onTapInvoice;
  final ValueChanged<InvoiceModel> onSendWa;

  @override
  Widget build(BuildContext context) {
    if (invoices.isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(
              height: MediaQuery.of(context).size.height * 0.5,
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
          return FadeSlideIn(
            index: index,
            child: _OwnerInvoiceCard(
              invoice: inv,
              kost: kost,
              onTap: () => onTapInvoice(inv),
              onSendWa: () => onSendWa(inv),
            ),
          );
        },
      ),
    );
  }
}

class _OwnerInvoiceCard extends StatelessWidget {
  const _OwnerInvoiceCard({
    required this.invoice,
    required this.kost,
    required this.onTap,
    required this.onSendWa,
  });

  final InvoiceModel invoice;
  final KostProfile? kost;
  final VoidCallback onTap;
  final VoidCallback onSendWa;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final countdown = invoice.dueCountdown;

    return PressableScale(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          border: Border.all(color: AppColors.border),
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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.tint(AppColors.primary, 0.1),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    ),
                    child: Text(
                      invoice.roomNumber ?? '-',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          invoice.tenantName ?? 'Penghuni Kost',
                          style: theme.textTheme.titleSmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${invoice.periodLabel} • Tempo ${DateHelper.formatShort(invoice.dueDate)}',
                          style: theme.textTheme.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 132),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.topRight,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            CurrencyFormatter.format(invoice.totalAmount),
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (invoice.isPartial)
                            Text(
                              'Sisa ${CurrencyFormatter.format(invoice.remainingAmount)}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.info,
                                fontWeight: FontWeight.w700,
                                fontSize: 11.5,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  StatusBadge.invoice(invoice.status, dense: true),
                  if (!invoice.isPaid)
                    StatusBadge(
                      label: countdown.shortLabel,
                      color: countdown.isOverdue
                          ? AppColors.danger
                          : (countdown.severity == DueSeverity.approaching ||
                                  countdown.isDueToday)
                              ? AppColors.warning
                              : AppColors.textSecondary,
                      dense: true,
                    ),
                  if (invoice.lateFee > 0)
                    StatusBadge(
                      label: 'Denda ${CurrencyFormatter.compact(invoice.lateFee)}',
                      color: AppColors.danger,
                      dense: true,
                    ),
                ],
              ),
              const Divider(height: AppSpacing.lg),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                alignment: WrapAlignment.end,
                children: [
                  if (invoice.isPendingVerification)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.warning,
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        textStyle: theme.textTheme.labelMedium,
                      ),
                      onPressed: onTap,
                      icon: const Icon(Icons.fact_check_rounded, size: 16),
                      label: const Text('Periksa Bukti'),
                    ),
                  if (!invoice.isPaid && !invoice.isPendingVerification)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.success,
                        side: const BorderSide(color: AppColors.success),
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        textStyle: theme.textTheme.labelMedium,
                      ),
                      onPressed: onSendWa,
                      icon: const Icon(Icons.chat_rounded, size: 16),
                      label: const Text('Ingatkan WA'),
                    ),
                  if (invoice.hasReceipt && kost != null)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        textStyle: theme.textTheme.labelMedium,
                      ),
                      onPressed: () => ReceiptPdfGenerator.previewOrPrint(
                        context,
                        invoice: invoice,
                        kost: kost!,
                      ),
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
                      label: const Text('Kwitansi PDF'),
                    ),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: onTap,
                    child: const Text('Detail →'),
                  ),
                ],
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

/// Bottom Sheet "Buat Tagihan Massal" (memilih Tahun, Bulan, Label Periode,
/// serta biaya utilitas default dari `KostProfile`).
class _BulkInvoiceSheet extends ConsumerStatefulWidget {
  const _BulkInvoiceSheet({required this.kost});

  final KostProfile kost;

  @override
  ConsumerState<_BulkInvoiceSheet> createState() => _BulkInvoiceSheetState();
}

class _BulkInvoiceSheetState extends ConsumerState<_BulkInvoiceSheet> {
  final _formKey = GlobalKey<FormState>();
  late int _selectedYear;
  late int _selectedMonth;
  late final TextEditingController _periodLabelController;
  late final TextEditingController _electricityController;
  late final TextEditingController _waterController;
  late final TextEditingController _wifiController;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    final now = DateHelper.clock();
    _selectedYear = now.year;
    _selectedMonth = now.month;
    _periodLabelController = TextEditingController(
      text: DateHelper.monthYearLabel(_selectedYear, _selectedMonth),
    );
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
    _periodLabelController.dispose();
    _electricityController.dispose();
    _waterController.dispose();
    _wifiController.dispose();
    super.dispose();
  }

  void _syncPeriodLabel() {
    _periodLabelController.text =
        DateHelper.monthYearLabel(_selectedYear, _selectedMonth);
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSubmitting = true);
    try {
      final count = await ref
          .read(pmsRepositoryProvider)
          .generateMonthlyInvoices(
            kostId: widget.kost.id,
            billingYear: _selectedYear,
            billingMonth: _selectedMonth,
            periodLabel: _periodLabelController.text.trim(),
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
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateHelper.clock();
    final years = [now.year - 1, now.year, now.year + 1];
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.sm,
        AppSpacing.xl,
        AppSpacing.xl + bottomInset,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Buat Tagihan Massal',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Otomatis menerbitkan tagihan untuk seluruh penghuni aktif '
                'yang belum ditagih pada periode ini.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<int>(
                      initialValue: _selectedMonth,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Bulan'),
                      items: [
                        for (var m = 1; m <= 12; m++)
                          DropdownMenuItem(
                            value: m,
                            child: Text(DateHelper.monthName(m)),
                          ),
                      ],
                      onChanged: _isSubmitting
                          ? null
                          : (v) {
                              if (v == null) return;
                              setState(() {
                                _selectedMonth = v;
                                _syncPeriodLabel();
                              });
                            },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<int>(
                      initialValue: _selectedYear,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Tahun'),
                      items: years
                          .map(
                            (y) => DropdownMenuItem(value: y, child: Text('$y')),
                          )
                          .toList(),
                      onChanged: _isSubmitting
                          ? null
                          : (v) {
                              if (v == null) return;
                              setState(() {
                                _selectedYear = v;
                                _syncPeriodLabel();
                              });
                            },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _periodLabelController,
                decoration: const InputDecoration(
                  labelText: 'Label Periode *',
                  hintText: 'Contoh: Desember 2026',
                ),
                validator: (v) => (v?.trim().isEmpty ?? true)
                    ? 'Label periode wajib diisi.'
                    : null,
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
                  labelText: 'Biaya WiFi',
                  prefixText: 'Rp ',
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              FilledButton.icon(
                onPressed: _isSubmitting ? null : _submit,
                icon: _isSubmitting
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
                  _isSubmitting ? 'Menerbitkan...' : 'Terbitkan Tagihan Massal',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom Sheet "Buat Tagihan Satuan" untuk tagihan khusus / penghuni baru.
class _SingleInvoiceSheet extends ConsumerStatefulWidget {
  const _SingleInvoiceSheet({required this.kost});

  final KostProfile kost;

  @override
  ConsumerState<_SingleInvoiceSheet> createState() =>
      _SingleInvoiceSheetState();
}

class _SingleInvoiceSheetState extends ConsumerState<_SingleInvoiceSheet> {
  final _formKey = GlobalKey<FormState>();
  String? _selectedTenantId;
  late DateTime _dueDate;
  late final TextEditingController _periodLabelController;
  late final TextEditingController _rentController;
  late final TextEditingController _electricityController;
  late final TextEditingController _waterController;
  late final TextEditingController _wifiController;
  late final TextEditingController _otherController;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    final now = DateHelper.clock();
    _dueDate = DateHelper.today().add(const Duration(days: 7));
    _periodLabelController = TextEditingController(
      text: DateHelper.monthYearLabel(now.year, now.month),
    );
    _rentController = TextEditingController();
    _electricityController = TextEditingController(
      text: CurrencyFormatter.formatPlain(widget.kost.defaultElectricityFee),
    );
    _waterController = TextEditingController(
      text: CurrencyFormatter.formatPlain(widget.kost.defaultWaterFee),
    );
    _wifiController = TextEditingController(
      text: CurrencyFormatter.formatPlain(widget.kost.defaultWifiFee),
    );
    _otherController = TextEditingController(text: '0');
  }

  @override
  void dispose() {
    _periodLabelController.dispose();
    _rentController.dispose();
    _electricityController.dispose();
    _waterController.dispose();
    _wifiController.dispose();
    _otherController.dispose();
    super.dispose();
  }

  void _applyTenantDefaults(TenantModel tenant) {
    final room = tenant.room;
    if (room != null) {
      final rent = room.priceFor(
        tenant.durationType,
        occupants: tenant.occupantsCount,
      );
      _rentController.text = CurrencyFormatter.formatPlain(rent);
    }
    final now = DateHelper.clock();
    _dueDate = DateHelper.dueDateFor(
      now.year,
      now.month,
      tenant.billingDayOfMonth,
    );
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
      locale: const Locale('id', 'ID'),
    );
    if (picked != null && mounted) setState(() => _dueDate = picked);
  }

  Future<void> _submit(TenantModel tenant) async {
    if (_isSubmitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSubmitting = true);
    try {
      final now = DateTime.now();
      final invoice = InvoiceModel(
        id: '',
        kostId: widget.kost.id,
        tenantId: tenant.id,
        roomId: tenant.roomId,
        invoiceNumber: '',
        periodLabel: _periodLabelController.text.trim(),
        billingYear: _dueDate.year,
        billingMonth: _dueDate.month,
        rentAmount: CurrencyFormatter.parse(_rentController.text),
        electricityFee: CurrencyFormatter.parse(_electricityController.text),
        waterFee: CurrencyFormatter.parse(_waterController.text),
        wifiFee: CurrencyFormatter.parse(_wifiController.text),
        otherFee: CurrencyFormatter.parse(_otherController.text),
        dueDate: _dueDate,
        status: _dueDate.isBefore(DateHelper.today())
            ? InvoiceStatus.overdue
            : InvoiceStatus.unpaid,
        createdAt: now,
        updatedAt: now,
      );

      await ref
          .read(pmsRepositoryProvider)
          .createInvoice(invoice, roomNumber: tenant.roomNumber);
      if (mounted) Navigator.of(context).pop(true);
    } on PmsException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: AppColors.danger),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tenantsAsync = ref.watch(ownerActiveTenantsProvider);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.sm,
        AppSpacing.xl,
        AppSpacing.xl + bottomInset,
      ),
      child: tenantsAsync.when(
        loading: () => const SizedBox(
          height: 160,
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (error, _) => EmptyStateView.error(
          compact: true,
          message: error is PmsException
              ? error.message
              : PmsErrorMapper.map(error).message,
        ),
        data: (tenants) {
          if (tenants.isEmpty) {
            return const EmptyStateView(
              compact: true,
              icon: Icons.people_outline_rounded,
              title: 'Belum Ada Penghuni Aktif',
              message:
                  'Lakukan check-in penghuni terlebih dahulu sebelum membuat tagihan.',
            );
          }

          if (_selectedTenantId == null) {
            _selectedTenantId = tenants.first.id;
            _applyTenantDefaults(tenants.first);
          }
          final selected = tenants.firstWhere(
            (t) => t.id == _selectedTenantId,
            orElse: () => tenants.first,
          );

          final total = CurrencyFormatter.parse(_rentController.text) +
              CurrencyFormatter.parse(_electricityController.text) +
              CurrencyFormatter.parse(_waterController.text) +
              CurrencyFormatter.parse(_wifiController.text) +
              CurrencyFormatter.parse(_otherController.text);

          return SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Buat Tagihan Satuan',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<String>(
                    initialValue: selected.id,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Pilih Penghuni *',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                    items: tenants
                        .map(
                          (t) => DropdownMenuItem(
                            value: t.id,
                            child: Text(
                              '${t.fullName} (Kamar ${t.roomNumber})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: _isSubmitting
                        ? null
                        : (id) {
                            if (id == null) return;
                            final target =
                                tenants.firstWhere((t) => t.id == id);
                            setState(() {
                              _selectedTenantId = id;
                              _applyTenantDefaults(target);
                            });
                          },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _periodLabelController,
                          decoration: const InputDecoration(
                            labelText: 'Periode *',
                            hintText: 'Desember 2026',
                          ),
                          validator: (v) => (v?.trim().isEmpty ?? true)
                              ? 'Wajib diisi.'
                              : null,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: InkWell(
                          onTap: _pickDueDate,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'Jatuh Tempo',
                            ),
                            child: Text(
                              DateHelper.formatShort(_dueDate),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _rentController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [RupiahInputFormatter(maxDigits: 9)],
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Sewa Kamar *',
                      prefixText: 'Rp ',
                    ),
                    validator: (v) => CurrencyFormatter.parse(v) <= 0
                        ? 'Nominal sewa wajib diisi.'
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _electricityController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [RupiahInputFormatter(maxDigits: 9)],
                          onChanged: (_) => setState(() {}),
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
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Air',
                            prefixText: 'Rp ',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _wifiController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [RupiahInputFormatter(maxDigits: 9)],
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'WiFi',
                            prefixText: 'Rp ',
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: TextFormField(
                          controller: _otherController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [RupiahInputFormatter(maxDigits: 9)],
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Biaya Lain',
                            prefixText: 'Rp ',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: AppColors.tint(AppColors.primary, 0.08),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    ),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Total Tagihan',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        Text(
                          CurrencyFormatter.format(total),
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  FilledButton.icon(
                    onPressed: _isSubmitting ? null : () => _submit(selected),
                    icon: _isSubmitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.save_outlined),
                    label: Text(
                      _isSubmitting ? 'Menyimpan...' : 'Simpan Tagihan Satuan',
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
