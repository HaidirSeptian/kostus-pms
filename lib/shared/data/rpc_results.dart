import '../models/json_parse.dart';

/// Hasil RPC `check_in_tenant`.
class CheckInResult {
  const CheckInResult({
    required this.tenantId,
    required this.inviteCode,
    required this.roomNumber,
  });

  final String tenantId;

  /// Kode akses unik format `KST-XXXXXX` untuk dibagikan ke penghuni.
  final String inviteCode;
  final String roomNumber;

  factory CheckInResult.fromJson(Map<String, dynamic> json) => CheckInResult(
        tenantId: JsonParse.string(json['tenant_id']),
        inviteCode: JsonParse.string(json['invite_code']),
        roomNumber: JsonParse.string(json['room_number']),
      );
}

/// Hasil RPC `claim_tenant_invite_code`.
class ClaimInviteResult {
  const ClaimInviteResult({
    required this.tenantId,
    required this.kostId,
    this.roomId,
    required this.fullName,
  });

  final String tenantId;
  final String kostId;
  final String? roomId;
  final String fullName;

  factory ClaimInviteResult.fromJson(Map<String, dynamic> json) =>
      ClaimInviteResult(
        tenantId: JsonParse.string(json['tenant_id']),
        kostId: JsonParse.string(json['kost_id']),
        roomId: JsonParse.stringOrNull(json['room_id']),
        fullName: JsonParse.string(json['full_name']),
      );
}
