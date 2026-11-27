import '../../core/constants/app_enums.dart';
import '../../core/utils/date_helper.dart';
import 'json_parse.dart';
import 'room_model.dart';

/// Representasi tabel `public.tenants` (penghuni kost & kode akses unik).
class TenantModel {
  const TenantModel({
    required this.id,
    required this.kostId,
    this.roomId,
    this.authUserId,
    required this.fullName,
    required this.phone,
    this.ktpPhotoPath,
    this.emergencyContactName = '',
    this.emergencyContactPhone = '',
    required this.inviteCode,
    required this.checkInDate,
    this.checkOutDate,
    this.billingDayOfMonth = 1,
    this.durationType = DurationType.monthly,
    this.occupantsCount = 1,
    this.depositAmount = 0,
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
    this.room,
  });

  final String id;
  final String kostId;
  final String? roomId;

  /// Terisi setelah penghuni mengklaim kode akses dengan akunnya.
  final String? authUserId;
  final String fullName;
  final String phone;

  /// Path file KTP di bucket privat `kost-private-docs`.
  final String? ktpPhotoPath;
  final String emergencyContactName;
  final String emergencyContactPhone;

  /// Kode akses format `KST-XXXXXX`.
  final String inviteCode;
  final DateTime checkInDate;
  final DateTime? checkOutDate;

  /// Tanggal jatuh tempo setiap bulan (1–28).
  final int billingDayOfMonth;
  final DurationType durationType;
  final int occupantsCount;
  final int depositAmount;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Data kamar hasil embed PostgREST (`rooms(*)`), opsional.
  final RoomModel? room;

  bool get hasClaimedAccount => authUserId != null && authUserId!.isNotEmpty;
  String get roomNumber => room?.roomNumber ?? '-';

  factory TenantModel.fromJson(Map<String, dynamic> json) {
    final roomJson = JsonParse.relation(json['room'] ?? json['rooms']);
    return TenantModel(
      id: JsonParse.string(json['id']),
      kostId: JsonParse.string(json['kost_id']),
      roomId: JsonParse.stringOrNull(json['room_id']),
      authUserId: JsonParse.stringOrNull(json['auth_user_id']),
      fullName: JsonParse.string(json['full_name']),
      phone: JsonParse.string(json['phone']),
      ktpPhotoPath: JsonParse.stringOrNull(json['ktp_photo_path']),
      emergencyContactName: JsonParse.string(json['emergency_contact_name']),
      emergencyContactPhone: JsonParse.string(json['emergency_contact_phone']),
      inviteCode: JsonParse.string(json['invite_code']),
      checkInDate: JsonParse.date(json['check_in_date']),
      checkOutDate: JsonParse.dateOrNull(json['check_out_date']),
      billingDayOfMonth: JsonParse.integer(json['billing_day_of_month'], 1),
      durationType: DurationType.fromValue(json['duration_type'] as String?),
      occupantsCount: JsonParse.integer(json['occupants_count'], 1),
      depositAmount: JsonParse.integer(json['deposit_amount']),
      isActive: JsonParse.boolean(json['is_active'], true),
      createdAt: JsonParse.timestamp(json['created_at']),
      updatedAt: JsonParse.timestamp(json['updated_at']),
      room: roomJson == null ? null : RoomModel.fromJson(roomJson),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'kost_id': kostId,
        'room_id': roomId,
        'auth_user_id': authUserId,
        'invite_code': inviteCode,
        'check_out_date':
            checkOutDate == null ? null : DateHelper.toDbDate(checkOutDate!),
        'is_active': isActive,
        ...toUpdateJson(),
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
      };

  /// Kolom profil yang aman diubah pemilik setelah check-in.
  ///
  /// Perpindahan kamar, check-in, check-out, kode akses, dan `auth_user_id`
  /// dikelola oleh RPC atomik agar status kamar tetap konsisten.
  Map<String, dynamic> toUpdateJson() => {
        'full_name': fullName.trim(),
        'phone': phone.trim(),
        'ktp_photo_path': ktpPhotoPath,
        'emergency_contact_name': emergencyContactName.trim(),
        'emergency_contact_phone': emergencyContactPhone.trim(),
        'check_in_date': DateHelper.toDbDate(checkInDate),
        'billing_day_of_month': billingDayOfMonth.clamp(1, 28),
        'duration_type': durationType.value,
        'occupants_count': occupantsCount.clamp(1, 2),
        'deposit_amount': depositAmount < 0 ? 0 : depositAmount,
      };

  TenantModel copyWith({
    String? id,
    String? kostId,
    Object? roomId = unset,
    Object? authUserId = unset,
    String? fullName,
    String? phone,
    Object? ktpPhotoPath = unset,
    String? emergencyContactName,
    String? emergencyContactPhone,
    String? inviteCode,
    DateTime? checkInDate,
    Object? checkOutDate = unset,
    int? billingDayOfMonth,
    DurationType? durationType,
    int? occupantsCount,
    int? depositAmount,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
    Object? room = unset,
  }) =>
      TenantModel(
        id: id ?? this.id,
        kostId: kostId ?? this.kostId,
        roomId: identical(roomId, unset) ? this.roomId : roomId as String?,
        authUserId:
            identical(authUserId, unset) ? this.authUserId : authUserId as String?,
        fullName: fullName ?? this.fullName,
        phone: phone ?? this.phone,
        ktpPhotoPath: identical(ktpPhotoPath, unset)
            ? this.ktpPhotoPath
            : ktpPhotoPath as String?,
        emergencyContactName: emergencyContactName ?? this.emergencyContactName,
        emergencyContactPhone:
            emergencyContactPhone ?? this.emergencyContactPhone,
        inviteCode: inviteCode ?? this.inviteCode,
        checkInDate: checkInDate ?? this.checkInDate,
        checkOutDate: identical(checkOutDate, unset)
            ? this.checkOutDate
            : checkOutDate as DateTime?,
        billingDayOfMonth: billingDayOfMonth ?? this.billingDayOfMonth,
        durationType: durationType ?? this.durationType,
        occupantsCount: occupantsCount ?? this.occupantsCount,
        depositAmount: depositAmount ?? this.depositAmount,
        isActive: isActive ?? this.isActive,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        room: identical(room, unset) ? this.room : room as RoomModel?,
      );

  @override
  bool operator ==(Object other) =>
      other is TenantModel && other.id == id && other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(id, updatedAt);
}
