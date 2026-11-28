import 'json_parse.dart';

/// Representasi tabel `public.kost_profiles` — seluruh pengaturan milik
/// Pemilik Kost (profil, rekening/QRIS, tata tertib, denda & biaya default).
class KostProfile {
  const KostProfile({
    required this.id,
    required this.ownerUserId,
    required this.name,
    this.address = '',
    this.ownerName = '',
    this.whatsappNumber = '',
    this.logoUrl,
    this.bankName = '',
    this.bankAccountNumber = '',
    this.bankAccountHolder = '',
    this.qrisImageUrl,
    this.rules = const [],
    this.lateFeePerDay = 0,
    this.defaultElectricityFee = 0,
    this.defaultWaterFee = 0,
    this.defaultWifiFee = 0,
    this.needsLegacyKosKuRename = false,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Normalisasi nama kost: mengubah teks lama `KosKu` menjadi `KostUs`.
  static String normalizeKostName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'KostUs';
    if (trimmed.toLowerCase() == 'kosku') return 'KostUs';
    return trimmed;
  }

  final String id;
  final String ownerUserId;
  final String name;
  final String address;
  final String ownerName;
  final String whatsappNumber;
  final String? logoUrl;
  final String bankName;
  final String bankAccountNumber;
  final String bankAccountHolder;
  final String? qrisImageUrl;

  /// Tata tertib kost (`rules_json`).
  final List<String> rules;
  final int lateFeePerDay;
  final int defaultElectricityFee;
  final int defaultWaterFee;
  final int defaultWifiFee;

  /// Bernilai `true` jika nilai mentah di database masih tertulis `KosKu`
  /// sehingga dapat diperbarui otomatis ke `KostUs`.
  final bool needsLegacyKosKuRename;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get hasBankInfo =>
      bankName.trim().isNotEmpty && bankAccountNumber.trim().isNotEmpty;

  bool get hasQris => qrisImageUrl != null && qrisImageUrl!.isNotEmpty;

  factory KostProfile.fromJson(Map<String, dynamic> json) {
    final rawName = JsonParse.string(json['name']);
    return KostProfile(
      id: JsonParse.string(json['id']),
      ownerUserId: JsonParse.string(json['owner_user_id']),
      name: normalizeKostName(rawName),
      address: JsonParse.string(json['address']),
      ownerName: JsonParse.string(json['owner_name']),
      whatsappNumber: JsonParse.string(json['whatsapp_number']),
      logoUrl: JsonParse.stringOrNull(json['logo_url']),
      bankName: JsonParse.string(json['bank_name']),
      bankAccountNumber: JsonParse.string(json['bank_account_number']),
      bankAccountHolder: JsonParse.string(json['bank_account_holder']),
      qrisImageUrl: JsonParse.stringOrNull(json['qris_image_url']),
      rules: JsonParse.stringList(json['rules_json']),
      lateFeePerDay: JsonParse.integer(json['late_fee_per_day']),
      defaultElectricityFee:
          JsonParse.integer(json['default_electricity_fee']),
      defaultWaterFee: JsonParse.integer(json['default_water_fee']),
      defaultWifiFee: JsonParse.integer(json['default_wifi_fee']),
      needsLegacyKosKuRename: rawName.trim().toLowerCase() == 'kosku',
      createdAt: JsonParse.timestamp(json['created_at']),
      updatedAt: JsonParse.timestamp(json['updated_at']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        ...toWriteJson(),
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
      };

  /// Payload INSERT/UPDATE (tanpa `id` & timestamp yang dikelola database).
  Map<String, dynamic> toWriteJson() => {
        'owner_user_id': ownerUserId,
        'name': name.trim(),
        'address': address.trim(),
        'owner_name': ownerName.trim(),
        'whatsapp_number': whatsappNumber.trim(),
        'logo_url': logoUrl,
        'bank_name': bankName.trim(),
        'bank_account_number': bankAccountNumber.trim(),
        'bank_account_holder': bankAccountHolder.trim(),
        'qris_image_url': qrisImageUrl,
        'rules_json': rules,
        'late_fee_per_day': lateFeePerDay,
        'default_electricity_fee': defaultElectricityFee,
        'default_water_fee': defaultWaterFee,
        'default_wifi_fee': defaultWifiFee,
      };

  KostProfile copyWith({
    String? id,
    String? ownerUserId,
    String? name,
    String? address,
    String? ownerName,
    String? whatsappNumber,
    Object? logoUrl = unset,
    String? bankName,
    String? bankAccountNumber,
    String? bankAccountHolder,
    Object? qrisImageUrl = unset,
    List<String>? rules,
    int? lateFeePerDay,
    int? defaultElectricityFee,
    int? defaultWaterFee,
    int? defaultWifiFee,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) =>
      KostProfile(
        id: id ?? this.id,
        ownerUserId: ownerUserId ?? this.ownerUserId,
        name: name ?? this.name,
        address: address ?? this.address,
        ownerName: ownerName ?? this.ownerName,
        whatsappNumber: whatsappNumber ?? this.whatsappNumber,
        logoUrl: identical(logoUrl, unset) ? this.logoUrl : logoUrl as String?,
        bankName: bankName ?? this.bankName,
        bankAccountNumber: bankAccountNumber ?? this.bankAccountNumber,
        bankAccountHolder: bankAccountHolder ?? this.bankAccountHolder,
        qrisImageUrl: identical(qrisImageUrl, unset)
            ? this.qrisImageUrl
            : qrisImageUrl as String?,
        rules: rules ?? this.rules,
        lateFeePerDay: lateFeePerDay ?? this.lateFeePerDay,
        defaultElectricityFee: defaultElectricityFee ?? this.defaultElectricityFee,
        defaultWaterFee: defaultWaterFee ?? this.defaultWaterFee,
        defaultWifiFee: defaultWifiFee ?? this.defaultWifiFee,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  @override
  bool operator ==(Object other) =>
      other is KostProfile && other.id == id && other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(id, updatedAt);
}
