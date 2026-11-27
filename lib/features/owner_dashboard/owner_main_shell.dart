import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/widgets/empty_state_view.dart';
import '../../shared/widgets/status_badge.dart';

/// Indeks tab aktif pada [OwnerMainShell] (memudahkan navigasi dari pintasan
/// cepat di Dashboard).
final ownerTabIndexProvider = StateProvider<int>((ref) => 0);

/// Kerangka navigasi utama Pemilik Kost dengan 5 tab:
/// `Beranda`, `Kamar`, `Tagihan`, `Keluhan`, `Pengaturan`.
class OwnerMainShell extends ConsumerWidget {
  const OwnerMainShell({super.key});

  static const List<NavigationDestination> _destinations = [
    NavigationDestination(
      icon: Icon(Icons.dashboard_outlined),
      selectedIcon: Icon(Icons.dashboard_rounded),
      label: 'Beranda',
    ),
    NavigationDestination(
      icon: Icon(Icons.meeting_room_outlined),
      selectedIcon: Icon(Icons.meeting_room_rounded),
      label: 'Kamar',
    ),
    NavigationDestination(
      icon: Icon(Icons.receipt_long_outlined),
      selectedIcon: Icon(Icons.receipt_long_rounded),
      label: 'Tagihan',
    ),
    NavigationDestination(
      icon: Icon(Icons.build_outlined),
      selectedIcon: Icon(Icons.build_rounded),
      label: 'Keluhan',
    ),
    NavigationDestination(
      icon: Icon(Icons.settings_outlined),
      selectedIcon: Icon(Icons.settings_rounded),
      label: 'Pengaturan',
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentIndex = ref.watch(ownerTabIndexProvider).clamp(0, 4);
    final kost = ref.watch(currentKostProfileProvider);
    final profile = ref.watch(currentUserProfileProvider);

    final pages = <Widget>[
      _OwnerSectionPlaceholder(
        title: kost?.name ?? 'Beranda Pemilik',
        subtitle: profile?.fullName.isNotEmpty == true
            ? 'Pemilik: ${profile!.fullName}'
            : 'Dashboard Eksekutif KostUs',
        icon: Icons.dashboard_rounded,
        description:
            'Ringkasan okupansi, grafik arus kas, dan tindakan mendesak '
            'akan dimuat langsung dari database pada modul Dashboard.',
      ),
      const _OwnerSectionPlaceholder(
        title: 'Manajemen Kamar',
        subtitle: 'Grid kamar per lantai & fasilitas',
        icon: Icons.meeting_room_rounded,
        description:
            'Kelola seluruh kamar, tarif, foto kamar, serta check-in & '
            'check-out penghuni pada modul Manajemen Kamar.',
      ),
      const _OwnerSectionPlaceholder(
        title: 'Tagihan & Keuangan',
        subtitle: 'Tagihan massal, verifikasi bukti & laba rugi',
        icon: Icons.receipt_long_rounded,
        description:
            'Terbitkan tagihan bulanan massal, verifikasi bukti transfer, '
            'cetak kwitansi PDF, dan pantau laporan laba rugi.',
      ),
      const _OwnerSectionPlaceholder(
        title: 'Keluhan & Perbaikan',
        subtitle: 'Tiket laporan kerusakan kamar',
        icon: Icons.build_rounded,
        description:
            'Pantau dan tindak lanjuti seluruh laporan kerusakan yang '
            'dikirim oleh penghuni kost.',
      ),
      _OwnerSettingsQuickTab(
        kostName: kost?.name ?? '-',
        kostAddress: kost?.address ?? '-',
        ownerName: kost?.ownerName ?? profile?.fullName ?? '-',
        whatsapp: kost?.whatsappNumber ?? profile?.phone ?? '-',
      ),
    ];

    return Scaffold(
      body: IndexedStack(
        index: currentIndex,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: currentIndex,
        onDestinationSelected: (index) =>
            ref.read(ownerTabIndexProvider.notifier).state = index,
        destinations: _destinations,
      ),
    );
  }
}

class _OwnerSectionPlaceholder extends StatelessWidget {
  const _OwnerSectionPlaceholder({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.description,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title),
            Text(
              subtitle,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      body: EmptyStateView(
        icon: icon,
        title: title,
        message: description,
      ),
    );
  }
}

class _OwnerSettingsQuickTab extends ConsumerWidget {
  const _OwnerSettingsQuickTab({
    required this.kostName,
    required this.kostAddress,
    required this.ownerName,
    required this.whatsapp,
  });

  final String kostName;
  final String kostAddress;
  final String ownerName;
  final String whatsapp;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final email = ref.watch(authContextProvider).valueOrNull?.user?.email;

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: AppColors.tint(AppColors.primary),
                        child: const Icon(
                          Icons.apartment_rounded,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(kostName, style: theme.textTheme.titleMedium),
                            if (email != null)
                              Text(email, style: theme.textTheme.bodySmall),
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
                  const Divider(height: AppSpacing.xl),
                  _InfoRow(label: 'Pengelola', value: ownerName),
                  const SizedBox(height: AppSpacing.sm),
                  _InfoRow(label: 'WhatsApp', value: whatsapp),
                  const SizedBox(height: AppSpacing.sm),
                  _InfoRow(label: 'Alamat', value: kostAddress),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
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
    if (confirmed == true) {
      try {
        ref.read(ownerTabIndexProvider.notifier).state = 0;
        await ref.read(authControllerProvider).signOut();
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
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 96,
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
    );
  }
}
