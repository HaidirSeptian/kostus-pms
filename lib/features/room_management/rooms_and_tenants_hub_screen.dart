import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/providers/owner_providers.dart';
import '../tenant_management/tenant_list_view.dart';
import 'room_list_view.dart';

/// Hub operasional tab `Kamar` pada [OwnerMainShell] yang menggabungkan
/// Manajemen Kamar & Fasilitas serta Manajemen Penghuni dalam 2 sub-tab rapi.
class RoomsAndTenantsHubScreen extends ConsumerWidget {
  const RoomsAndTenantsHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roomCount = ref.watch(ownerRoomsProvider).valueOrNull?.length ?? 0;
    final activeTenantCount =
        ref.watch(ownerActiveTenantsProvider).valueOrNull?.length ?? 0;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Kamar & Penghuni'),
          bottom: TabBar(
            tabs: [
              Tab(
                icon: const Icon(Icons.meeting_room_outlined, size: 19),
                text: 'Kamar ($roomCount)',
              ),
              Tab(
                icon: const Icon(Icons.people_outline_rounded, size: 19),
                text: 'Penghuni ($activeTenantCount)',
              ),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            RoomListView(),
            TenantListView(),
          ],
        ),
      ),
    );
  }
}
