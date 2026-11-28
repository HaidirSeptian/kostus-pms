import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/providers/owner_providers.dart';
import '../../shared/widgets/widgets.dart';
import '../auth/splash_screen.dart';
import '../owner_dashboard/owner_main_shell.dart';
import 'edit_billing_rules_screen.dart';
import 'edit_kost_profile_screen.dart';
import 'edit_payment_settings_screen.dart';
import 'manage_announcements_screen.dart';
import 'manage_rules_screen.dart';

/// Menu Pengaturan Akses Penuh Pemilik Kost:
/// 1) Profil & Branding Kost
/// 2) Rekening & QRIS Pembayaran
/// 3) Aturan Tagihan & Denda
/// 4) Kelola Tata Tertib Kost
/// 5) Kelola Pengumuman Kost
/// 6) Akun & Keluar (Ubah Password & Logout)
class OwnerSettingsScreen extends ConsumerWidget {
  const OwnerSettingsScreen({super.key});

  Future<void> _showChangePasswordSheet(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final formKey = GlobalKey<FormState>();
    final passwordController = TextEditingController();
    final confirmController = TextEditingController();
    var obscure1 = true;
    var obscure2 = true;
    var isSaving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.sm,
              AppSpacing.xl,
              AppSpacing.xl + bottomInset,
            ),
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Ubah Kata Sandi Akun',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: passwordController,
                    obscureText: obscure1,
                    enabled: !isSaving,
                    decoration: InputDecoration(
                      labelText: 'Kata Sandi Baru *',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscure1
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () =>
                            setSheetState(() => obscure1 = !obscure1),
                      ),
                    ),
                    validator: (v) => (v ?? '').length < 6
                        ? 'Kata sandi minimal 6 karakter.'
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: confirmController,
                    obscureText: obscure2,
                    enabled: !isSaving,
                    decoration: InputDecoration(
                      labelText: 'Ulangi Kata Sandi Baru *',
                      prefixIcon: const Icon(Icons.lock_reset_rounded),
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscure2
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () =>
                            setSheetState(() => obscure2 = !obscure2),
                      ),
                    ),
                    validator: (v) => v != passwordController.text
                        ? 'Konfirmasi kata sandi tidak cocok.'
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  FilledButton.icon(
                    onPressed: isSaving
                        ? null
                        : () async {
                            if (!(formKey.currentState?.validate() ?? false)) {
                              return;
                            }
                            setSheetState(() => isSaving = true);
                            try {
                              await ref
                                  .read(authControllerProvider)
                                  .updatePassword(passwordController.text);
                              if (!ctx.mounted) return;
                              Navigator.of(ctx).pop();
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Kata sandi berhasil diperbarui!',
                                    ),
                                    backgroundColor: AppColors.success,
                                  ),
                                );
                              }
                            } on PmsException catch (e) {
                              if (ctx.mounted) {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(
                                    content: Text(e.message),
                                    backgroundColor: AppColors.danger,
                                  ),
                                );
                              }
                            } finally {
                              if (ctx.mounted) {
                                setSheetState(() => isSaving = false);
                              }
                            }
                          },
                    icon: const Icon(Icons.check_rounded),
                    label: Text(
                      isSaving ? 'Menyimpan...' : 'Simpan Kata Sandi',
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    passwordController.dispose();
    confirmController.dispose();
  }

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari KostUs?'),
        content: const Text('Anda perlu masuk kembali untuk mengelola kost.'),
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
          ref.read(ownerTabIndexProvider.notifier).state = 0;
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
    final kost = ref.watch(currentKostProfileProvider);
    final profile = ref.watch(currentUserProfileProvider);
    final email = ref.watch(authContextProvider).valueOrNull?.user?.email;
    final announcementCount =
        ref.watch(ownerAnnouncementsProvider).valueOrNull?.length ?? 0;
    final theme = Theme.of(context);

    if (kost == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Pengaturan')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final logoUrl = kost.logoUrl;

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan Kost')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        children: [
          // 1. Kartu Ringkasan Kost & Pemilik
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: (logoUrl != null && logoUrl.isNotEmpty)
                        ? CachedNetworkImage(
                            imageUrl: logoUrl,
                            fit: BoxFit.cover,
                            errorWidget: (context, url, error) =>
                                const KostUsBrandLogo(size: 56),
                          )
                        : const Padding(
                            padding: EdgeInsets.all(8),
                            child: KostUsBrandLogo(size: 40),
                          ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          kost.name,
                          style: theme.textTheme.titleMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          kost.ownerName.isNotEmpty
                              ? kost.ownerName
                              : (profile?.fullName ?? 'Pemilik Kost'),
                          style: theme.textTheme.bodySmall,
                        ),
                        if (email != null)
                          Text(
                            email,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.textMuted,
                              fontSize: 11.5,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                  const StatusBadge(
                    label: 'Pemilik',
                    color: AppColors.primary,
                    dense: true,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          // 2. Pengaturan Operasional Kost
          Text('Pengaturan Kost', style: theme.textTheme.labelLarge),
          const SizedBox(height: AppSpacing.sm),
          Card(
            child: Column(
              children: [
                _SettingsTile(
                  icon: Icons.apartment_rounded,
                  title: 'Profil & Branding Kost',
                  subtitle: 'Nama kost, alamat, nomor WA, dan logo kost',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => EditKostProfileScreen(kost: kost),
                    ),
                  ),
                ),
                const Divider(height: 1),
                _SettingsTile(
                  icon: Icons.account_balance_rounded,
                  title: 'Rekening & QRIS Pembayaran',
                  subtitle: kost.hasBankInfo
                      ? '${kost.bankName} • ${kost.bankAccountNumber}'
                      : 'Belum diatur — tambahkan rekening atau QRIS',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => EditPaymentSettingsScreen(kost: kost),
                    ),
                  ),
                ),
                const Divider(height: 1),
                _SettingsTile(
                  icon: Icons.tune_rounded,
                  title: 'Aturan Tagihan & Denda',
                  subtitle:
                      'Denda ${CurrencyFormatter.format(kost.lateFeePerDay)}/hari • '
                      'Biaya utilitas default',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => EditBillingRulesScreen(kost: kost),
                    ),
                  ),
                ),
                const Divider(height: 1),
                _SettingsTile(
                  icon: Icons.gavel_rounded,
                  title: 'Kelola Tata Tertib Kost',
                  subtitle: '${kost.rules.length} poin aturan kost aktif',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ManageRulesScreen(kost: kost),
                    ),
                  ),
                ),
                const Divider(height: 1),
                _SettingsTile(
                  icon: Icons.campaign_rounded,
                  title: 'Kelola Pengumuman Kost',
                  subtitle: '$announcementCount pengumuman diterbitkan',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ManageAnnouncementsScreen(kostId: kost.id),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          // 3. Akun & Keamanan
          Text('Akun & Keamanan', style: theme.textTheme.labelLarge),
          const SizedBox(height: AppSpacing.sm),
          Card(
            child: Column(
              children: [
                _SettingsTile(
                  icon: Icons.lock_outline_rounded,
                  title: 'Ubah Kata Sandi',
                  subtitle: 'Perbarui kata sandi akun pemilik kost Anda',
                  onTap: () => _showChangePasswordSheet(context, ref),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.tint(AppColors.danger),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    ),
                    child: const Icon(
                      Icons.logout_rounded,
                      color: AppColors.danger,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    'Keluar dari Akun',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: AppColors.danger,
                    ),
                  ),
                  subtitle: const Text('Akhiri sesi pada perangkat ini'),
                  onTap: () => _confirmSignOut(context, ref),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppColors.tint(AppColors.primary),
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        ),
        child: Icon(icon, color: AppColors.primary, size: 20),
      ),
      title: Text(title),
      subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: const Icon(Icons.chevron_right_rounded,
          color: AppColors.textMuted),
      onTap: onTap,
    );
  }
}
