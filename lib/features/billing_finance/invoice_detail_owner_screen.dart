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

/// Layar Detail Tagihan & Verifikasi Pembayaran Pemilik Kost.
///
/// Mendukung:
/// - Pratinjau bukti transfer privat via [PrivateImagePreview] (Signed URL + zoom).
/// - 3 aksi verifikasi RPC `verify_invoice_payment`: Lunas Penuh, DP/Cicilan, Tolak.
/// - Pintasan Bayar Tunai Lunas (Cash), Pengingat WhatsApp, dan Kwitansi PDF.
class InvoiceDetailOwnerScreen extends ConsumerStatefulWidget {
  const InvoiceDetailOwnerScreen({super.key, required this.invoiceId});

  final String invoiceId;

  @override
  ConsumerState<InvoiceDetailOwnerScreen> createState() =>
      _InvoiceDetailOwnerScreenState();
}

class _InvoiceDetailOwnerScreenState
    extends ConsumerState<InvoiceDetailOwnerScreen> {
  bool _isProcessing = false;
  String _processingMessage = 'Memproses verifikasi...';

  InvoiceModel? _resolveInvoice() {
    final invoices = ref.watch(ownerInvoicesProvider).valueOrNull ?? const [];
    for (final inv in invoices) {
      if (inv.id == widget.invoiceId) return inv;
    }
    return null;
  }

  Future<void> _executeVerification({
    required InvoiceModel invoice,
    required bool approve,
    int? paidAmount,
    PaymentMethod method = PaymentMethod.transfer,
    String? rejectionNote,
    required String loadingMessage,
    required String successMessage,
  }) async {
    if (_isProcessing) return;
    setState(() {
      _isProcessing = true;
      _processingMessage = loadingMessage;
    });
    try {
      await ref.read(pmsRepositoryProvider).verifyInvoicePayment(
            invoiceId: invoice.id,
            approve: approve,
            paidAmount: paidAmount,
            method: method,
            rejectionNote: rejectionNote,
          );
      ref.read(ownerDataControllerProvider).invalidateInvoices();
      ref.invalidate(tenantInvoicesProvider(invoice.tenantId));
      if (mounted) _showSnackBar(successMessage, isError: false);
    } on PmsException catch (e) {
      if (mounted) _showSnackBar(e.message, isError: true);
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _showApproveFullDialog(InvoiceModel invoice) async {
    var selectedMethod = invoice.paymentMethod ?? PaymentMethod.transfer;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          icon: const Icon(
            Icons.check_circle_rounded,
            color: AppColors.success,
            size: 44,
          ),
          title: const Text('Setujui Lunas Penuh?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Tagihan ${invoice.periodLabel} sebesar '
                '${CurrencyFormatter.format(invoice.totalAmount)} akan '
                'ditandai LUNAS dan kwitansi PDF langsung tersedia.',
              ),
              const SizedBox(height: AppSpacing.lg),
              DropdownButtonFormField<PaymentMethod>(
                initialValue: selectedMethod,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Metode Pembayaran',
                ),
                items: PaymentMethod.values
                    .map(
                      (m) => DropdownMenuItem(value: m, child: Text(m.label)),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => selectedMethod = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.success),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Setujui Lunas'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && mounted) {
      await _executeVerification(
        invoice: invoice,
        approve: true,
        paidAmount: invoice.totalAmount,
        method: selectedMethod,
        loadingMessage: 'Menyetujui pelunasan...',
        successMessage: 'Pembayaran disetujui LUNAS! Kwitansi PDF siap dicetak.',
      );
    }
  }

  Future<void> _showPartialPaymentDialog(InvoiceModel invoice) async {
    final formKey = GlobalKey<FormState>();
    final amountController = TextEditingController();
    var selectedMethod = invoice.paymentMethod ?? PaymentMethod.transfer;

    final result = await showDialog<(int, PaymentMethod)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final receivedNow = CurrencyFormatter.parse(amountController.text);
          final newCumulative = invoice.paidAmount + receivedNow;
          final remainingAfter =
              (invoice.totalAmount - newCumulative).clamp(0, invoice.totalAmount);

          return AlertDialog(
            title: const Text('Catat Pembayaran Sebagian / DP'),
            content: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Sisa tagihan saat ini: '
                      '${CurrencyFormatter.format(invoice.remainingAmount)}',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [RupiahInputFormatter(maxDigits: 9)],
                      autofocus: true,
                      onChanged: (_) => setDialogState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Nominal Diterima Kali Ini *',
                        prefixText: 'Rp ',
                      ),
                      validator: (v) {
                        final amt = CurrencyFormatter.parse(v);
                        if (amt <= 0) {
                          return 'Masukkan nominal lebih dari Rp 0.';
                        }
                        if (amt > invoice.remainingAmount) {
                          return 'Melebihi sisa tagihan (${CurrencyFormatter.format(invoice.remainingAmount)}).';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    DropdownButtonFormField<PaymentMethod>(
                      initialValue: selectedMethod,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Metode Pembayaran',
                      ),
                      items: PaymentMethod.values
                          .map(
                            (m) =>
                                DropdownMenuItem(value: m, child: Text(m.label)),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setDialogState(() => selectedMethod = v);
                      },
                    ),
                    if (receivedNow > 0) ...[
                      const SizedBox(height: AppSpacing.md),
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusSm),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          children: [
                            _CompactRow(
                              label: 'Total Terbayar Baru',
                              value: CurrencyFormatter.format(newCumulative),
                              valueColor: AppColors.info,
                            ),
                            const SizedBox(height: 4),
                            _CompactRow(
                              label: 'Sisa Setelah Bayar',
                              value: CurrencyFormatter.format(remainingAfter),
                              valueColor: remainingAfter == 0
                                  ? AppColors.success
                                  : AppColors.danger,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Batal'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.info),
                onPressed: () {
                  if (!(formKey.currentState?.validate() ?? false)) return;
                  Navigator.of(ctx).pop(
                    (CurrencyFormatter.parse(amountController.text), selectedMethod),
                  );
                },
                child: const Text('Simpan DP / Cicilan'),
              ),
            ],
          );
        },
      ),
    );
    amountController.dispose();

    if (result != null && mounted) {
      final (receivedNow, method) = result;
      final newCumulative = invoice.paidAmount + receivedNow;
      final becomesPaid = newCumulative >= invoice.totalAmount;
      await _executeVerification(
        invoice: invoice,
        approve: true,
        paidAmount: newCumulative,
        method: method,
        loadingMessage: 'Mencatat pembayaran...',
        successMessage: becomesPaid
            ? 'Cicilan terakhir diterima — tagihan kini LUNAS!'
            : 'Pembayaran DP ${CurrencyFormatter.format(receivedNow)} tercatat.',
      );
    }
  }

  Future<void> _showRejectProofDialog(InvoiceModel invoice) async {
    final formKey = GlobalKey<FormState>();
    final noteController = TextEditingController();
    const quickReasons = [
      'Nominal transfer tidak sesuai tagihan',
      'Foto bukti transfer buram / tidak terbaca',
      'Dana belum masuk pada mutasi rekening',
    ];

    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(
          Icons.cancel_outlined,
          color: AppColors.danger,
          size: 42,
        ),
        title: const Text('Tolak Bukti Transfer'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Alasan penolakan akan langsung tampil di HP penghuni agar '
                  'mereka dapat mengunggah bukti yang benar.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final preset in quickReasons)
                      ActionChip(
                        label: Text(preset, style: const TextStyle(fontSize: 11.5)),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => noteController.text = preset,
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: noteController,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Alasan Penolakan *',
                    hintText: 'Jelaskan kendala bukti transfer...',
                    alignLabelWithHint: true,
                  ),
                  validator: (v) => (v?.trim().isEmpty ?? true)
                      ? 'Alasan penolakan wajib diisi.'
                      : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () {
              if (!(formKey.currentState?.validate() ?? false)) return;
              Navigator.of(ctx).pop(noteController.text.trim());
            },
            child: const Text('Tolak Bukti'),
          ),
        ],
      ),
    );
    noteController.dispose();

    if (reason != null && mounted) {
      await _executeVerification(
        invoice: invoice,
        approve: false,
        rejectionNote: reason,
        loadingMessage: 'Menolak bukti transfer...',
        successMessage: 'Bukti transfer ditolak dan catatan dikirim ke penghuni.',
      );
    }
  }

  Future<void> _confirmCashPaid(InvoiceModel invoice) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(
          Icons.payments_rounded,
          color: AppColors.success,
          size: 42,
        ),
        title: const Text('Tandai Bayar Tunai Lunas?'),
        content: Text(
          'Konfirmasi bahwa ${invoice.tenantName ?? 'penghuni'} telah '
          'membayar sisa tagihan sebesar '
          '${CurrencyFormatter.format(invoice.remainingAmount)} secara tunai '
          '(cash) di tempat.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.success),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Ya, Lunas Tunai'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await _executeVerification(
        invoice: invoice,
        approve: true,
        paidAmount: invoice.totalAmount,
        method: PaymentMethod.cash,
        loadingMessage: 'Mencatat pembayaran tunai...',
        successMessage: 'Tagihan ditandai LUNAS (Tunai).',
      );
    }
  }

  Future<void> _confirmDeleteInvoice(InvoiceModel invoice) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Tagihan?'),
        content: Text(
          'Tagihan ${invoice.invoiceNumber} (${invoice.periodLabel}) akan '
          'dihapus permanen dari sistem.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    setState(() {
      _isProcessing = true;
      _processingMessage = 'Menghapus tagihan...';
    });
    try {
      await ref.read(pmsRepositoryProvider).deleteInvoice(invoice.id);
      ref.read(ownerDataControllerProvider).invalidateInvoices();
      ref.invalidate(tenantInvoicesProvider(invoice.tenantId));
      if (!mounted) return;
      _showSnackBar('Tagihan dihapus.', isError: false);
      Navigator.of(context).pop();
    } on PmsException catch (e) {
      if (mounted) _showSnackBar(e.message, isError: true);
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _sendReminderWa(InvoiceModel invoice, KostProfile kost) async {
    final phone = invoice.tenantPhone;
    if (phone == null || phone.trim().isEmpty) {
      _showSnackBar('Nomor WhatsApp penghuni tidak ditemukan.', isError: true);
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
    final invoice = _resolveInvoice();
    final kost = ref.watch(currentKostProfileProvider);
    final theme = Theme.of(context);

    if (invoice == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Detail Tagihan')),
        body: EmptyStateView(
          icon: Icons.receipt_long_outlined,
          title: 'Tagihan Tidak Ditemukan',
          message: 'Data tagihan mungkin telah dihapus atau diperbarui.',
          actionLabel: 'Kembali',
          actionIcon: Icons.arrow_back_rounded,
          onAction: () => Navigator.of(context).pop(),
        ),
      );
    }

    final countdown = invoice.dueCountdown;

    return LoadingOverlay(
      isLoading: _isProcessing,
      message: _processingMessage,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Detail & Verifikasi'),
          actions: [
            if (!invoice.isPaid && kost != null)
              IconButton(
                tooltip: 'Kirim Pengingat WhatsApp',
                icon: const Icon(Icons.chat_rounded, color: AppColors.success),
                onPressed: () => _sendReminderWa(invoice, kost),
              ),
            if (!invoice.isPaid)
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'delete') _confirmDeleteInvoice(invoice);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(Icons.delete_outline_rounded,
                            color: AppColors.danger, size: 20),
                        SizedBox(width: 8),
                        Text('Hapus Tagihan'),
                      ],
                    ),
                  ),
                ],
              ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.xxl,
          ),
          children: [
            // 1. Kartu Header Tagihan & Status
            Card(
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
                                invoice.periodLabel,
                                style: theme.textTheme.titleLarge,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                invoice.invoiceNumber,
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        StatusBadge.invoice(invoice.status),
                      ],
                    ),
                    const Divider(height: AppSpacing.xl),
                    _CompactRow(
                      label: 'Penghuni',
                      value: invoice.tenantName ?? '-',
                    ),
                    const SizedBox(height: 6),
                    _CompactRow(
                      label: 'Kamar',
                      value: 'Kamar ${invoice.roomNumber ?? '-'}',
                    ),
                    const SizedBox(height: 6),
                    _CompactRow(
                      label: 'Jatuh Tempo',
                      value: invoice.isPaid
                          ? DateHelper.formatMedium(invoice.dueDate)
                          : '${DateHelper.formatMedium(invoice.dueDate)} (${countdown.shortLabel})',
                      valueColor: (!invoice.isPaid && countdown.isOverdue)
                          ? AppColors.danger
                          : null,
                    ),
                    if (invoice.paymentMethod != null) ...[
                      const SizedBox(height: 6),
                      _CompactRow(
                        label: 'Metode Bayar',
                        value: invoice.paymentMethod!.label,
                      ),
                    ],
                    if (invoice.paidAt != null) ...[
                      const SizedBox(height: 6),
                      _CompactRow(
                        label: 'Tanggal Lunas',
                        value: DateHelper.formatDateTime(invoice.paidAt),
                        valueColor: AppColors.success,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // Catatan penolakan sebelumnya (jika ada)
            if (invoice.rejectionNote != null &&
                invoice.rejectionNote!.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.tint(AppColors.danger, 0.1),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(
                    color: AppColors.tint(AppColors.danger, 0.35),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      color: AppColors.danger,
                      size: 20,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Catatan Penolakan Sebelumnya',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: AppColors.danger,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            invoice.rejectionNote!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],

            // 2. Rincian Biaya Lengkap
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Rincian Tagihan', style: theme.textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.md),
                    _AmountRow(label: 'Sewa Kamar', amount: invoice.rentAmount),
                    _AmountRow(
                      label: 'Biaya Listrik',
                      amount: invoice.electricityFee,
                    ),
                    _AmountRow(label: 'Biaya Air', amount: invoice.waterFee),
                    _AmountRow(label: 'Biaya WiFi', amount: invoice.wifiFee),
                    if (invoice.otherFee > 0)
                      _AmountRow(
                        label: 'Biaya Lainnya',
                        amount: invoice.otherFee,
                      ),
                    if (invoice.lateFee > 0)
                      _AmountRow(
                        label: 'Denda Keterlambatan',
                        amount: invoice.lateFee,
                        color: AppColors.danger,
                      ),
                    const Divider(height: AppSpacing.xl),
                    _AmountRow(
                      label: 'Total Tagihan',
                      amount: invoice.totalAmount,
                      bold: true,
                    ),
                    _AmountRow(
                      label: 'Sudah Dibayar',
                      amount: invoice.paidAmount,
                      color: AppColors.success,
                      bold: true,
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: invoice.remainingAmount == 0
                            ? AppColors.tint(AppColors.success, 0.1)
                            : AppColors.tint(AppColors.primary, 0.08),
                        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Sisa Harus Dibayar',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                CurrencyFormatter.format(
                                    invoice.remainingAmount),
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: invoice.remainingAmount == 0
                                      ? AppColors.success
                                      : AppColors.primary,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // 3. Foto Bukti Transfer (Signed URL Privat)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.receipt_outlined,
                          size: 20,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            'Bukti Transfer Penghuni',
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                        if (invoice.hasPaymentProof)
                          Text(
                            'Ketuk untuk zoom',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.textMuted,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    PrivateImagePreview(
                      path: invoice.paymentProofPath,
                      width: double.infinity,
                      height: 220,
                      emptyLabel: 'Belum ada bukti transfer yang diunggah penghuni',
                      heroTag: 'proof_${invoice.id}',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // 4. Tombol Kwitansi PDF (Tersedia pada setiap tagihan Lunas atau DP)
            if (invoice.hasReceipt && kost != null) ...[
              FilledButton.icon(
                onPressed: () => ReceiptPdfGenerator.previewOrPrint(
                  context,
                  invoice: invoice,
                  kost: kost,
                ),
                icon: const Icon(Icons.picture_as_pdf_rounded),
                label: const Text('Pratinjau / Cetak / Bagikan Kwitansi PDF'),
              ),
              const SizedBox(height: AppSpacing.md),
            ],

            // 5. Panel Verifikasi Pembayaran Pemilik (untuk tagihan belum lunas)
            if (!invoice.isPaid) ...[
              Text('Tindakan Verifikasi Pemilik',
                  style: theme.textTheme.titleMedium),
              const SizedBox(height: AppSpacing.sm),

              // Opsi 1: Setujui Lunas Penuh
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.success),
                onPressed: _isProcessing
                    ? null
                    : () => _showApproveFullDialog(invoice),
                icon: const Icon(Icons.verified_rounded),
                label: const Text('Setujui Lunas Penuh'),
              ),
              const SizedBox(height: AppSpacing.sm),

              // Opsi 2: Catat Pembayaran Sebagian / DP
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.tint(AppColors.info, 0.14),
                  foregroundColor: AppColors.info,
                  minimumSize: const Size(double.infinity, 50),
                ),
                onPressed: _isProcessing
                    ? null
                    : () => _showPartialPaymentDialog(invoice),
                icon: const Icon(Icons.pie_chart_outline_rounded),
                label: const Text('Catat Pembayaran Sebagian / DP'),
              ),
              const SizedBox(height: AppSpacing.sm),

              // Opsi Bayar Tunai Lunas langsung di tempat
              OutlinedButton.icon(
                onPressed:
                    _isProcessing ? null : () => _confirmCashPaid(invoice),
                icon: const Icon(Icons.payments_outlined),
                label: const Text('Tandai Bayar Tunai Lunas (Cash)'),
              ),

              // Opsi 3: Tolak Bukti Transfer (bila penghuni sudah unggah bukti)
              if (invoice.isPendingVerification || invoice.hasPaymentProof) ...[
                const SizedBox(height: AppSpacing.sm),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    side: const BorderSide(color: AppColors.danger),
                  ),
                  onPressed: _isProcessing
                      ? null
                      : () => _showRejectProofDialog(invoice),
                  icon: const Icon(Icons.cancel_outlined),
                  label: const Text('Tolak Bukti Transfer'),
                ),
              ],

              // 1-Klik Kirim Pengingat WhatsApp
              if (kost != null) ...[
                const SizedBox(height: AppSpacing.md),
                TextButton.icon(
                  onPressed: () => _sendReminderWa(invoice, kost),
                  icon: const Icon(Icons.chat_rounded, color: AppColors.success),
                  label: const Text('Kirim Pengingat Tagihan via WhatsApp'),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _CompactRow extends StatelessWidget {
  const _CompactRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 112,
          child: Text(label, style: theme.textTheme.bodySmall),
        ),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: valueColor,
            ),
          ),
        ),
      ],
    );
  }
}

class _AmountRow extends StatelessWidget {
  const _AmountRow({
    required this.label,
    required this.amount,
    this.color,
    this.bold = false,
  });

  final String label;
  final int amount;
  final Color? color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: bold
                  ? theme.textTheme.titleSmall
                  : theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
            ),
          ),
          Text(
            CurrencyFormatter.format(amount),
            style: (bold ? theme.textTheme.titleSmall : theme.textTheme.bodyMedium)
                ?.copyWith(
              color: color,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
