import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_helper.dart';
import '../models/models.dart';
import 'auth_provider.dart';
import 'core_providers.dart';

/// ID kost aktif milik Pemilik Kost yang sedang login.
final ownerKostIdProvider = Provider<String?>(
  (ref) => ref.watch(currentKostProfileProvider)?.id,
);

/// Daftar seluruh kamar milik kost aktif.
final ownerRoomsProvider = FutureProvider<List<RoomModel>>((ref) async {
  final kostId = ref.watch(ownerKostIdProvider);
  if (kostId == null) return const [];
  return ref.watch(pmsRepositoryProvider).fetchRooms(kostId);
});

/// Daftar penghuni aktif (`is_active == true`).
final ownerActiveTenantsProvider =
    FutureProvider<List<TenantModel>>((ref) async {
  final kostId = ref.watch(ownerKostIdProvider);
  if (kostId == null) return const [];
  return ref.watch(pmsRepositoryProvider).fetchTenants(kostId, isActive: true);
});

/// Daftar riwayat penghuni yang sudah check-out (`is_active == false`).
final ownerHistoryTenantsProvider =
    FutureProvider<List<TenantModel>>((ref) async {
  final kostId = ref.watch(ownerKostIdProvider);
  if (kostId == null) return const [];
  return ref.watch(pmsRepositoryProvider).fetchTenants(kostId, isActive: false);
});

/// Seluruh tagihan milik kost aktif.
final ownerInvoicesProvider = FutureProvider<List<InvoiceModel>>((ref) async {
  final kostId = ref.watch(ownerKostIdProvider);
  if (kostId == null) return const [];
  return ref.watch(pmsRepositoryProvider).fetchInvoices(kostId);
});

/// Seluruh catatan pengeluaran operasional milik kost aktif.
final ownerExpensesProvider = FutureProvider<List<ExpenseModel>>((ref) async {
  final kostId = ref.watch(ownerKostIdProvider);
  if (kostId == null) return const [];
  return ref.watch(pmsRepositoryProvider).fetchExpenses(kostId);
});

/// Seluruh tiket keluhan & perbaikan kamar milik kost aktif.
final ownerTicketsProvider =
    FutureProvider<List<MaintenanceTicket>>((ref) async {
  final kostId = ref.watch(ownerKostIdProvider);
  if (kostId == null) return const [];
  return ref.watch(pmsRepositoryProvider).fetchTickets(kostId);
});

/// Daftar pengumuman kost (yang di-pin tampil paling atas).
final ownerAnnouncementsProvider =
    FutureProvider<List<AnnouncementModel>>((ref) async {
  final kostId = ref.watch(ownerKostIdProvider);
  if (kostId == null) return const [];
  return ref.watch(pmsRepositoryProvider).fetchAnnouncements(kostId);
});

/// Riwayat tagihan milik satu penghuni tertentu (untuk Halaman Detail Penghuni).
final tenantInvoicesProvider =
    FutureProvider.autoDispose.family<List<InvoiceModel>, String>(
  (ref, tenantId) =>
      ref.watch(pmsRepositoryProvider).fetchTenantInvoices(tenantId),
);

/// Peta `roomId -> TenantModel` untuk menampilkan nama penghuni aktif pada
/// kartu kamar tanpa query berulang.
final activeTenantByRoomProvider = Provider<Map<String, TenantModel>>((ref) {
  final tenants = ref.watch(ownerActiveTenantsProvider).valueOrNull ?? const [];
  return {
    for (final tenant in tenants)
      if (tenant.roomId != null) tenant.roomId!: tenant,
  };
});

/// Daftar lantai unik dari kamar milik pemilik (untuk chip filter dinamis).
final ownerFloorsProvider = Provider<List<String>>((ref) {
  final rooms = ref.watch(ownerRoomsProvider).valueOrNull ?? const [];
  final floors = rooms
      .map((r) => r.floor.trim())
      .where((f) => f.isNotEmpty)
      .toSet()
      .toList()
    ..sort();
  return floors;
});

