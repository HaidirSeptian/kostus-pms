import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/providers/owner_providers.dart';
import '../../shared/providers/realtime_provider.dart';
import '../../shared/widgets/motion_widgets.dart';
import '../../shared/widgets/network_status_banner.dart';
import '../billing_finance/billing_screen.dart';
import '../maintenance/owner_maintenance_screen.dart';
import '../owner_settings/owner_settings_screen.dart';
import '../room_management/rooms_and_tenants_hub_screen.dart';
import 'owner_dashboard_screen.dart';

/// Indeks tab aktif pada [OwnerMainShell] (memudahkan navigasi dari pintasan
/// cepat di Dashboard).
final ownerTabIndexProvider = StateProvider<int>((ref) => 0);

/// Kerangka navigasi utama Pemilik Kost dengan 5 tab:
/// `Beranda`, `Kamar`, `Tagihan`, `Keluhan`, `Pengaturan`.
///
/// Dilengkapi animasi transisi antar-tab, badge notifikasi real-time pada
/// navigasi bawah, serta pemantauan status jaringan.
class OwnerMainShell extends ConsumerWidget {
  const OwnerMainShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(kostRealtimeSyncProvider);

    final currentIndex = ref.watch(ownerTabIndexProvider).clamp(0, 4);
    final metrics = ref.watch(ownerDashboardMetricsProvider);
    final pendingInvoices = metrics.pendingVerificationInvoices.length;
    final pendingTickets = metrics.pendingTickets.length;

    const pages = <Widget>[
      OwnerDashboardScreen(),
      RoomsAndTenantsHubScreen(),
      BillingScreen(),
      OwnerMaintenanceScreen(),
      OwnerSettingsScreen(),
    ];

    return Scaffold(
      body: NetworkStatusBanner(
        onRetry: () => ref.read(ownerDataControllerProvider).refreshAll(),
        child: AnimatedTabBody(
          currentIndex: currentIndex,
          children: pages,
        ),
      ),
      bottomNavigationBar: LuxuryBottomNav(
        currentIndex: currentIndex,
        onTap: (index) =>
            ref.read(ownerTabIndexProvider.notifier).state = index,
        items: [
          const LuxuryNavItem(
            icon: Icons.grid_view_outlined,
            selectedIcon: Icons.grid_view_rounded,
            label: 'Beranda',
          ),
          const LuxuryNavItem(
            icon: Icons.meeting_room_outlined,
            selectedIcon: Icons.meeting_room_rounded,
            label: 'Kamar',
          ),
          LuxuryNavItem(
            icon: Icons.receipt_long_outlined,
            selectedIcon: Icons.receipt_long_rounded,
            label: 'Tagihan',
            badgeCount: pendingInvoices,
          ),
          LuxuryNavItem(
            icon: Icons.handyman_outlined,
            selectedIcon: Icons.handyman_rounded,
            label: 'Keluhan',
            badgeCount: pendingTickets,
          ),
          const LuxuryNavItem(
            icon: Icons.tune_outlined,
            selectedIcon: Icons.tune_rounded,
            label: 'Pengaturan',
          ),
        ],
      ),
    );
  }
}
