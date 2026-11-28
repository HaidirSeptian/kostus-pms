import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/providers/realtime_provider.dart';
import '../../shared/providers/tenant_providers.dart';
import '../../shared/widgets/motion_widgets.dart';
import '../../shared/widgets/network_status_banner.dart';
import '../maintenance/tenant_maintenance_screen.dart';
import 'tenant_billing_screen.dart';
import 'tenant_home_screen.dart';
import 'tenant_profile_screen.dart';
import 'tenant_room_screen.dart';

/// Indeks tab aktif pada [TenantMainShell].
final tenantTabIndexProvider = StateProvider<int>((ref) => 0);

/// Kerangka navigasi utama Penghuni Kost dengan 5 tab:
/// `Beranda`, `Tagihan`, `Kamar`, `Keluhan`, `Profil`.
class TenantMainShell extends ConsumerWidget {
  const TenantMainShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(kostRealtimeSyncProvider);

    final currentIndex = ref.watch(tenantTabIndexProvider).clamp(0, 4);
    final activeBills = ref.watch(tenantActiveInvoicesCountProvider);

    const pages = <Widget>[
      TenantHomeScreen(),
      TenantBillingScreen(),
      TenantRoomScreen(),
      TenantMaintenanceScreen(),
      TenantProfileScreen(),
    ];

    return Scaffold(
      body: NetworkStatusBanner(
        onRetry: () => ref.read(tenantDataControllerProvider).refreshAll(),
        child: AnimatedTabBody(
          currentIndex: currentIndex,
          children: pages,
        ),
      ),
      bottomNavigationBar: LuxuryBottomNav(
        currentIndex: currentIndex,
        onTap: (index) =>
            ref.read(tenantTabIndexProvider.notifier).state = index,
        items: [
          const LuxuryNavItem(
            icon: Icons.cottage_outlined,
            selectedIcon: Icons.cottage_rounded,
            label: 'Beranda',
          ),
          LuxuryNavItem(
            icon: Icons.receipt_long_outlined,
            selectedIcon: Icons.receipt_long_rounded,
            label: 'Tagihan',
            badgeCount: activeBills,
          ),
          const LuxuryNavItem(
            icon: Icons.bed_outlined,
            selectedIcon: Icons.bed_rounded,
            label: 'Kamar',
          ),
          const LuxuryNavItem(
            icon: Icons.build_circle_outlined,
            selectedIcon: Icons.build_circle_rounded,
            label: 'Keluhan',
          ),
          const LuxuryNavItem(
            icon: Icons.person_outline_rounded,
            selectedIcon: Icons.person_rounded,
            label: 'Profil',
          ),
        ],
      ),
    );
  }
}
