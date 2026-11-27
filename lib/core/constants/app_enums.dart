/// Enum status & kategori yang memetakan nilai `CHECK` constraint pada skema
/// `supabase/migrations/001_kostus_pms_schema.sql`.
///
/// Setiap enum menyimpan [value] (string persis di database) dan [label]
/// (teks Bahasa Indonesia untuk UI).
library;

/// `user_profiles.role`
enum UserRole {
  owner('owner', 'Pemilik Kost'),
  tenant('tenant', 'Penghuni Kost');

  const UserRole(this.value, this.label);
  final String value;
  final String label;

  static UserRole fromValue(String? value) => UserRole.values.firstWhere(
        (e) => e.value == value,
        orElse: () => UserRole.tenant,
      );
}

/// `rooms.status`
enum RoomStatus {
  available('available', 'Tersedia'),
  occupied('occupied', 'Terisi'),
  maintenance('maintenance', 'Perbaikan');

  const RoomStatus(this.value, this.label);
  final String value;
  final String label;

  static RoomStatus fromValue(String? value) => RoomStatus.values.firstWhere(
        (e) => e.value == value,
        orElse: () => RoomStatus.available,
      );
}

/// `tenants.duration_type`
enum DurationType {
  monthly('monthly', 'Bulanan', 1),
  semester('semester', '6 Bulan', 6),
  yearly('yearly', 'Tahunan', 12);

  const DurationType(this.value, this.label, this.months);
  final String value;
  final String label;

  /// Jumlah bulan yang dicakup satu periode tagihan.
  final int months;

  static DurationType fromValue(String? value) =>
      DurationType.values.firstWhere(
        (e) => e.value == value,
        orElse: () => DurationType.monthly,
      );
}

/// `invoices.status`
enum InvoiceStatus {
  unpaid('unpaid', 'Belum Bayar'),
  pendingVerification('pending_verification', 'Menunggu Verifikasi'),
  partial('partial', 'DP / Cicilan'),
  paid('paid', 'Lunas'),
  overdue('overdue', 'Menunggak');

  const InvoiceStatus(this.value, this.label);
  final String value;
  final String label;

  /// Tagihan masih memiliki sisa yang harus dibayar.
  bool get isOutstanding => this != InvoiceStatus.paid;

  static InvoiceStatus fromValue(String? value) =>
      InvoiceStatus.values.firstWhere(
        (e) => e.value == value,
        orElse: () => InvoiceStatus.unpaid,
      );
}

/// `invoices.payment_method`
enum PaymentMethod {
  transfer('transfer', 'Transfer Bank'),
  qris('qris', 'QRIS'),
  cash('cash', 'Tunai');

  const PaymentMethod(this.value, this.label);
  final String value;
  final String label;

  static PaymentMethod? tryFromValue(String? value) {
    for (final e in PaymentMethod.values) {
      if (e.value == value) return e;
    }
    return null;
  }
}

/// `expenses.category`
enum ExpenseCategory {
  electricity('electricity', 'Listrik'),
  water('water', 'Air'),
  wifi('wifi', 'WiFi'),
  maintenance('maintenance', 'Perawatan'),
  cleaning('cleaning', 'Kebersihan'),
  tax('tax', 'Pajak'),
  other('other', 'Lainnya');

  const ExpenseCategory(this.value, this.label);
  final String value;
  final String label;

  static ExpenseCategory fromValue(String? value) =>
      ExpenseCategory.values.firstWhere(
        (e) => e.value == value,
        orElse: () => ExpenseCategory.other,
      );
}

/// `maintenance_tickets.priority`
enum TicketPriority {
  low('low', 'Rendah'),
  medium('medium', 'Sedang'),
  high('high', 'Tinggi');

  const TicketPriority(this.value, this.label);
  final String value;
  final String label;

  static TicketPriority fromValue(String? value) =>
      TicketPriority.values.firstWhere(
        (e) => e.value == value,
        orElse: () => TicketPriority.medium,
      );
}

/// `maintenance_tickets.status`
enum TicketStatus {
  pending('pending', 'Menunggu'),
  inProgress('in_progress', 'Diproses'),
  resolved('resolved', 'Selesai');

  const TicketStatus(this.value, this.label);
  final String value;
  final String label;

  static TicketStatus fromValue(String? value) =>
      TicketStatus.values.firstWhere(
        (e) => e.value == value,
        orElse: () => TicketStatus.pending,
      );
}
