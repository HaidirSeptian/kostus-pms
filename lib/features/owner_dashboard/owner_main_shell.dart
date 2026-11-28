import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/providers/owner_providers.dart';
import '../../shared/providers/realtime_provider.dart';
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
/// Mengaktifkan sinkronisasi Supabase Realtime otomatis per `kost_id` serta
/// menampilkan banner status jaringan bila koneksi terputus / timeout.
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
    // Aktifkan listener Supabase Realtime selama sesi Pemilik berlangsung.
    ref.watch(kostRealtimeSyncProvider);

    final currentIndex = ref.watch(ownerTabIndexProvider).clamp(0, 4);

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
        child: IndexedStack(
          index: currentIndex,
          children: pages,
        ),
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
