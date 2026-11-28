import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_helper.dart';
import '../../core/utils/receipt_pdf_generator.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/data/storage_service.dart';
import '../../shared/models/models.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/providers/core_providers.dart';
import '../../shared/providers/tenant_providers.dart';
import '../../shared/widgets/widgets.dart';

/// Halaman Detail Tagihan & Pembayaran Penghuni Kost.
///
/// Menampilkan:
/// - Rincian biaya lengkap (sewa, listrik, air, WiFi, biaya lain, denda, DP, sisa).
/// - Kartu Rekening Bank Pemilik + tombol Salin.
/// - Gambar QRIS Pemilik (jika ada, bisa diklik untuk zoom layar penuh).
/// - Tombol "Unggah Bukti Transfer" → upload ke `kost-private-docs` path
///   `{kostId}/payments/{authUserId}/{uuid}.jpg` → update invoice menjadi
///   `pending_verification`.
/// - Tombol Kwitansi PDF bila sudah Lunas atau DP.
class TenantInvoiceDetailScreen extends ConsumerStatefulWidget {
  const TenantInvoiceDetailScreen({super.key, required this.invoiceId});

  final String invoiceId;

  @override
  ConsumerState<TenantInvoiceDetailScreen> createState() =>
      _TenantInvoiceDetailScreenState();
}

