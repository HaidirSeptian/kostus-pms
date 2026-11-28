import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/date_helper.dart';
import '../../core/utils/network_health_monitor.dart';
import '../models/models.dart';
import 'pms_exception.dart';
import 'rpc_results.dart';

export 'pms_exception.dart';
export 'rpc_results.dart';

/// Repository tunggal KostUs yang membaca & menulis langsung ke Supabase
/// sesuai skema `supabase/migrations/001_kostus_pms_schema.sql`.
///
/// Seluruh method melempar [PmsException] berisi pesan ramah berbahasa
/// Indonesia bila terjadi kegagalan (RLS, constraint, jaringan, dsb.).
class SupabasePmsRepository {
  SupabasePmsRepository(this._client, {Duration timeout = const Duration(seconds: 20)})
      : _timeout = timeout;

  final SupabaseClient _client;
  final Duration _timeout;
  static const Uuid _uuid = Uuid();

  // Nama tabel
  static const String _tUserProfiles = 'user_profiles';
  static const String _tKostProfiles = 'kost_profiles';
  static const String _tRooms = 'rooms';
  static const String _tTenants = 'tenants';
  static const String _tInvoices = 'invoices';
  static const String _tExpenses = 'expenses';
  static const String _tTickets = 'maintenance_tickets';
  static const String _tAnnouncements = 'announcements';

  // Select dengan relasi (embed PostgREST)
  static const String _selectTenant = '*, rooms(*)';
  static const String _selectInvoice = '*, tenants(full_name, phone), rooms(room_number)';
  static const String _selectTicket = '*, tenants(full_name, phone), rooms(room_number)';

  /// ID pengguna yang sedang login (`auth.uid()`), atau `null`.
  String? get currentUserId => _client.auth.currentUser?.id;

  String _requireUserId() {
    final uid = currentUserId;
    if (uid == null) {
      throw const PmsException(
        'Sesi Anda telah berakhir. Silakan masuk kembali.',
        code: 'no_session',
      );
    }
    return uid;
  }

