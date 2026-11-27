import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/widgets/empty_state_view.dart';
import '../../shared/widgets/status_badge.dart';

/// Indeks tab aktif pada [TenantMainShell].
final tenantTabIndexProvider = StateProvider<int>((ref) => 0);

/// Kerangka navigasi utama Penghuni Kost dengan 5 tab:
/// `Beranda`, `Tagihan`, `Kamar`, `Keluhan`, `Profil`.
class TenantMainShell extends ConsumerWidget {
  const TenantMainShell({super.key});

  static const List<NavigationDestination> _destinations = [
    NavigationDestination(
      icon: Icon(Icons.home_outlined),
      selectedIcon: Icon(Icons.home_rounded),
      label: 'Beranda',
    ),
    NavigationDestination(
      icon: Icon(Icons.receipt_long_outlined),
      selectedIcon: Icon(Icons.receipt_long_rounded),
      label: 'Tagihan',
    ),
    NavigationDestination(
      icon: Icon(Icons.bed_outlined),
      selectedIcon: Icon(Icons.bed_rounded),
      label: 'Kamar',
    ),
    NavigationDestination(
      icon: Icon(Icons.report_problem_outlined),
      selectedIcon: Icon(Icons.report_problem_rounded),
      label: 'Keluhan',
    ),
    NavigationDestination(
      icon: Icon(Icons.person_outline_rounded),
      selectedIcon: Icon(Icons.person_rounded),
      label: 'Profil',
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentIndex = ref.watch(tenantTabIndexProvider).clamp(0, 4);
    final tenancy = ref.watch(currentTenancyProvider);
    final kost = ref.watch(currentKostProfileProvider);
    final profile = ref.watch(currentUserProfileProvider);

    final roomSubtitle =
        '${kost?.name ?? 'Kost'} • Kamar ${tenancy?.roomNumber ?? '-'}';

    final pages = <Widget>[
      _TenantSectionPlaceholder(
        title: 'Halo, ${tenancy?.fullName ?? profile?.fullName ?? 'Penghuni'}',
        subtitle: roomSubtitle,
        icon: Icons.home_rounded,
        description:
            'Status tagihan bulan ini, hitung mundur jatuh tempo, pintasan WA '
            'pemilik, dan pengumuman terbaru tampil di halaman Beranda.',
      ),
      const _TenantSectionPlaceholder(
        title: 'Tagihan & Pembayaran',
        subtitle: 'Tagihan aktif, rekening/QRIS & kwitansi PDF',
        icon: Icons.receipt_long_rounded,
        description:
            'Lihat rincian sewa, unggah bukti transfer, dan unduh kwitansi '
            'resmi PDF untuk setiap pembayaran lunas.',
      ),
      _TenantSectionPlaceholder(
        title: 'Kamar ${tenancy?.roomNumber ?? '-'}',
        subtitle: kost?.name ?? 'Detail kamar & tata tertib kost',
        icon: Icons.bed_rounded,
        description:
            'Lihat galeri foto kamar, fasilitas yang tersedia, dan tata tertib '
            'yang berlaku di kost Anda.',
      ),
      const _TenantSectionPlaceholder(
        title: 'Lapor Kerusakan',
        subtitle: 'Kirim keluhan & pantau progres perbaikan',
        icon: Icons.report_problem_rounded,
        description:
            'Laporkan kendala kamar lengkap dengan foto dan pantau balasan '
            'pemilik secara real-time.',
      ),
      _TenantProfileQuickTab(
        fullName: tenancy?.fullName ?? profile?.fullName ?? '-',
        phone: tenancy?.phone ?? profile?.phone ?? '-',
        kostName: kost?.name ?? '-',
        roomNumber: tenancy?.roomNumber ?? '-',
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
            ref.read(tenantTabIndexProvider.notifier).state = index,
        destinations: _destinations,
      ),
    );
  }
}

class _TenantSectionPlaceholder extends StatelessWidget {
  const _TenantSectionPlaceholder({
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

class _TenantProfileQuickTab extends ConsumerWidget {
  const _TenantProfileQuickTab({
    required this.fullName,
    required this.phone,
    required this.kostName,
    required this.roomNumber,
  });

  final String fullName;
  final String phone;
  final String kostName;
  final String roomNumber;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final email = ref.watch(authContextProvider).valueOrNull?.user?.email;

    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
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
                        backgroundColor: AppColors.tint(AppColors.accent, 0.2),
                        child: const Icon(
                          Icons.person_rounded,
                          color: AppColors.primary,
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
                  _ProfileRow(label: 'Kost', value: kostName),
                  const SizedBox(height: AppSpacing.sm),
                  _ProfileRow(label: 'Kamar', value: roomNumber),
                  const SizedBox(height: AppSpacing.sm),
                  _ProfileRow(label: 'Nomor HP', value: phone),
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
    if (confirmed == true) {
      try {
        ref.read(tenantTabIndexProvider.notifier).state = 0;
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

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({required this.label, required this.value});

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