class _TenantInvoiceDetailScreenState
    extends ConsumerState<TenantInvoiceDetailScreen> {
  final _imagePicker = ImagePicker();
  PaymentMethod _selectedMethod = PaymentMethod.transfer;
  bool _isUploading = false;
  String _loadingMessage = 'Mengunggah bukti transfer...';

  InvoiceModel? _resolveInvoice() {
    final invoices = ref.watch(tenantMyInvoicesProvider).valueOrNull ?? const [];
    for (final inv in invoices) {
      if (inv.id == widget.invoiceId) return inv;
    }
    return null;
  }

  Future<void> _pickAndUploadProof(
    InvoiceModel invoice,
    ImageSource source,
  ) async {
    if (_isUploading) return;
    final authUserId = ref.read(authContextProvider).valueOrNull?.user?.id ??
        ref.read(pmsRepositoryProvider).currentUserId;
    if (authUserId == null || authUserId.isEmpty) {
      _showSnackBar(
        'Sesi Anda telah berakhir. Silakan masuk kembali.',
        isError: true,
      );
      return;
    }

    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.lengthInBytes > StorageService.maxFileSizeBytes) {
        if (mounted) {
          _showSnackBar(
            'Ukuran foto terlalu besar. Maksimal 5 MB.',
            isError: true,
          );
        }
        return;
      }

      if (!mounted) return;
      setState(() {
        _isUploading = true;
        _loadingMessage = 'Mengunggah bukti transfer...';
      });

      final path = await ref.read(storageServiceProvider).uploadPrivateDocument(
            kostId: invoice.kostId,
            folder: StorageFolders.payments,
            bytes: bytes,
            userId: authUserId,
          );

      if (mounted) {
        setState(() => _loadingMessage = 'Mengirim ke pemilik kost...');
      }

      await ref.read(pmsRepositoryProvider).submitPaymentProof(
            invoiceId: invoice.id,
            proofPath: path,
            method: _selectedMethod,
          );

      ref.invalidate(tenantMyInvoicesProvider);
      if (!mounted) return;
      _showSnackBar(
        'Bukti pembayaran berhasil dikirim! Menunggu verifikasi pemilik.',
        isError: false,
      );
    } on PmsException catch (e) {
      if (mounted) _showSnackBar(e.message, isError: true);
    } catch (_) {
      if (mounted) {
        _showSnackBar(
          'Gagal mengunggah bukti pembayaran. Silakan coba lagi.',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _showUploadSourceSheet(InvoiceModel invoice) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  0,
                  AppSpacing.xl,
                  AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Unggah Bukti Pembayaran',
                      style: Theme.of(ctx).textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SegmentedButton<PaymentMethod>(
                      segments: const [
                        ButtonSegment(
                          value: PaymentMethod.transfer,
                          label: Text('Transfer Bank'),
                          icon: Icon(Icons.account_balance_outlined, size: 17),
                        ),
                        ButtonSegment(
                          value: PaymentMethod.qris,
                          label: Text('QRIS'),
                          icon: Icon(Icons.qr_code_2_rounded, size: 17),
                        ),
                      ],
                      selected: {_selectedMethod},
                      onSelectionChanged: (set) {
                        setState(() => _selectedMethod = set.first);
                      },
                    ),
                  ],
                ),
              ),
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Ambil Foto dengan Kamera'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _pickAndUploadProof(invoice, ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Pilih Screenshot / Foto dari Galeri'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _pickAndUploadProof(invoice, ImageSource.gallery);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openQrisFullscreen(String qrisUrl) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            title: const Text('QRIS Pembayaran Kost'),
          ),
          body: InteractiveViewer(
            minScale: 1,
            maxScale: 5,
            child: Center(
              child: Container(
                margin: const EdgeInsets.all(AppSpacing.lg),
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                ),
                child: CachedNetworkImage(
                  imageUrl: qrisUrl,
                  fit: BoxFit.contain,
                  placeholder: (context, url) =>
                      const CircularProgressIndicator(),
                  errorWidget: (context, url, error) => const Icon(
                    Icons.broken_image_outlined,
                    size: 48,
                  ),
                ),
              ),
            ),
          ),
        ),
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
          message: 'Data tagihan tidak tersedia atau sedang dimuat ulang.',
          actionLabel: 'Kembali',
          actionIcon: Icons.arrow_back_rounded,
          onAction: () => Navigator.of(context).pop(),
        ),
      );
    }

    final countdown = invoice.dueCountdown;

    return LoadingOverlay(
      isLoading: _isUploading,
      message: _loadingMessage,
      child: Scaffold(
        appBar: AppBar(
          title: Text('Tagihan ${invoice.periodLabel}'),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.xxl,
          ),
          children: [
            // 1. Kartu Ringkasan Tagihan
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
                    _InfoLine(
                      label: 'Kamar',
                      value: 'Kamar ${invoice.roomNumber ?? '-'}',
                    ),
                    const SizedBox(height: 6),
                    _InfoLine(
                      label: 'Jatuh Tempo',
                      value: invoice.isPaid
                          ? DateHelper.formatMedium(invoice.dueDate)
                          : '${DateHelper.formatMedium(invoice.dueDate)} (${countdown.longLabel})',
                      valueColor: (!invoice.isPaid && countdown.isOverdue)
                          ? AppColors.danger
                          : null,
                    ),
                    if (invoice.paidAt != null) ...[
                      const SizedBox(height: 6),
                      _InfoLine(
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

            // Alasan penolakan jika ada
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
                      Icons.error_outline_rounded,
                      color: AppColors.danger,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Bukti Pembayaran Ditolak Pemilik',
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
                    Text('Rincian Biaya', style: theme.textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.md),
                    _CostRow(label: 'Sewa Kamar', amount: invoice.rentAmount),
                    _CostRow(
                      label: 'Biaya Listrik',
                      amount: invoice.electricityFee,
                    ),
                    _CostRow(label: 'Biaya Air', amount: invoice.waterFee),
                    _CostRow(label: 'Biaya WiFi', amount: invoice.wifiFee),
                    if (invoice.otherFee > 0)
                      _CostRow(label: 'Biaya Lainnya', amount: invoice.otherFee),
                    if (invoice.lateFee > 0)
                      _CostRow(
                        label: 'Denda Keterlambatan',
                        amount: invoice.lateFee,
                        color: AppColors.danger,
                      ),
                    const Divider(height: AppSpacing.xl),
                    _CostRow(
                      label: 'Total Tagihan',
                      amount: invoice.totalAmount,
                      bold: true,
                    ),
                    if (invoice.paidAmount > 0)
                      _CostRow(
                        label: 'Sudah Dibayar',
                        amount: invoice.paidAmount,
                        color: AppColors.success,
                        bold: true,
                      ),
                    const SizedBox(height: 6),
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
                              invoice.remainingAmount == 0
                                  ? 'Status Pelunasan'
                                  : 'Total yang Harus Dibayar',
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                          Text(
                            invoice.remainingAmount == 0
                                ? 'LUNAS'
                                : CurrencyFormatter.format(
                                    invoice.remainingAmount,
                                  ),
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: invoice.remainingAmount == 0
                                  ? AppColors.success
                                  : AppColors.primary,
                              fontWeight: FontWeight.w800,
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

            // 3. Rekening Bank & QRIS Pemilik (untuk tagihan belum lunas)
            if (!invoice.isPaid && kost != null) ...[
              if (kost.hasBankInfo)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.account_balance_rounded,
                              size: 20,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                'Transfer ke Rekening Pemilik',
                                style: theme.textTheme.titleSmall,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusMd),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      kost.bankName,
                                      style: theme.textTheme.labelMedium?.copyWith(
                                        color: AppColors.primary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    SelectableText(
                                      kost.bankAccountNumber,
                                      style: theme.textTheme.titleLarge?.copyWith(
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.0,
                                      ),
                                    ),
                                    Text(
                                      'a.n. ${kost.bankAccountHolder}',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 40),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                ),
                                onPressed: () async {
                                  await Clipboard.setData(
                                    ClipboardData(text: kost.bankAccountNumber),
                                  );
                                  if (context.mounted) {
                                    _showSnackBar(
                                      'Nomor rekening disalin.',
                                      isError: false,
                                    );
                                  }
                                },
                                icon: const Icon(Icons.copy_rounded, size: 16),
                                label: const Text('Salin'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              if (kost.hasQris) ...[
                const SizedBox(height: AppSpacing.md),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.qr_code_2_rounded,
                              size: 20,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                'Scan QRIS Pemilik',
                                style: theme.textTheme.titleSmall,
                              ),
                            ),
                            Text(
                              'Ketuk untuk perbesar',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        GestureDetector(
                          onTap: () => _openQrisFullscreen(kost.qrisImageUrl!),
                          child: ClipRRect(
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusMd),
                            child: Container(
                              width: double.infinity,
                              height: 220,
                              color: AppColors.background,
                              child: CachedNetworkImage(
                                imageUrl: kost.qrisImageUrl!,
                                fit: BoxFit.contain,
                                placeholder: (context, url) => const Center(
                                  child: CircularProgressIndicator(),
                                ),
                                errorWidget: (context, url, error) =>
                                    const Center(
                                  child: Icon(Icons.broken_image_outlined),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],

            // 4. Pratinjau Bukti Pembayaran yang Pernah Diunggah
            if (invoice.hasPaymentProof) ...[
              const SizedBox(height: AppSpacing.md),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Bukti Transfer Anda',
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      PrivateImagePreview(
                        path: invoice.paymentProofPath,
                        width: double.infinity,
                        height: 200,
                        heroTag: 'tenant_proof_${invoice.id}',
                      ),
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: AppSpacing.lg),

            // 5. Tombol Unggah Bukti Transfer (sesuai RLS)
            if (invoice.canSubmitProof)
              FilledButton.icon(
                onPressed: _isUploading
                    ? null
                    : () => _showUploadSourceSheet(invoice),
                icon: const Icon(Icons.upload_file_rounded),
                label: Text(
                  invoice.isPendingVerification
                      ? 'Unggah Ulang Bukti Transfer'
                      : 'Unggah Bukti Transfer',
                ),
              ),

            // 6. Tombol Kwitansi PDF (jika Lunas atau DP)
            if (invoice.hasReceipt && kost != null) ...[
              if (invoice.canSubmitProof) const SizedBox(height: AppSpacing.sm),
              FilledButton.icon(
                style: invoice.canSubmitProof
                    ? FilledButton.styleFrom(
                        backgroundColor: AppColors.accent,
                        foregroundColor: AppColors.primaryDark,
                      )
                    : null,
                onPressed: () => ReceiptPdfGenerator.previewOrPrint(
                  context,
                  invoice: invoice,
                  kost: kost,
                ),
                icon: const Icon(Icons.picture_as_pdf_rounded),
                label: const Text('Unduh / Bagikan Kwitansi PDF'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({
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
          width: 108,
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

class _CostRow extends StatelessWidget {
  const _CostRow({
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