/// Satu titik data bulanan untuk grafik Arus Kas 6 Bulan Terakhir.
class MonthlyCashflowPoint {
  const MonthlyCashflowPoint({
    required this.period,
    required this.income,
    required this.expense,
  });

  final BillingPeriod period;
  final int income;
  final int expense;

  int get net => income - expense;
}

/// Ringkasan metrik nyata Dashboard Eksekutif Pemilik Kost.
class OwnerDashboardMetrics {
  const OwnerDashboardMetrics({
    required this.totalRooms,
    required this.occupiedRooms,
    required this.availableRooms,
    required this.maintenanceRooms,
    required this.monthlyPaidIncome,
    required this.totalOutstandingAmount,
    required this.overdueCount,
    required this.outstandingCount,
    required this.pendingVerificationInvoices,
    required this.overdueInvoices,
    required this.pendingTickets,
    required this.cashflow6Months,
  });

  final int totalRooms;
  final int occupiedRooms;
  final int availableRooms;
  final int maintenanceRooms;

  /// Total pemasukan dari tagihan lunas bulan berjalan.
  final int monthlyPaidIncome;

  /// Total sisa tagihan yang belum lunas (unpaid, overdue, partial).
  final int totalOutstandingAmount;
  final int overdueCount;
  final int outstandingCount;

  final List<InvoiceModel> pendingVerificationInvoices;
  final List<InvoiceModel> overdueInvoices;
  final List<MaintenanceTicket> pendingTickets;
  final List<MonthlyCashflowPoint> cashflow6Months;

  double get occupancyRate => totalRooms == 0 ? 0 : occupiedRooms / totalRooms;
  int get occupancyPercent => (occupancyRate * 100).round();

  bool get hasCashflowData =>
      cashflow6Months.any((p) => p.income > 0 || p.expense > 0);

  bool get hasUrgentActions =>
      pendingVerificationInvoices.isNotEmpty ||
      overdueInvoices.isNotEmpty ||
      pendingTickets.isNotEmpty;

  /// Hitung metrik secara deterministik dari data database nyata.
  factory OwnerDashboardMetrics.compute({
    required List<RoomModel> rooms,
    required List<InvoiceModel> invoices,
    required List<ExpenseModel> expenses,
    required List<MaintenanceTicket> tickets,
    DateTime? now,
  }) {
    final anchor = now ?? DateHelper.clock();
    var occupied = 0;
    var available = 0;
    var maintenance = 0;
    for (final room in rooms) {
      switch (room.status) {
        case RoomStatus.occupied:
          occupied++;
        case RoomStatus.available:
          available++;
        case RoomStatus.maintenance:
          maintenance++;
      }
    }

    final pendingVerification = <InvoiceModel>[];
    final overdue = <InvoiceModel>[];
    var outstandingAmount = 0;
    var outstandingCount = 0;
    var monthlyPaidIncome = 0;

    // Peta pemasukan lunas per (year, month) untuk grafik 6 bulan terakhir.
    final incomeByMonth = <(int, int), int>{};

    for (final inv in invoices) {
      if (inv.status == InvoiceStatus.pendingVerification) {
        pendingVerification.add(inv);
      }
      if (inv.status == InvoiceStatus.overdue) {
        overdue.add(inv);
      }
      if (inv.status == InvoiceStatus.unpaid ||
          inv.status == InvoiceStatus.overdue ||
          inv.status == InvoiceStatus.partial) {
        outstandingAmount += inv.remainingAmount;
        outstandingCount++;
      }

      if (inv.isPaid) {
        final effectiveDate = inv.paidAt?.toLocal();
        final year = effectiveDate?.year ?? inv.billingYear;
        final month = effectiveDate?.month ?? inv.billingMonth;
        final paid = inv.paidAmount > 0 ? inv.paidAmount : inv.totalAmount;
        incomeByMonth[(year, month)] = (incomeByMonth[(year, month)] ?? 0) + paid;
        if (year == anchor.year && month == anchor.month) {
          monthlyPaidIncome += paid;
        }
      }
    }

    final expenseByMonth = <(int, int), int>{};
    for (final exp in expenses) {
      final key = (exp.expenseDate.year, exp.expenseDate.month);
      expenseByMonth[key] = (expenseByMonth[key] ?? 0) + exp.amount;
    }

    final periods = DateHelper.lastPeriods(6, anchor: anchor);
    final cashflow = periods
        .map(
          (period) => MonthlyCashflowPoint(
            period: period,
            income: incomeByMonth[(period.year, period.month)] ?? 0,
            expense: expenseByMonth[(period.year, period.month)] ?? 0,
          ),
        )
        .toList(growable: false);

    final pendingTickets =
        tickets.where((t) => t.status == TicketStatus.pending).toList();

    return OwnerDashboardMetrics(
      totalRooms: rooms.length,
      occupiedRooms: occupied,
      availableRooms: available,
      maintenanceRooms: maintenance,
      monthlyPaidIncome: monthlyPaidIncome,
      totalOutstandingAmount: outstandingAmount,
      overdueCount: overdue.length,
      outstandingCount: outstandingCount,
      pendingVerificationInvoices: pendingVerification,
      overdueInvoices: overdue,
      pendingTickets: pendingTickets,
      cashflow6Months: cashflow,
    );
  }
}

