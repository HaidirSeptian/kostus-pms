import '../../core/constants/app_enums.dart';
import 'json_parse.dart';

/// Representasi tabel `public.user_profiles`.
class UserProfile {
  const UserProfile({
    required this.id,
    required this.role,
    required this.fullName,
    required this.phone,
    this.avatarUrl,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final UserRole role;
  final String fullName;
  final String phone;
  final String? avatarUrl;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isOwner => role == UserRole.owner;
  bool get isTenant => role == UserRole.tenant;

  /// Inisial nama untuk avatar (maks. 2 huruf).
  String get initials {
    final parts = fullName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '?';
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        id: JsonParse.string(json['id']),
        role: UserRole.fromValue(json['role'] as String?),
        fullName: JsonParse.string(json['full_name']),
        phone: JsonParse.string(json['phone']),
        avatarUrl: JsonParse.stringOrNull(json['avatar_url']),
        createdAt: JsonParse.timestamp(json['created_at']),
        updatedAt: JsonParse.timestamp(json['updated_at']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'role': role.value,
        'full_name': fullName,
        'phone': phone,
        'avatar_url': avatarUrl,
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
      };

  /// Kolom yang boleh diubah sendiri oleh pengguna (RLS: update own profile).
  /// `role` sengaja tidak disertakan agar tidak bisa diubah dari klien.
  Map<String, dynamic> toUpdateJson() => {
        'full_name': fullName.trim(),
        'phone': phone.trim(),
        'avatar_url': avatarUrl,
      };

  UserProfile copyWith({
    String? id,
    UserRole? role,
    String? fullName,
    String? phone,
    Object? avatarUrl = unset,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) =>
      UserProfile(
        id: id ?? this.id,
        role: role ?? this.role,
        fullName: fullName ?? this.fullName,
        phone: phone ?? this.phone,
        avatarUrl: identical(avatarUrl, unset) ? this.avatarUrl : avatarUrl as String?,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  @override
  bool operator ==(Object other) =>
      other is UserProfile && other.id == id && other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(id, updatedAt);
}
