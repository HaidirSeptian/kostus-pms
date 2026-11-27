import '../../core/constants/app_enums.dart';
import '../../core/utils/date_helper.dart';
import 'json_parse.dart';

/// Representasi tabel `public.invoices` (mendukung Lunas & DP/Cicilan).
class InvoiceModel {
  const InvoiceModel({
    required this.id,
    required this.kostId,
    required this.tenantId,
    this.roomId,
    required this.invoiceNumber,
    required this.periodLabel,
    required this.billingYear,
    required this.billingMonth,
    this.rentAmount = 0,
    this.electricityFee = 0,
    this.waterFee = 0,
    this.wifiFee = 0,
    this.otherFee = 0,
    this.lateFee = 0,
    int? totalAmount,
    this.paidAmount = 0,
    required this.dueDate,
    this.status = InvoiceStatus.unpaid,
    this.paymentMethod = PaymentMethod.transfer,
    this.paymentProofPath,
    this.rejectionNote,
    this.paidAt,
    required this.createdAt,
    required this.updatedAt,
    this.tenantName,
    this.tenantPhone,
    this.roomNumber,
  }) : _totalAmount = totalAmount;

  final String id;
  final String kostId;
  final String tenantId;
  final String? roomId;
  final String invoiceNumber;
  final String periodLabel;
  final int billingYear;
  final int billingMonth;
  final int rentAmount;
  final int electricityFee;
  final int waterFee;
  final int wifiFee;
  final int otherFee;
  final int lateFee;
  final int? _totalAmount;
  final int paidAmount;
  final DateTime dueDate;
  final InvoiceStatus status;
  final PaymentMethod? paymentMethod;

  /// Path bukti transfer di bucket privat `kost-private-docs`.
  final String? paymentProofPath;
  final String? rejectionNote;
  final DateTime? paidAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  // Data relasi hasil embed PostgREST (`tenants(...)`, `rooms(...)`).
  final String? tenantName;
  final String? tenantPhone;
  final String? roomNumber;

  /// Total tagihan. Di database kolom ini GENERATED ALWAYS (STORED); jika
  /// belum tersedia (model baru), dihitung secara lokal dengan rumus yang sama.
  int get totalAmount =>
      _totalAmount ??
      (rentAmount + electricityFee + waterFee + wifiFee + otherFee + lateFee);

  /// Sisa yang harus dibayar.
  int get remainingAmount {
    final remaining = totalAmount - paidAmount;
    return remaining < 0 ? 0 : remaining;
  }

  bool get isPaid => status == InvoiceStatus.paid;
  bool get isPartial => status == InvoiceStatus.partial;
  bool get isPendingVerification => status == InvoiceStatus.pendingVerification;
  bool get isOverdue => status == InvoiceStatus.overdue;
  bool get hasPaymentProof =>
      paymentProofPath != null && paymentProofPath!.isNotEmpty;

  /// Tagihan memiliki pembayaran tercatat (Lunas atau DP) → layak kwitansi.
  bool get hasReceipt => isPaid || (isPartial && paidAmount > 0);

  /// Penghuni boleh mengunggah bukti bayar (sesuai RLS `Tenant submit payment proof`).
  bool get canSubmitProof =>
      status == InvoiceStatus.unpaid ||
      status == InvoiceStatus.overdue ||
      status == InvoiceStatus.partial ||
      status == InvoiceStatus.pendingVerification;

  DueCountdown get dueCountdown => DateHelper.dueCountdown(dueDate);

