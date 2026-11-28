import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/constants/app_env.dart';
import '../../core/utils/network_health_monitor.dart';
import '../models/models.dart';
import 'auth_provider.dart';
import 'core_providers.dart';
import 'owner_providers.dart';
import 'tenant_providers.dart';

/// Stream status kesehatan jaringan untuk ditampilkan pada UI.
final networkHealthProvider = StreamProvider<NetworkHealthState>((ref) async* {
  yield NetworkHealthMonitor.instance.current;
  yield* NetworkHealthMonitor.instance.stream;
});

/// Jenis tabel yang disinkronkan secara real-time per `kost_id`.
enum RealtimeSyncedTable {
  rooms,
  invoices,
  maintenanceTickets,
  announcements,
}

/// Dispatcher murni (dapat diuji unit test) yang menyegarkan provider Riverpod
/// yang tepat ketika perubahan Realtime diterima pada [table] untuk [role].
void dispatchRealtimeTableInvalidation({
  required RealtimeSyncedTable table,
  required UserRole role,
  required void Function(ProviderOrFamily provider) invalidate,
}) {
  switch (table) {
    case RealtimeSyncedTable.rooms:
      if (role == UserRole.owner) {
        invalidate(ownerRoomsProvider);
        invalidate(ownerActiveTenantsProvider);
        invalidate(ownerHistoryTenantsProvider);
      } else {
        invalidate(tenantMyRoomProvider);
      }
    case RealtimeSyncedTable.invoices:
      if (role == UserRole.owner) {
        invalidate(ownerInvoicesProvider);
        invalidate(tenantInvoicesProvider);
      } else {
        invalidate(tenantMyInvoicesProvider);
      }
    case RealtimeSyncedTable.maintenanceTickets:
      if (role == UserRole.owner) {
        invalidate(ownerTicketsProvider);
      } else {
        invalidate(tenantMyTicketsProvider);
      }
    case RealtimeSyncedTable.announcements:
      if (role == UserRole.owner) {
        invalidate(ownerAnnouncementsProvider);
      } else {
        invalidate(tenantAnnouncementsProvider);
      }
  }
}

/// Provider sinkronisasi Supabase Realtime lintas perangkat (HP Pemilik <-> HP Penghuni).
///
/// Memasang channel pada 4 tabel (`rooms`, `invoices`, `maintenance_tickets`,
/// dan `announcements`) yang difilter ketat berdasarkan `kost_id`, melakukan
/// debounce 250ms terhadap perubahan beruntun, serta memastikan `removeChannel`
/// selalu dipanggil saat provider di-dispose atau pengguna logout.
final kostRealtimeSyncProvider = Provider.autoDispose<void>((ref) {
  if (!AppEnv.isConfigured) return;

  final authState = ref.watch(authContextProvider).valueOrNull;
  final role = authState?.profile?.role;
  final kostId = role == UserRole.owner
      ? authState?.kostProfile?.id
      : authState?.activeTenancy?.kostId;

  if (role == null || kostId == null || kostId.isEmpty) return;

  SupabaseClient client;
  try {
    client = ref.watch(supabaseClientProvider);
  } catch (_) {
    // Aman ketika dijalankan di lingkungan widget test tanpa Supabase.initialize.
    return;
  }

  final debounceTimers = <RealtimeSyncedTable, Timer>{};
  var disposed = false;

  void scheduleInvalidation(RealtimeSyncedTable table) {
    if (disposed) return;
    debounceTimers[table]?.cancel();
    debounceTimers[table] = Timer(const Duration(milliseconds: 250), () {
      if (disposed) return;
      dispatchRealtimeTableInvalidation(
        table: table,
        role: role,
        invalidate: ref.invalidate,
      );
    });
  }

  final filter = PostgresChangeFilter(
    type: PostgresChangeFilterType.eq,
    column: 'kost_id',
    value: kostId,
  );

  final channelName = 'kostus-realtime-${role.value}-$kostId';
  final channel = client
      .channel(channelName)
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'rooms',
        filter: filter,
        callback: (_) => scheduleInvalidation(RealtimeSyncedTable.rooms),
      )
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'invoices',
        filter: filter,
        callback: (_) => scheduleInvalidation(RealtimeSyncedTable.invoices),
      )
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'maintenance_tickets',
        filter: filter,
        callback: (_) =>
            scheduleInvalidation(RealtimeSyncedTable.maintenanceTickets),
      )
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'announcements',
        filter: filter,
        callback: (_) =>
            scheduleInvalidation(RealtimeSyncedTable.announcements),
      )
      .subscribe((status, _) {
        if (disposed) return;
        switch (status) {
          case RealtimeSubscribeStatus.subscribed:
            NetworkHealthMonitor.instance.reportOnline();
          case RealtimeSubscribeStatus.timedOut:
            NetworkHealthMonitor.instance.reportTimeout();
          case RealtimeSubscribeStatus.channelError:
            NetworkHealthMonitor.instance.reportOffline();
          case RealtimeSubscribeStatus.closed:
            break;
        }
      });

  ref.onDispose(() {
    disposed = true;
    for (final timer in debounceTimers.values) {
      timer.cancel();
    }
    debounceTimers.clear();
    unawaited(client.removeChannel(channel));
  });
});
