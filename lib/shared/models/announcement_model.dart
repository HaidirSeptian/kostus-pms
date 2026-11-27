import 'json_parse.dart';

/// Representasi tabel `public.announcements`.
class AnnouncementModel {
  const AnnouncementModel({
    required this.id,
    required this.kostId,
    required this.title,
    required this.body,
    this.isPinned = false,
    required this.createdAt,
  });

  final String id;
  final String kostId;
  final String title;
  final String body;
  final bool isPinned;
  final DateTime createdAt;

  factory AnnouncementModel.fromJson(Map<String, dynamic> json) =>
      AnnouncementModel(
        id: JsonParse.string(json['id']),
        kostId: JsonParse.string(json['kost_id']),
        title: JsonParse.string(json['title']),
        body: JsonParse.string(json['body']),
        isPinned: JsonParse.boolean(json['is_pinned']),
        createdAt: JsonParse.timestamp(json['created_at']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        ...toWriteJson(),
        'created_at': createdAt.toUtc().toIso8601String(),
      };

  /// Payload INSERT/UPDATE (tanpa `id` & `created_at`).
  Map<String, dynamic> toWriteJson() => {
        'kost_id': kostId,
        'title': title.trim(),
        'body': body.trim(),
        'is_pinned': isPinned,
      };

  AnnouncementModel copyWith({
    String? id,
    String? kostId,
    String? title,
    String? body,
    bool? isPinned,
    DateTime? createdAt,
  }) =>
      AnnouncementModel(
        id: id ?? this.id,
        kostId: kostId ?? this.kostId,
        title: title ?? this.title,
        body: body ?? this.body,
        isPinned: isPinned ?? this.isPinned,
        createdAt: createdAt ?? this.createdAt,
      );

  @override
  bool operator ==(Object other) =>
      other is AnnouncementModel &&
      other.id == id &&
      other.title == title &&
      other.body == body &&
      other.isPinned == isPinned;

  @override
  int get hashCode => Object.hash(id, title, body, isPinned);
}