  /// Bungkus setiap panggilan Supabase: timeout + mapping error Indonesia.
  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      final result = await action().timeout(_timeout);
      NetworkHealthMonitor.instance.reportOnline();
      return result;
    } catch (e) {
      final mapped = PmsErrorMapper.map(e);
      NetworkHealthMonitor.instance.reportErrorCode(mapped.code);
      throw mapped;
    }
  }

  static List<T> _mapList<T>(
    List<dynamic> rows,
    T Function(Map<String, dynamic>) fromJson,
  ) =>
      rows.map((row) => fromJson(Map<String, dynamic>.from(row as Map))).toList();

  /// Normalisasi hasil RPC yang dapat berupa objek tunggal atau list 1 baris.
  static Map<String, dynamic> _rpcObject(dynamic result) {
    if (result is Map) return Map<String, dynamic>.from(result);
    if (result is List && result.isNotEmpty && result.first is Map) {
      return Map<String, dynamic>.from(result.first as Map);
    }
    throw const PmsException('Respons server tidak sesuai. Silakan coba lagi.');
  }

  static int _rpcInt(dynamic result) {
    if (result is int) return result;
    if (result is num) return result.toInt();
    return int.tryParse('$result') ?? 0;
  }

  // ===========================================================================
  // 1) USER PROFILES
  // ===========================================================================

  /// Profil pengguna yang sedang login (`null` jika baris belum terbentuk).
  Future<UserProfile?> fetchCurrentUserProfile() => _guard(() async {
        final uid = _requireUserId();
        final row = await _client.from(_tUserProfiles).select().eq('id', uid).maybeSingle();
        return row == null ? null : UserProfile.fromJson(row);
      });

  /// Perbarui nama, nomor HP, dan avatar milik pengguna sendiri.
  Future<UserProfile> updateCurrentUserProfile({
    required String fullName,
    required String phone,
    Object? avatarUrl = unset,
  }) =>
      _guard(() async {
        final uid = _requireUserId();
        final payload = <String, dynamic>{
          'full_name': fullName.trim(),
          'phone': phone.trim(),
          if (!identical(avatarUrl, unset)) 'avatar_url': avatarUrl as String?,
        };
        final row = await _client
            .from(_tUserProfiles)
            .update(payload)
            .eq('id', uid)
            .select()
            .single();
        return UserProfile.fromJson(row);
      });

  // ===========================================================================
  // 2) KOST PROFILES
  // ===========================================================================

  /// Kost milik pemilik yang sedang login (`null` jika belum onboarding).
  Future<KostProfile?> fetchOwnedKost() => _guard(() async {
        final uid = _requireUserId();
        final rows = await _client
            .from(_tKostProfiles)
            .select()
            .eq('owner_user_id', uid)
            .order('created_at')
            .limit(1);
        return rows.isEmpty ? null : KostProfile.fromJson(rows.first);
      });

  /// Seluruh kost milik pemilik (mendukung skema multi-properti).
  Future<List<KostProfile>> fetchOwnedKosts() => _guard(() async {
        final uid = _requireUserId();
        final rows = await _client
            .from(_tKostProfiles)
            .select()
            .eq('owner_user_id', uid)
            .order('created_at');
        return _mapList(rows, KostProfile.fromJson);
      });

  /// Ambil profil kost berdasarkan ID (pemilik atau penghuni aktifnya).
  Future<KostProfile?> fetchKostById(String kostId) => _guard(() async {
        final row =
            await _client.from(_tKostProfiles).select().eq('id', kostId).maybeSingle();
        return row == null ? null : KostProfile.fromJson(row);
      });

  /// Buat profil kost baru. `owner_user_id` selalu dipaksa = `auth.uid()`.
  Future<KostProfile> createKostProfile(KostProfile kost) => _guard(() async {
        final uid = _requireUserId();
        final payload = kost.copyWith(ownerUserId: uid).toWriteJson();
        final row = await _client.from(_tKostProfiles).insert(payload).select().single();
        return KostProfile.fromJson(row);
      });

  /// Simpan seluruh perubahan pengaturan kost.
  Future<KostProfile> updateKostProfile(KostProfile kost) => _guard(() async {
        final payload = kost.toWriteJson()..remove('owner_user_id');
        final row = await _client
            .from(_tKostProfiles)
            .update(payload)
            .eq('id', kost.id)
            .select()
            .single();
        return KostProfile.fromJson(row);
      });

  /// Perbarui sebagian kolom kost (mis. hanya `logo_url` atau `rules_json`).
  Future<KostProfile> updateKostFields(String kostId, Map<String, dynamic> fields) =>
      _guard(() async {
        final payload = Map<String, dynamic>.from(fields)
          ..remove('id')
          ..remove('owner_user_id')
          ..remove('created_at')
          ..remove('updated_at');
        final row = await _client
            .from(_tKostProfiles)
            .update(payload)
            .eq('id', kostId)
            .select()
            .single();
        return KostProfile.fromJson(row);
      });

  // ===========================================================================
  // 3) ROOMS
  // ===========================================================================

  Future<List<RoomModel>> fetchRooms(
    String kostId, {
    RoomStatus? status,
    String? floor,
  }) =>
      _guard(() async {
        var query = _client.from(_tRooms).select().eq('kost_id', kostId);
        if (status != null) query = query.eq('status', status.value);
        if (floor != null && floor.isNotEmpty) query = query.eq('floor', floor);
        final rows = await query.order('floor').order('room_number');
        return _mapList(rows, RoomModel.fromJson);
      });

  Future<List<RoomModel>> fetchAvailableRooms(String kostId) =>
      fetchRooms(kostId, status: RoomStatus.available);

  Future<RoomModel?> fetchRoom(String roomId) => _guard(() async {
        final row = await _client.from(_tRooms).select().eq('id', roomId).maybeSingle();
        return row == null ? null : RoomModel.fromJson(row);
      });

  /// Kamar milik penghuni yang sedang login (RLS: tenant read own room).
  Future<RoomModel?> fetchMyRoom(String roomId) => fetchRoom(roomId);

  Future<RoomModel> createRoom(RoomModel room) => _guard(() async {
        final row = await _client.from(_tRooms).insert(room.toWriteJson()).select().single();
        return RoomModel.fromJson(row);
      });

  Future<RoomModel> updateRoom(RoomModel room) => _guard(() async {
        final payload = room.toWriteJson()..remove('kost_id');
        final row = await _client
            .from(_tRooms)
            .update(payload)
            .eq('id', room.id)
            .select()
            .single();
        return RoomModel.fromJson(row);
      });

  /// Ubah status kamar. Status `occupied` hanya diatur via RPC check-in, dan
  /// kamar berpenghuni aktif tidak boleh diubah manual.
  Future<RoomModel> updateRoomStatus(String roomId, RoomStatus status) =>
      _guard(() async {
        if (status == RoomStatus.occupied) {
          throw const PmsException(
            'Status "Terisi" diatur otomatis saat check-in penghuni.',
            code: 'invalid_status',
          );
        }
        await _ensureRoomHasNoActiveTenant(
          roomId,
          'Kamar masih ditempati penghuni aktif. Lakukan check-out terlebih dahulu.',
        );
        final row = await _client
            .from(_tRooms)
            .update({'status': status.value})
            .eq('id', roomId)
            .select()
            .single();
        return RoomModel.fromJson(row);
      });

  /// Hapus kamar (ditolak jika masih ada penghuni aktif).
  Future<void> deleteRoom(String roomId) => _guard(() async {
        await _ensureRoomHasNoActiveTenant(
          roomId,
          'Kamar masih ditempati penghuni aktif. Lakukan check-out sebelum menghapus kamar.',
        );
        await _client.from(_tRooms).delete().eq('id', roomId);
      });

  Future<void> _ensureRoomHasNoActiveTenant(String roomId, String message) async {
    final active = await _client
        .from(_tTenants)
        .select('id')
        .eq('room_id', roomId)
        .eq('is_active', true)
        .limit(1);
    if (active.isNotEmpty) {
      throw PmsException(message, code: 'room_occupied');
    }
  }

  // ===========================================================================
  // 4) TENANTS (+ RPC check_in_tenant, check_out_tenant, claim_tenant_invite_code)
  // ===========================================================================

  /// Daftar penghuni sebuah kost. [isActive] `null` = semua (aktif & riwayat).
  Future<List<TenantModel>> fetchTenants(String kostId, {bool? isActive = true}) =>
      _guard(() async {
        var query = _client.from(_tTenants).select(_selectTenant).eq('kost_id', kostId);
        if (isActive != null) query = query.eq('is_active', isActive);
        final rows = await query.order('full_name');
        return _mapList(rows, TenantModel.fromJson);
      });

  Future<TenantModel?> fetchTenant(String tenantId) => _guard(() async {
        final row = await _client
            .from(_tTenants)
            .select(_selectTenant)
            .eq('id', tenantId)
            .maybeSingle();
        return row == null ? null : TenantModel.fromJson(row);
      });

  /// Penghuni aktif di sebuah kamar (untuk menampilkan nama di grid kamar).
  Future<TenantModel?> fetchActiveTenantOfRoom(String roomId) => _guard(() async {
        final rows = await _client
            .from(_tTenants)
            .select(_selectTenant)
            .eq('room_id', roomId)
            .eq('is_active', true)
            .limit(1);
        return rows.isEmpty ? null : TenantModel.fromJson(rows.first);
      });

  /// Data sewa aktif milik akun penghuni yang sedang login
  /// (`null` jika belum mengklaim kode akses).
  Future<TenantModel?> fetchMyActiveTenancy() => _guard(() async {
        final uid = _requireUserId();
        final rows = await _client
            .from(_tTenants)
            .select(_selectTenant)
            .eq('auth_user_id', uid)
            .eq('is_active', true)
            .order('check_in_date', ascending: false)
            .limit(1);
        return rows.isEmpty ? null : TenantModel.fromJson(rows.first);
      });

  /// Perbarui profil penghuni (nama, HP, kontak darurat, KTP, jadwal tagih).
  Future<TenantModel> updateTenant(TenantModel tenant) => _guard(() async {
        final row = await _client
            .from(_tTenants)
            .update(tenant.toUpdateJson())
            .eq('id', tenant.id)
            .select(_selectTenant)
            .single();
        return TenantModel.fromJson(row);
      });

  /// RPC atomik: kunci kamar → buat penghuni + kode akses → kamar `occupied`.
  Future<CheckInResult> checkInTenant({
    required String kostId,
    required String roomId,
    required String fullName,
    required String phone,
    String emergencyName = '',
    String emergencyPhone = '',
    DateTime? checkInDate,
    int billingDay = 1,
    DurationType durationType = DurationType.monthly,
    int occupantsCount = 1,
    int depositAmount = 0,
    String? ktpPhotoPath,
  }) =>
      _guard(() async {
        final result = await _client.rpc('check_in_tenant', params: {
          'p_kost_id': kostId,
          'p_room_id': roomId,
          'p_full_name': fullName.trim(),
          'p_phone': phone.trim(),
          'p_emergency_name': emergencyName.trim(),
          'p_emergency_phone': emergencyPhone.trim(),
          'p_check_in_date': DateHelper.toDbDate(checkInDate ?? DateHelper.today()),
          'p_billing_day': billingDay.clamp(1, 28),
          'p_duration_type': durationType.value,
          'p_occupants_count': occupantsCount.clamp(1, 2),
          'p_deposit_amount': depositAmount < 0 ? 0 : depositAmount,
          'p_ktp_photo_path': ktpPhotoPath,
        });
        return CheckInResult.fromJson(_rpcObject(result));
      });

  /// RPC atomik: nonaktifkan penghuni → kamar kembali `available`.
  /// Riwayat tagihan tetap tersimpan.
  Future<void> checkOutTenant(String tenantId) => _guard(() async {
        await _client.rpc('check_out_tenant', params: {'p_tenant_id': tenantId});
      });

  /// RPC: hubungkan akun penghuni yang login dengan kode akses `KST-XXXXXX`.
  Future<ClaimInviteResult> claimTenantInviteCode(String inviteCode) =>
      _guard(() async {
        final code = inviteCode.trim().toUpperCase();
        if (code.isEmpty) {
          throw const PmsException('Kode akses wajib diisi.', code: 'empty_code');
        }
        final result = await _client.rpc(
          'claim_tenant_invite_code',
          params: {'p_invite_code': code},
        );
        return ClaimInviteResult.fromJson(_rpcObject(result));
      });

  // ===========================================================================
  // 5) INVOICES (+ RPC generate_monthly_invoices, refresh_overdue_invoices,
  //    verify_invoice_payment)
  // ===========================================================================

  /// Daftar tagihan dengan filter opsional.
  Future<List<InvoiceModel>> fetchInvoices(
    String kostId, {
    List<InvoiceStatus>? statuses,
    String? tenantId,
    int? billingYear,
    int? billingMonth,
    DateTime? dueFrom,
    DateTime? dueTo,
    int? limit,
  }) =>
      _guard(() async {
        var query = _client.from(_tInvoices).select(_selectInvoice).eq('kost_id', kostId);
        if (statuses != null && statuses.isNotEmpty) {
          query = query.inFilter('status', statuses.map((s) => s.value).toList());
        }
        if (tenantId != null) query = query.eq('tenant_id', tenantId);
        if (billingYear != null) query = query.eq('billing_year', billingYear);
        if (billingMonth != null) query = query.eq('billing_month', billingMonth);
        if (dueFrom != null) query = query.gte('due_date', DateHelper.toDbDate(dueFrom));
        if (dueTo != null) query = query.lte('due_date', DateHelper.toDbDate(dueTo));

        var ordered = query
            .order('due_date', ascending: false)
            .order('created_at', ascending: false);
        if (limit != null) ordered = ordered.limit(limit);
        final rows = await ordered;
        return _mapList(rows, InvoiceModel.fromJson);
      });

  /// Tagihan yang pembayarannya tercatat (lunas/DP) dalam rentang `paid_at`
  /// atau `updated_at` — untuk laporan pemasukan & grafik arus kas.
  Future<List<InvoiceModel>> fetchPaidInvoicesBetween(
    String kostId, {
    required DateTime from,
    required DateTime to,
  }) =>
      _guard(() async {
        final rows = await _client
            .from(_tInvoices)
            .select(_selectInvoice)
            .eq('kost_id', kostId)
            .inFilter('status', [InvoiceStatus.paid.value, InvoiceStatus.partial.value])
            .gte('updated_at', from.toUtc().toIso8601String())
            .lt('updated_at', to.toUtc().toIso8601String())
            .order('updated_at', ascending: false);
        return _mapList(rows, InvoiceModel.fromJson);
      });

  /// Seluruh tagihan milik satu penghuni (pemilik atau penghuni itu sendiri).
  Future<List<InvoiceModel>> fetchTenantInvoices(String tenantId) => _guard(() async {
        final rows = await _client
            .from(_tInvoices)
            .select(_selectInvoice)
            .eq('tenant_id', tenantId)
            .order('billing_year', ascending: false)
            .order('billing_month', ascending: false)
            .order('created_at', ascending: false);
        return _mapList(rows, InvoiceModel.fromJson);
      });

  Future<InvoiceModel?> fetchInvoice(String invoiceId) => _guard(() async {
        final row = await _client
            .from(_tInvoices)
            .select(_selectInvoice)
            .eq('id', invoiceId)
            .maybeSingle();
        return row == null ? null : InvoiceModel.fromJson(row);
      });

  /// Buat tagihan satuan (di luar jadwal massal). Jika `invoiceNumber`
  /// kosong, nomor dibuat otomatis format `INV-YYYYMM-KAMAR-XXXX`.
  Future<InvoiceModel> createInvoice(InvoiceModel invoice, {String? roomNumber}) =>
      _guard(() async {
        final numbered = invoice.invoiceNumber.trim().isEmpty
            ? invoice.copyWith(
                invoiceNumber: generateInvoiceNumber(
                  invoice.billingYear,
                  invoice.billingMonth,
                  roomNumber ?? invoice.roomNumber ?? '',
                ),
              )
            : invoice;
        final row = await _client
            .from(_tInvoices)
            .insert(numbered.toWriteJson())
            .select(_selectInvoice)
            .single();
        return InvoiceModel.fromJson(row);
      });

  /// Perbarui rincian tagihan oleh pemilik (nominal, tenggat, catatan, dll.).
  Future<InvoiceModel> updateInvoice(InvoiceModel invoice) => _guard(() async {
        final payload = invoice.toWriteJson()
          ..remove('kost_id')
          ..remove('invoice_number');
        final row = await _client
            .from(_tInvoices)
            .update(payload)
            .eq('id', invoice.id)
            .select(_selectInvoice)
            .single();
        return InvoiceModel.fromJson(row);
      });

  Future<void> deleteInvoice(String invoiceId) => _guard(() async {
        await _client.from(_tInvoices).delete().eq('id', invoiceId);
      });

  /// Penghuni mengirim bukti transfer → status `pending_verification`
  /// (sesuai kebijakan RLS `Tenant submit payment proof`).
  Future<InvoiceModel> submitPaymentProof({
    required String invoiceId,
    required String proofPath,
    PaymentMethod method = PaymentMethod.transfer,
  }) =>
      _guard(() async {
        final row = await _client
            .from(_tInvoices)
            .update({
              'payment_proof_path': proofPath,
              'payment_method': method.value,
              'status': InvoiceStatus.pendingVerification.value,
              'rejection_note': null,
            })
            .eq('id', invoiceId)
            .select(_selectInvoice)
            .single();
        return InvoiceModel.fromJson(row);
      });

  /// RPC: buat tagihan massal untuk seluruh penghuni aktif dalam 1 klik.
  /// Mengembalikan jumlah tagihan baru yang berhasil dibuat.
  Future<int> generateMonthlyInvoices({
    required String kostId,
    required int billingYear,
    required int billingMonth,
    String? periodLabel,
    int electricityFee = 0,
    int waterFee = 0,
    int wifiFee = 0,
  }) =>
      _guard(() async {
        final result = await _client.rpc('generate_monthly_invoices', params: {
          'p_kost_id': kostId,
          'p_billing_year': billingYear,
          'p_billing_month': billingMonth,
          'p_period_label': (periodLabel == null || periodLabel.trim().isEmpty)
              ? DateHelper.monthYearLabel(billingYear, billingMonth)
              : periodLabel.trim(),
          'p_electricity_fee': electricityFee < 0 ? 0 : electricityFee,
          'p_water_fee': waterFee < 0 ? 0 : waterFee,
          'p_wifi_fee': wifiFee < 0 ? 0 : wifiFee,
        });
        return _rpcInt(result);
      });

  /// RPC: perbarui status menunggak & hitung denda harian otomatis.
  /// Mengembalikan jumlah tagihan yang diperbarui.
  Future<int> refreshOverdueInvoices(String kostId) => _guard(() async {
        final result = await _client.rpc(
          'refresh_overdue_invoices',
          params: {'p_kost_id': kostId},
        );
        return _rpcInt(result);
      });

  /// RPC: verifikasi pembayaran oleh pemilik.
  ///
  /// - Lunas penuh: `approve: true`, [paidAmount] `null` (atau ≥ total).
  /// - DP/Cicilan : `approve: true`, [paidAmount] < total → status `partial`.
  /// - Tolak      : `approve: false`, isi [rejectionNote].
  Future<InvoiceModel> verifyInvoicePayment({
    required String invoiceId,
    required bool approve,
    int? paidAmount,
    PaymentMethod method = PaymentMethod.transfer,
    String? rejectionNote,
  }) =>
      _guard(() async {
        if (!approve && (rejectionNote == null || rejectionNote.trim().isEmpty)) {
          throw const PmsException(
            'Alasan penolakan wajib diisi agar penghuni mengetahui kendalanya.',
            code: 'empty_rejection_note',
          );
        }
        if (approve && paidAmount != null && paidAmount <= 0) {
          throw const PmsException(
            'Nominal pembayaran harus lebih dari Rp 0.',
            code: 'invalid_amount',
          );
        }
        final result = await _client.rpc('verify_invoice_payment', params: {
          'p_invoice_id': invoiceId,
          'p_approve': approve,
          'p_paid_amount': paidAmount,
          'p_payment_method': method.value,
          'p_rejection_note': rejectionNote?.trim(),
        });
        final updated = InvoiceModel.fromJson(_rpcObject(result));
        // Ambil ulang beserta relasi penghuni & kamar untuk UI.
        try {
          return await fetchInvoice(updated.id) ?? updated;
        } catch (_) {
          return updated;
        }
      });

  /// Nomor tagihan unik format `INV-YYYYMM-KAMAR-XXXX` (selaras dengan RPC).
  static String generateInvoiceNumber(int year, int month, String roomNumber) {
    final room = roomNumber.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final suffix = _uuid.v4().replaceAll('-', '').substring(0, 4).toUpperCase();
    final period = '$year${month.toString().padLeft(2, '0')}';
    return room.isEmpty ? 'INV-$period-$suffix' : 'INV-$period-$room-$suffix';
  }

  // ===========================================================================
  // 6) EXPENSES (khusus pemilik)
  // ===========================================================================

  Future<List<ExpenseModel>> fetchExpenses(
    String kostId, {
    DateTime? from,
    DateTime? to,
    ExpenseCategory? category,
  }) =>
      _guard(() async {
        var query = _client.from(_tExpenses).select().eq('kost_id', kostId);
        if (from != null) query = query.gte('expense_date', DateHelper.toDbDate(from));
        if (to != null) query = query.lte('expense_date', DateHelper.toDbDate(to));
        if (category != null) query = query.eq('category', category.value);
        final rows = await query
            .order('expense_date', ascending: false)
            .order('created_at', ascending: false);
        return _mapList(rows, ExpenseModel.fromJson);
      });

  Future<ExpenseModel> createExpense(ExpenseModel expense) => _guard(() async {
        _validateExpense(expense);
        final row =
            await _client.from(_tExpenses).insert(expense.toWriteJson()).select().single();
        return ExpenseModel.fromJson(row);
      });

  Future<ExpenseModel> updateExpense(ExpenseModel expense) => _guard(() async {
        _validateExpense(expense);
        final payload = expense.toWriteJson()..remove('kost_id');
        final row = await _client
            .from(_tExpenses)
            .update(payload)
            .eq('id', expense.id)
            .select()
            .single();
        return ExpenseModel.fromJson(row);
      });

  Future<void> deleteExpense(String expenseId) => _guard(() async {
        await _client.from(_tExpenses).delete().eq('id', expenseId);
      });

  void _validateExpense(ExpenseModel expense) {
    if (expense.title.trim().isEmpty) {
      throw const PmsException('Judul pengeluaran wajib diisi.', code: 'empty_title');
    }
    if (expense.amount <= 0) {
      throw const PmsException('Nominal pengeluaran harus lebih dari Rp 0.',
          code: 'invalid_amount');
    }
  }

  // ===========================================================================
  // 7) MAINTENANCE TICKETS
  // ===========================================================================

  /// Seluruh tiket keluhan sebuah kost (sisi pemilik).
  Future<List<MaintenanceTicket>> fetchTickets(
    String kostId, {
    TicketStatus? status,
  }) =>
      _guard(() async {
        var query = _client.from(_tTickets).select(_selectTicket).eq('kost_id', kostId);
        if (status != null) query = query.eq('status', status.value);
        final rows = await query.order('created_at', ascending: false);
        return _mapList(rows, MaintenanceTicket.fromJson);
      });

  /// Tiket milik satu penghuni (sisi penghuni).
  Future<List<MaintenanceTicket>> fetchTenantTickets(String tenantId) =>
      _guard(() async {
        final rows = await _client
            .from(_tTickets)
            .select(_selectTicket)
            .eq('tenant_id', tenantId)
            .order('created_at', ascending: false);
        return _mapList(rows, MaintenanceTicket.fromJson);
      });

  Future<MaintenanceTicket?> fetchTicket(String ticketId) => _guard(() async {
        final row = await _client
            .from(_tTickets)
            .select(_selectTicket)
            .eq('id', ticketId)
            .maybeSingle();
        return row == null ? null : MaintenanceTicket.fromJson(row);
      });

  /// Penghuni membuat tiket keluhan baru (status selalu `pending`).
  Future<MaintenanceTicket> createTicket(MaintenanceTicket ticket) => _guard(() async {
        if (ticket.title.trim().isEmpty || ticket.description.trim().isEmpty) {
          throw const PmsException('Judul dan deskripsi keluhan wajib diisi.',
              code: 'empty_fields');
        }
        final payload = ticket
            .copyWith(status: TicketStatus.pending, ownerNote: '')
            .toWriteJson();
        final row =
            await _client.from(_tTickets).insert(payload).select(_selectTicket).single();
        return MaintenanceTicket.fromJson(row);
      });

  /// Pemilik memperbarui status & catatan pengerjaan.
  Future<MaintenanceTicket> updateTicketStatus({
    required String ticketId,
    required TicketStatus status,
    String? ownerNote,
  }) =>
      _guard(() async {
        final row = await _client
            .from(_tTickets)
            .update({
              'status': status.value,
              if (ownerNote != null) 'owner_note': ownerNote.trim(),
            })
            .eq('id', ticketId)
            .select(_selectTicket)
            .single();
        return MaintenanceTicket.fromJson(row);
      });

  Future<void> deleteTicket(String ticketId) => _guard(() async {
        await _client.from(_tTickets).delete().eq('id', ticketId);
      });

  // ===========================================================================
  // 8) ANNOUNCEMENTS
  // ===========================================================================

  /// Pengumuman kost; yang di-pin tampil paling atas.
  Future<List<AnnouncementModel>> fetchAnnouncements(String kostId, {int? limit}) =>
      _guard(() async {
        var query = _client
            .from(_tAnnouncements)
            .select()
            .eq('kost_id', kostId)
            .order('is_pinned', ascending: false)
            .order('created_at', ascending: false);
        if (limit != null) query = query.limit(limit);
        final rows = await query;
        return _mapList(rows, AnnouncementModel.fromJson);
      });

  Future<AnnouncementModel> createAnnouncement(AnnouncementModel announcement) =>
      _guard(() async {
        if (announcement.title.trim().isEmpty || announcement.body.trim().isEmpty) {
          throw const PmsException('Judul dan isi pengumuman wajib diisi.',
              code: 'empty_fields');
        }
        final row = await _client
            .from(_tAnnouncements)
            .insert(announcement.toWriteJson())
            .select()
            .single();
        return AnnouncementModel.fromJson(row);
      });

  Future<AnnouncementModel> updateAnnouncement(AnnouncementModel announcement) =>
      _guard(() async {
        final payload = announcement.toWriteJson()..remove('kost_id');
        final row = await _client
            .from(_tAnnouncements)
            .update(payload)
            .eq('id', announcement.id)
            .select()
            .single();
        return AnnouncementModel.fromJson(row);
      });

  Future<AnnouncementModel> setAnnouncementPinned(String announcementId, bool pinned) =>
      _guard(() async {
        final row = await _client
            .from(_tAnnouncements)
            .update({'is_pinned': pinned})
            .eq('id', announcementId)
            .select()
            .single();
        return AnnouncementModel.fromJson(row);
      });

  Future<void> deleteAnnouncement(String announcementId) => _guard(() async {
        await _client.from(_tAnnouncements).delete().eq('id', announcementId);
      });
}
