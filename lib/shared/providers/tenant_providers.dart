import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import 'auth_provider.dart';
import 'core_providers.dart';

/// Seluruh tagihan milik penghuni aktif yang sedang login.
final tenantMyInvoicesProvider =
    FutureProvider<List<InvoiceModel>>((ref) async {
  final tenancy = ref.watch(currentTenancyProvider);
  if (tenancy == null) return const [];
  return ref.watch(pmsRepositoryProvider).fetchTenantInvoices(tenancy.id);
});

/// Data kamar terbaru yang ditempati penghuni dari database (termasuk foto &
/// fasilitas terbaru).
final tenantMyRoomProvider = FutureProvider<RoomModel?>((ref) async {
  final tenancy = ref.watch(currentTenancyProvider);
  if (tenancy == null) return null;
  if (tenancy.roomId == null) return tenancy.room;
  return await ref.watch(pmsRepositoryProvider).fetchMyRoom(tenancy.roomId!) ??
      tenancy.room;
});

/// Daftar tiket laporan kerusakan yang pernah dikirim oleh penghuni ini.
final tenantMyTicketsProvider =
    FutureProvider<List<MaintenanceTicket>>((ref) async {
  final tenancy = ref.watch(currentTenancyProvider);
  if (tenancy == null) return const [];
  return ref.watch(pmsRepositoryProvider).fetchTenantTickets(tenancy.id);
});

/// Daftar pengumuman resmi dari Pemilik Kost (yang di-pin tampil paling atas).
final tenantAnnouncementsProvider =
    FutureProvider<List<AnnouncementModel>>((ref) async {
  final tenancy = ref.watch(currentTenancyProvider);
  if (tenancy == null) return const [];
  return ref.watch(pmsRepositoryProvider).fetchAnnouncements(tenancy.kostId);
});

/// Tagihan aktif paling prioritas untuk ditampilkan di Kartu Beranda Penghuni:
/// menunggak/belum lunas/DP/menunggu verifikasi dengan jatuh tempo terdekat.
final tenantPrimaryActiveInvoiceProvider = Provider<InvoiceModel?>((ref) {
  final invoices = ref.watch(tenantMyInvoicesProvider).valueOrNull ?? const [];
  final active = invoices.where((i) => !i.isPaid).toList();
  if (active.isEmpty) return null;

  int priorityScore(InvoiceStatus status) => switch (status) {
        InvoiceStatus.overdue => 0,
        InvoiceStatus.unpaid => 1,
        InvoiceStatus.partial => 2,
        InvoiceStatus.pendingVerification => 3,
        InvoiceStatus.paid => 4,
      };

  active.sort((a, b) {
    final p = priorityScore(a.status).compareTo(priorityScore(b.status));
    if (p != 0) return p;
    return a.dueDate.compareTo(b.dueDate);
  });
  return active.first;
});

/// Jumlah total tagihan yang belum lunas milik penghuni (untuk badge/ringkasan).
final tenantActiveInvoicesCountProvider = Provider<int>((ref) {
  final invoices = ref.watch(tenantMyInvoicesProvider).valueOrNull ?? const [];
  return invoices.where((i) => !i.isPaid).length;
});

/// Controller operasional sisi Penghuni Kost.
class TenantDataController {
  TenantDataController(this._ref);

  final Ref _ref;

  /// Sinkronisasi status menunggak + muat ulang seluruh data portal penghuni.
  Future<void> refreshAll({bool syncOverdue = true}) async {
    final tenancy = _ref.read(currentTenancyProvider);
    if (tenancy == null) return;

    if (syncOverdue) {
      try {
        await _ref
            .read(pmsRepositoryProvider)
            .refreshOverdueInvoices(tenancy.kostId);
      } catch (_) {}
    }

    _ref.invalidate(tenantMyInvoicesProvider);
    _ref.invalidate(tenantMyRoomProvider);
    _ref.invalidate(tenantMyTicketsProvider);
    _ref.invalidate(tenantAnnouncementsProvider);

    await Future.wait([
      _ref.read(tenantMyInvoicesProvider.future),
      _ref.read(tenantMyRoomProvider.future),
      _ref.read(tenantMyTicketsProvider.future),
      _ref.read(tenantAnnouncementsProvider.future),
    ]);
  }
}

final tenantDataControllerProvider = Provider<TenantDataController>(
  (ref) => TenantDataController(ref),
);