  factory InvoiceModel.fromJson(Map<String, dynamic> json) {
    final tenant = JsonParse.relation(json['tenant'] ?? json['tenants']);
    final room = JsonParse.relation(json['room'] ?? json['rooms']);
    return InvoiceModel(
      id: JsonParse.string(json['id']),
      kostId: JsonParse.string(json['kost_id']),
      tenantId: JsonParse.string(json['tenant_id']),
      roomId: JsonParse.stringOrNull(json['room_id']),
      invoiceNumber: JsonParse.string(json['invoice_number']),
      periodLabel: JsonParse.string(json['period_label']),
      billingYear: JsonParse.integer(json['billing_year'], DateTime.now().year),
      billingMonth: JsonParse.integer(json['billing_month'], DateTime.now().month),
      rentAmount: JsonParse.integer(json['rent_amount']),
      electricityFee: JsonParse.integer(json['electricity_fee']),
      waterFee: JsonParse.integer(json['water_fee']),
      wifiFee: JsonParse.integer(json['wifi_fee']),
      otherFee: JsonParse.integer(json['other_fee']),
      lateFee: JsonParse.integer(json['late_fee']),
      totalAmount: json['total_amount'] == null
          ? null
          : JsonParse.integer(json['total_amount']),
      paidAmount: JsonParse.integer(json['paid_amount']),
      dueDate: JsonParse.date(json['due_date']),
      status: InvoiceStatus.fromValue(json['status'] as String?),
      paymentMethod: PaymentMethod.tryFromValue(json['payment_method'] as String?),
      paymentProofPath: JsonParse.stringOrNull(json['payment_proof_path']),
      rejectionNote: JsonParse.stringOrNull(json['rejection_note']),
      paidAt: JsonParse.timestampOrNull(json['paid_at']),
      createdAt: JsonParse.timestamp(json['created_at']),
      updatedAt: JsonParse.timestamp(json['updated_at']),
      tenantName: JsonParse.stringOrNull(tenant?['full_name']),
      tenantPhone: JsonParse.stringOrNull(tenant?['phone']),
      roomNumber: JsonParse.stringOrNull(room?['room_number']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        ...toWriteJson(),
        'total_amount': totalAmount,
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
      };

  /// Payload INSERT/UPDATE oleh pemilik.
  ///
  /// `total_amount` TIDAK disertakan karena kolom GENERATED di PostgreSQL
  /// akan menolak nilai eksplisit.
  Map<String, dynamic> toWriteJson() => {
        'kost_id': kostId,
        'tenant_id': tenantId,
        'room_id': roomId,
        'invoice_number': invoiceNumber,
        'period_label': periodLabel.trim(),
        'billing_year': billingYear,
        'billing_month': billingMonth,
        'rent_amount': rentAmount,
        'electricity_fee': electricityFee,
        'water_fee': waterFee,
        'wifi_fee': wifiFee,
        'other_fee': otherFee,
        'late_fee': lateFee,
        'paid_amount': paidAmount,
        'due_date': DateHelper.toDbDate(dueDate),
        'status': status.value,
        'payment_method': paymentMethod?.value,
        'payment_proof_path': paymentProofPath,
        'rejection_note': rejectionNote,
        'paid_at': paidAt?.toUtc().toIso8601String(),
      };

  InvoiceModel copyWith({
    String? id,
    String? kostId,
    String? tenantId,
    Object? roomId = unset,
    String? invoiceNumber,
    String? periodLabel,
    int? billingYear,
    int? billingMonth,
    int? rentAmount,
    int? electricityFee,
    int? waterFee,
    int? wifiFee,
    int? otherFee,
    int? lateFee,
    int? paidAmount,
    DateTime? dueDate,
    InvoiceStatus? status,
    Object? paymentMethod = unset,
    Object? paymentProofPath = unset,
    Object? rejectionNote = unset,
    Object? paidAt = unset,
    DateTime? createdAt,
    DateTime? updatedAt,
    Object? tenantName = unset,
    Object? tenantPhone = unset,
    Object? roomNumber = unset,
  }) {
    final amountsChanged = rentAmount != null ||
        electricityFee != null ||
        waterFee != null ||
        wifiFee != null ||
        otherFee != null ||
        lateFee != null;
    return InvoiceModel(
      id: id ?? this.id,
      kostId: kostId ?? this.kostId,
      tenantId: tenantId ?? this.tenantId,
      roomId: identical(roomId, unset) ? this.roomId : roomId as String?,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      periodLabel: periodLabel ?? this.periodLabel,
      billingYear: billingYear ?? this.billingYear,
      billingMonth: billingMonth ?? this.billingMonth,
      rentAmount: rentAmount ?? this.rentAmount,
      electricityFee: electricityFee ?? this.electricityFee,
      waterFee: waterFee ?? this.waterFee,
      wifiFee: wifiFee ?? this.wifiFee,
      otherFee: otherFee ?? this.otherFee,
      lateFee: lateFee ?? this.lateFee,
      // Jika komponen biaya berubah, total dihitung ulang secara lokal.
      totalAmount: amountsChanged ? null : _totalAmount,
      paidAmount: paidAmount ?? this.paidAmount,
      dueDate: dueDate ?? this.dueDate,
      status: status ?? this.status,
      paymentMethod: identical(paymentMethod, unset)
          ? this.paymentMethod
          : paymentMethod as PaymentMethod?,
      paymentProofPath: identical(paymentProofPath, unset)
          ? this.paymentProofPath
          : paymentProofPath as String?,
      rejectionNote: identical(rejectionNote, unset)
          ? this.rejectionNote
          : rejectionNote as String?,
      paidAt: identical(paidAt, unset) ? this.paidAt : paidAt as DateTime?,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      tenantName:
          identical(tenantName, unset) ? this.tenantName : tenantName as String?,
      tenantPhone:
          identical(tenantPhone, unset) ? this.tenantPhone : tenantPhone as String?,
      roomNumber:
          identical(roomNumber, unset) ? this.roomNumber : roomNumber as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is InvoiceModel && other.id == id && other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(id, updatedAt);
}
