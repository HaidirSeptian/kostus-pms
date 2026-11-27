import '../../core/constants/app_enums.dart';
import 'json_parse.dart';

/// Representasi tabel `public.rooms`.
class RoomModel {
  const RoomModel({
    required this.id,
    required this.kostId,
    required this.roomNumber,
    this.floor = 'Lantai 1',
    this.typeName = 'Standar',
    this.sizeSqm = 9.0,
    this.facilities = const [],
    this.priceMonthly = 0,
    this.price6Months = 0,
    this.priceYearly = 0,
    this.allowTwoPeople = false,
    this.extraPersonFee = 0,
    this.status = RoomStatus.available,
    this.photoUrls = const [],
    this.notes = '',
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String kostId;
  final String roomNumber;
  final String floor;
  final String typeName;
  final double sizeSqm;
  final List<String> facilities;
  final int priceMonthly;
  final int price6Months;
  final int priceYearly;
  final bool allowTwoPeople;
  final int extraPersonFee;
  final RoomStatus status;
  final List<String> photoUrls;
  final String notes;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isAvailable => status == RoomStatus.available;
  bool get isOccupied => status == RoomStatus.occupied;
  String? get coverPhotoUrl => photoUrls.isEmpty ? null : photoUrls.first;

  /// Harga sewa per periode sesuai logika RPC `generate_monthly_invoices`
  /// (fallback ke kelipatan harga bulanan jika harga paket belum diisi).
  int priceFor(DurationType duration, {int occupants = 1}) {
    final base = switch (duration) {
      DurationType.monthly => priceMonthly,
      DurationType.semester => price6Months > 0 ? price6Months : priceMonthly * 6,
      DurationType.yearly => priceYearly > 0 ? priceYearly : priceMonthly * 12,
    };
    return occupants >= 2 ? base + extraPersonFee : base;
  }

  factory RoomModel.fromJson(Map<String, dynamic> json) => RoomModel(
        id: JsonParse.string(json['id']),
        kostId: JsonParse.string(json['kost_id']),
        roomNumber: JsonParse.string(json['room_number']),
        floor: JsonParse.string(json['floor'], 'Lantai 1'),
        typeName: JsonParse.string(json['type_name'], 'Standar'),
        sizeSqm: JsonParse.decimal(json['size_sqm'], 9.0),
        facilities: JsonParse.stringList(json['facilities_json']),
        priceMonthly: JsonParse.integer(json['price_monthly']),
        price6Months: JsonParse.integer(json['price_6months']),
        priceYearly: JsonParse.integer(json['price_yearly']),
        allowTwoPeople: JsonParse.boolean(json['allow_two_people']),
        extraPersonFee: JsonParse.integer(json['extra_person_fee']),
        status: RoomStatus.fromValue(json['status'] as String?),
        photoUrls: JsonParse.stringList(json['photo_urls_json']),
        notes: JsonParse.string(json['notes']),
        createdAt: JsonParse.timestamp(json['created_at']),
        updatedAt: JsonParse.timestamp(json['updated_at']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        ...toWriteJson(),
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
      };

  /// Payload INSERT/UPDATE (tanpa `id` & timestamp yang dikelola database).
  Map<String, dynamic> toWriteJson() => {
        'kost_id': kostId,
        'room_number': roomNumber.trim(),
        'floor': floor.trim(),
        'type_name': typeName.trim(),
        // NUMERIC(5,2): bulatkan 2 desimal.
        'size_sqm': double.parse(sizeSqm.toStringAsFixed(2)),
        'facilities_json': facilities,
        'price_monthly': priceMonthly,
        'price_6months': price6Months,
        'price_yearly': priceYearly,
        'allow_two_people': allowTwoPeople,
        'extra_person_fee': allowTwoPeople ? extraPersonFee : 0,
        'status': status.value,
        'photo_urls_json': photoUrls,
        'notes': notes.trim(),
      };

  RoomModel copyWith({
    String? id,
    String? kostId,
    String? roomNumber,
    String? floor,
    String? typeName,
    double? sizeSqm,
    List<String>? facilities,
    int? priceMonthly,
    int? price6Months,
    int? priceYearly,
    bool? allowTwoPeople,
    int? extraPersonFee,
    RoomStatus? status,
    List<String>? photoUrls,
    String? notes,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) =>
      RoomModel(
        id: id ?? this.id,
        kostId: kostId ?? this.kostId,
        roomNumber: roomNumber ?? this.roomNumber,
        floor: floor ?? this.floor,
        typeName: typeName ?? this.typeName,
        sizeSqm: sizeSqm ?? this.sizeSqm,
        facilities: facilities ?? this.facilities,
        priceMonthly: priceMonthly ?? this.priceMonthly,
        price6Months: price6Months ?? this.price6Months,
        priceYearly: priceYearly ?? this.priceYearly,
        allowTwoPeople: allowTwoPeople ?? this.allowTwoPeople,
        extraPersonFee: extraPersonFee ?? this.extraPersonFee,
        status: status ?? this.status,
        photoUrls: photoUrls ?? this.photoUrls,
        notes: notes ?? this.notes,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  @override
  bool operator ==(Object other) =>
      other is RoomModel && other.id == id && other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(id, updatedAt);
}
