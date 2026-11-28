import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

    const pages = <Widget>[
      TenantHomeScreen(),
      TenantBillingScreen(),
      TenantRoomScreen(),
      TenantMaintenanceScreen(),
      TenantProfileScreen(),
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
