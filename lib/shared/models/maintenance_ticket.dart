import '../../core/constants/app_enums.dart';
import 'json_parse.dart';

/// Representasi tabel `public.maintenance_tickets` (keluhan & perbaikan).
class MaintenanceTicket {
  const MaintenanceTicket({
    required this.id,
    required this.kostId,
    required this.tenantId,
    this.roomId,
    required this.title,
    required this.description,
    this.photoPath,
    this.priority = TicketPriority.medium,
    this.status = TicketStatus.pending,
    this.ownerNote = '',
    required this.createdAt,
    required this.updatedAt,
    this.tenantName,
    this.tenantPhone,
    this.roomNumber,
  });

  final String id;
  final String kostId;
  final String tenantId;
  final String? roomId;
  final String title;
  final String description;

  /// Path foto kerusakan di bucket privat `kost-private-docs`.
  final String? photoPath;
  final TicketPriority priority;
  final TicketStatus status;
  final String ownerNote;
  final DateTime createdAt;
  final DateTime updatedAt;

  // Data relasi hasil embed PostgREST.
  final String? tenantName;
  final String? tenantPhone;
  final String? roomNumber;

  bool get hasPhoto => photoPath != null && photoPath!.isNotEmpty;
  bool get isResolved => status == TicketStatus.resolved;

  factory MaintenanceTicket.fromJson(Map<String, dynamic> json) {
    final tenant = JsonParse.relation(json['tenant'] ?? json['tenants']);
    final room = JsonParse.relation(json['room'] ?? json['rooms']);
    return MaintenanceTicket(
      id: JsonParse.string(json['id']),
      kostId: JsonParse.string(json['kost_id']),
      tenantId: JsonParse.string(json['tenant_id']),
      roomId: JsonParse.stringOrNull(json['room_id']),
      title: JsonParse.string(json['title']),
      description: JsonParse.string(json['description']),
      photoPath: JsonParse.stringOrNull(json['photo_path']),
      priority: TicketPriority.fromValue(json['priority'] as String?),
      status: TicketStatus.fromValue(json['status'] as String?),
      ownerNote: JsonParse.string(json['owner_note']),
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
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
      };

  /// Payload INSERT/UPDATE (tanpa `id` & timestamp).
  Map<String, dynamic> toWriteJson() => {
        'kost_id': kostId,
        'tenant_id': tenantId,
        'room_id': roomId,
        'title': title.trim(),
        'description': description.trim(),
        'photo_path': photoPath,
        'priority': priority.value,
        'status': status.value,
        'owner_note': ownerNote.trim(),
      };

  MaintenanceTicket copyWith({
    String? id,
    String? kostId,
    String? tenantId,
    Object? roomId = unset,
    String? title,
    String? description,
    Object? photoPath = unset,
    TicketPriority? priority,
    TicketStatus? status,
    String? ownerNote,
    DateTime? createdAt,
    DateTime? updatedAt,
    Object? tenantName = unset,
    Object? tenantPhone = unset,
    Object? roomNumber = unset,
  }) =>
      MaintenanceTicket(
        id: id ?? this.id,
        kostId: kostId ?? this.kostId,
        tenantId: tenantId ?? this.tenantId,
        roomId: identical(roomId, unset) ? this.roomId : roomId as String?,
        title: title ?? this.title,
        description: description ?? this.description,
        photoPath: identical(photoPath, unset) ? this.photoPath : photoPath as String?,
        priority: priority ?? this.priority,
        status: status ?? this.status,
        ownerNote: ownerNote ?? this.ownerNote,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        tenantName:
            identical(tenantName, unset) ? this.tenantName : tenantName as String?,
        tenantPhone:
            identical(tenantPhone, unset) ? this.tenantPhone : tenantPhone as String?,
        roomNumber:
            identical(roomNumber, unset) ? this.roomNumber : roomNumber as String?,
      );

  @override
  bool operator ==(Object other) =>
      other is MaintenanceTicket && other.id == id && other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(id, updatedAt);
}
