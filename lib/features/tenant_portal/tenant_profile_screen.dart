import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/date_helper.dart';
import '../../core/utils/whatsapp_helper.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/widgets/widgets.dart';
import 'tenant_main_shell.dart';

/// Halaman Profil Penghuni Kost: informasi akun, kontak darurat, info kost
/// (lengkap dengan tombol Chat Pemilik), dan tombol Logout.
class TenantProfileScreen extends ConsumerWidget {
  const TenantProfileScreen({super.key});

  Future<void> _contactOwner(
    BuildContext context, {
    required String ownerPhone,
    required String tenantName,
    String? roomNumber,
  }) async {
    try {
      await WhatsAppHelper.contactOwner(
        ownerPhone: ownerPhone,
        tenantName: tenantName,
        roomNumber: roomNumber,
      );
    } on WhatsAppLaunchException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: AppColors.danger),
        );
      }
    }
  }

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari KostUs?'),
        content: const Text(
          'Anda perlu masuk kembali untuk mengakses portal penghuni.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      try {
        await LoadingOverlay.run(context, () async {
          ref.read(tenantTabIndexProvider.notifier).state = 0;
          await ref.read(authControllerProvider).signOut();
        }, message: 'Keluar dari akun...');
      } on PmsException catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(e.message),
              backgroundColor: AppColors.danger,
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tenancy = ref.watch(currentTenancyProvider);
    final kost = ref.watch(currentKostProfileProvider);
    final profile = ref.watch(currentUserProfileProvider);
    final email = ref.watch(authContextProvider).valueOrNull?.user?.email;
    final theme = Theme.of(context);

    final fullName = tenancy?.fullName.isNotEmpty == true
        ? tenancy!.fullName
        : (profile?.fullName ?? 'Penghuni');
    final phone = tenancy?.phone.isNotEmpty == true
        ? tenancy!.phone
        : (profile?.phone ?? '-');

    return Scaffold(
      appBar: AppBar(title: const Text('Profil Saya')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        children: [
          // 1. Informasi Akun Penghuni
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 26,
                        backgroundColor: AppColors.tint(AppColors.primary),
                        child: Text(
                          profile?.initials ?? 'P',
                          style: theme.textTheme.titleMedium?.copyWith(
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
                            Text(fullName, style: theme.textTheme.titleMedium),
                            if (email != null)
                              Text(email, style: theme.textTheme.bodySmall),
                          ],
                        ),
                      ),
                      const StatusBadge(
                        label: 'Penghuni',
                        color: AppColors.success,
                        dense: true,
                      ),
                    ],
                  ),
                  const Divider(height: AppSpacing.xl),
                  _ProfileInfoRow(label: 'Nomor HP / WA', value: phone),
                  _ProfileInfoRow(
                    label: 'Kamar Saat Ini',
                    value: 'Kamar ${tenancy?.roomNumber ?? '-'}',
                  ),
                  if (tenancy != null) ...[
                    _ProfileInfoRow(
                      label: 'Tanggal Masuk',
                      value: DateHelper.formatMedium(tenancy.checkInDate),
                    ),
                    _ProfileInfoRow(
                      label: 'Kode Akses',
                      value: tenancy.inviteCode,
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // 2. Kontak Darurat
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.emergency_outlined,
                        size: 20,
                        color: AppColors.danger,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          'Kontak Darurat',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _ProfileInfoRow(
                    label: 'Nama Kontak',
                    value: (tenancy?.emergencyContactName ?? '').isEmpty
                        ? 'Belum dicatat'
                        : tenancy!.emergencyContactName,
                  ),
                  _ProfileInfoRow(
                    label: 'Nomor Telepon',
                    value: (tenancy?.emergencyContactPhone ?? '').isEmpty
                        ? 'Belum dicatat'
                        : tenancy!.emergencyContactPhone,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // 3. Info Kost & Pemilik
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.apartment_rounded,
                        size: 20,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          'Informasi Kost',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _ProfileInfoRow(label: 'Nama Kost', value: kost?.name ?? '-'),
                  _ProfileInfoRow(
                    label: 'Alamat',
                    value: kost?.address ?? '-',
                  ),
                  _ProfileInfoRow(
                    label: 'Pemilik',
                    value: kost?.ownerName ?? '-',
                  ),
                  _ProfileInfoRow(
                    label: 'WhatsApp',
                    value: kost?.whatsappNumber ?? '-',
                  ),
                  if (kost != null && kost.whatsappNumber.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.success,
                          side: const BorderSide(color: AppColors.success),
                        ),
                        onPressed: () => _contactOwner(
                          context,
                          ownerPhone: kost.whatsappNumber,
                          tenantName: fullName,
                          roomNumber: tenancy?.roomNumber,
                        ),
                        icon: const Icon(Icons.chat_rounded, size: 18),
                        label: const Text('Chat Pemilik via WhatsApp'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),

          // 4. Logout
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.danger,
              side: const BorderSide(color: AppColors.danger),
            ),
            onPressed: () => _confirmSignOut(context, ref),
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Keluar dari Akun'),
          ),
        ],
      ),
    );
  }
}

class _ProfileInfoRow extends StatelessWidget {
  const _ProfileInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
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
