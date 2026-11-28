import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../billing_finance/invoice_detail_owner_screen.dart';

/// Halaman Detail Penghuni: profil, pratinjau Foto KTP privat (Signed URL),
/// Kode Akses, riwayat tagihan, dan aksi Check-Out atomik (`check_out_tenant`).
class TenantDetailScreen extends ConsumerStatefulWidget {
  const TenantDetailScreen({super.key, required this.tenantId});

  final String tenantId;

  @override
  ConsumerState<TenantDetailScreen> createState() => _TenantDetailScreenState();
}

class _TenantDetailScreenState extends ConsumerState<TenantDetailScreen> {
  bool _isCheckingOut = false;

  TenantModel? _resolveTenant() {
    final active = ref.watch(ownerActiveTenantsProvider).valueOrNull ?? const [];
    for (final t in active) {
      if (t.id == widget.tenantId) return t;
    }
    final history =
        ref.watch(ownerHistoryTenantsProvider).valueOrNull ?? const [];
    for (final t in history) {
      if (t.id == widget.tenantId) return t;
    }
    return null;
  }

  Future<void> _copyInviteCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) {
      _showSnackBar('Kode akses $code disalin.', isError: false);
    }
  }

  Future<void> _sendInviteCodeWa(TenantModel tenant, String kostName) async {
    try {
      await WhatsAppHelper.sendInviteCode(
        tenantPhone: tenant.phone,
        tenantName: tenant.fullName,
        inviteCode: tenant.inviteCode,
        roomNumber: tenant.roomNumber,
        kostName: kostName,
      );
    } on WhatsAppLaunchException catch (e) {
      if (mounted) _showSnackBar(e.message, isError: true);
    }
  }

  Future<void> _chatTenantWa(TenantModel tenant) async {
    try {
      await WhatsAppHelper.open(
        tenant.phone,
        'Halo Kak ${tenant.fullName}, ',
      );
    } on WhatsAppLaunchException catch (e) {
      if (mounted) _showSnackBar(e.message, isError: true);
    }
  }

  Future<void> _confirmCheckOut(TenantModel tenant) async {
    if (_isCheckingOut || !tenant.isActive) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(
          Icons.logout_rounded,
          color: AppColors.danger,
          size: 40,
        ),
        title: Text('Check-Out ${tenant.fullName}?'),
        content: Text(
          'Penghuni akan dinonaktifkan dan Kamar ${tenant.roomNumber} akan '
          'otomatis kembali berstatus Tersedia.\n\nSeluruh riwayat tagihan dan '
          'pembayaran penghuni tetap tersimpan aman di pembukuan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Ya, Check-Out'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isCheckingOut = true);
    try {
      await ref.read(pmsRepositoryProvider).checkOutTenant(tenant.id);
      ref.read(ownerDataControllerProvider).invalidateRoomsAndTenants();

      if (!mounted) return;
      _showSnackBar(
        '${tenant.fullName} berhasil check-out. Kamar ${tenant.roomNumber} '
        'kini tersedia kembali.',
        isError: false,
      );
      Navigator.of(context).pop(true);
    } on PmsException catch (e) {
      if (mounted) _showSnackBar(e.message, isError: true);
    } finally {
      if (mounted) setState(() => _isCheckingOut = false);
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
    final tenant = _resolveTenant();
    final kost = ref.watch(currentKostProfileProvider);
    final invoicesAsync = ref.watch(tenantInvoicesProvider(widget.tenantId));
    final theme = Theme.of(context);

    if (tenant == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Detail Penghuni')),
        body: EmptyStateView(
          icon: Icons.person_off_outlined,
          title: 'Data Penghuni Tidak Ditemukan',
          message: 'Data penghuni mungkin sudah diperbarui.',
          actionLabel: 'Kembali',
          actionIcon: Icons.arrow_back_rounded,
          onAction: () => Navigator.of(context).pop(),
        ),
      );
    }

    return LoadingOverlay(
      isLoading: _isCheckingOut,
      message: 'Memproses check-out penghuni...',
      child: Scaffold(
        appBar: AppBar(
          title: Text(tenant.fullName),
          actions: [
            IconButton(
              tooltip: 'Hubungi via WhatsApp',
              icon: const Icon(Icons.chat_rounded, color: AppColors.success),
              onPressed: () => _chatTenantWa(tenant),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: () async {
            ref.read(ownerDataControllerProvider).invalidateRoomsAndTenants();
            ref.invalidate(tenantInvoicesProvider(widget.tenantId));
            await ref.read(tenantInvoicesProvider(widget.tenantId).future);
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.xxl,
            ),
            children: [
              // 1. Kartu Profil Utama
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 28,
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            child: Text(
                              _initials(tenant.fullName),
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: Colors.white,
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
                                  tenant.fullName,
                                  style: theme.textTheme.titleLarge,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Kamar ${tenant.roomNumber} • '
                                  '${tenant.durationType.label} (${tenant.occupantsCount} orang)',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xs,
                        children: [
                          StatusBadge(
                            label: tenant.isActive
                                ? 'Penghuni Aktif'
                                : 'Sudah Check-Out',
                            color: tenant.isActive
                                ? AppColors.success
                                : AppColors.textSecondary,
                          ),
                          StatusBadge(
                            label: tenant.hasClaimedAccount
                                ? 'Akun Aplikasi Terhubung'
                                : 'Belum Klaim Kode',
                            color: tenant.hasClaimedAccount
                                ? AppColors.info
                                : AppColors.warning,
                            icon: tenant.hasClaimedAccount
                                ? Icons.verified_user_rounded
                                : Icons.pending_outlined,
                          ),
                        ],
                      ),
                      const Divider(height: AppSpacing.xl),
                      _DetailRow(label: 'Nomor WA / HP', value: tenant.phone),
                      _DetailRow(
                        label: 'Tanggal Masuk',
                        value: DateHelper.formatMedium(tenant.checkInDate),
                      ),
                      if (tenant.checkOutDate != null)
                        _DetailRow(
                          label: 'Tanggal Keluar',
                          value: DateHelper.formatMedium(tenant.checkOutDate),
                        ),
                      _DetailRow(
                        label: 'Jatuh Tempo',
                        value: 'Setiap tanggal ${tenant.billingDayOfMonth}',
                      ),
                      _DetailRow(
                        label: 'Deposit',
                        value: CurrencyFormatter.format(tenant.depositAmount),
                      ),
                      if (tenant.emergencyContactName.isNotEmpty ||
                          tenant.emergencyContactPhone.isNotEmpty)
                        _DetailRow(
                          label: 'Kontak Darurat',
                          value: [
                            if (tenant.emergencyContactName.isNotEmpty)
                              tenant.emergencyContactName,
                            if (tenant.emergencyContactPhone.isNotEmpty)
                              tenant.emergencyContactPhone,
                          ].join(' • '),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              // 2. Kartu Kode Akses Penghuni
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.vpn_key_rounded,
                            color: AppColors.accent,
                            size: 20,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              'Kode Akses Aplikasi Penghuni',
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: AppSpacing.md,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: SelectableText(
                                tenant.inviteCode,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  color: AppColors.primary,
                                  letterSpacing: 2,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Salin Kode',
                              icon: const Icon(Icons.copy_rounded),
                              onPressed: () =>
                                  _copyInviteCode(tenant.inviteCode),
                            ),
                          ],
                        ),
                      ),
                      if (tenant.isActive) ...[
                        const SizedBox(height: AppSpacing.md),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => _sendInviteCodeWa(
                              tenant,
                              kost?.name ?? 'KostUs',
                            ),
                            icon: const Icon(Icons.chat_outlined, size: 18),
                            label: const Text('Kirim Kode ke WhatsApp'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              // 3. Pratinjau Foto KTP Privat (Signed URL)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.badge_outlined,
                            color: AppColors.primary,
                            size: 20,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              'Foto KTP (Penyimpanan Privat)',
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                          if (tenant.ktpPhotoPath != null)
                            Text(
                              'Ketuk untuk perbesar',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: AppColors.textMuted,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      PrivateImagePreview(
                        path: tenant.ktpPhotoPath,
                        width: double.infinity,
                        height: 190,
                        emptyLabel: 'Belum ada foto KTP yang diunggah',
                        heroTag: 'ktp_${tenant.id}',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              // 4. Riwayat Tagihan Penghuni
              Text('Riwayat Tagihan', style: theme.textTheme.titleMedium),
              const SizedBox(height: AppSpacing.sm),
              invoicesAsync.when(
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
                  onRetry: () =>
                      ref.invalidate(tenantInvoicesProvider(widget.tenantId)),
                ),
                data: (invoices) {
                  if (invoices.isEmpty) {
                    return const Card(
                      child: EmptyStateView(
                        compact: true,
                        icon: Icons.receipt_long_outlined,
                        title: 'Belum Ada Tagihan',
                        message:
                            'Tagihan bulanan penghuni ini akan tercatat di sini.',
                      ),
                    );
                  }
                  return Column(
                    children: [
                      for (final inv in invoices) ...[
                        Card(
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => InvoiceDetailOwnerScreen(
                                  invoiceId: inv.id,
                                ),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          inv.periodLabel,
                                          style: theme.textTheme.titleSmall,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${inv.invoiceNumber} • Tempo '
                                          '${DateHelper.formatShort(inv.dueDate)}',
                                          style: theme.textTheme.bodySmall,
                                        ),
                                        const SizedBox(height: 6),
                                        StatusBadge.invoice(inv.status,
                                            dense: true),
                                      ],
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        CurrencyFormatter.format(inv.totalAmount),
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                          color: AppColors.primary,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      if (inv.isPartial)
                                        Text(
                                          'Sisa ${CurrencyFormatter.format(inv.remainingAmount)}',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            color: AppColors.info,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                      ],
                    ],
                  );
                },
              ),

              // 5. Tombol Check-Out Penghuni (khusus penghuni aktif)
              if (tenant.isActive) ...[
                const SizedBox(height: AppSpacing.xl),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    side: const BorderSide(color: AppColors.danger),
                  ),
                  onPressed:
                      _isCheckingOut ? null : () => _confirmCheckOut(tenant),
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Check-Out Penghuni'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '?';
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 118,
            child: Text(label, style: theme.textTheme.bodySmall),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '-' : value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