/// Provider turunan untuk seluruh angka KPI & grafik Dashboard Pemilik.
final ownerDashboardMetricsProvider = Provider<OwnerDashboardMetrics>((ref) {
  final rooms = ref.watch(ownerRoomsProvider).valueOrNull ?? const [];
  final invoices = ref.watch(ownerInvoicesProvider).valueOrNull ?? const [];
  final expenses = ref.watch(ownerExpensesProvider).valueOrNull ?? const [];
  final tickets = ref.watch(ownerTicketsProvider).valueOrNull ?? const [];

  return OwnerDashboardMetrics.compute(
    rooms: rooms,
    invoices: invoices,
    expenses: expenses,
    tickets: tickets,
  );
});

/// Controller operasional untuk sinkronisasi & refresh data Pemilik Kost.
class OwnerDataController {
  OwnerDataController(this._ref);

  final Ref _ref;

  /// Jalankan RPC `refresh_overdue_invoices` lalu muat ulang seluruh data
  /// operasional Pemilik Kost secara paralel.
  Future<void> refreshAll({bool syncOverdue = true}) async {
    final kostId = _ref.read(ownerKostIdProvider);
    if (kostId == null) return;

    if (syncOverdue) {
      try {
        await _ref.read(pmsRepositoryProvider).refreshOverdueInvoices(kostId);
      } catch (_) {
        // Jangan gagalkan refresh bila sinkronisasi denda sementara gagal;
        // error jaringan akan tertangkap oleh provider baca di bawah.
      }
    }

    _ref.invalidate(ownerRoomsProvider);
    _ref.invalidate(ownerActiveTenantsProvider);
    _ref.invalidate(ownerHistoryTenantsProvider);
    _ref.invalidate(ownerInvoicesProvider);
    _ref.invalidate(ownerExpensesProvider);
    _ref.invalidate(ownerTicketsProvider);
    _ref.invalidate(ownerAnnouncementsProvider);

    await Future.wait([
      _ref.read(ownerRoomsProvider.future),
      _ref.read(ownerActiveTenantsProvider.future),
      _ref.read(ownerInvoicesProvider.future),
      _ref.read(ownerExpensesProvider.future),
      _ref.read(ownerTicketsProvider.future),
      _ref.read(ownerAnnouncementsProvider.future),
    ]);
  }

  /// Segarkan khusus data kamar & penghuni (setelah CRUD kamar / check-in / check-out).
  void invalidateRoomsAndTenants() {
    _ref.invalidate(ownerRoomsProvider);
    _ref.invalidate(ownerActiveTenantsProvider);
    _ref.invalidate(ownerHistoryTenantsProvider);
  }

  /// Segarkan khusus data tagihan (setelah generate tagihan massal / verifikasi).
  void invalidateInvoices() {
    _ref.invalidate(ownerInvoicesProvider);
  }
}

final ownerDataControllerProvider = Provider<OwnerDataController>(
  (ref) => OwnerDataController(ref),
);
