import '../../core/constants/app_enums.dart';
import '../../core/utils/date_helper.dart';
import 'json_parse.dart';

/// Representasi tabel `public.expenses` (pembukuan operasional pemilik).
class ExpenseModel {
  const ExpenseModel({
    required this.id,
    required this.kostId,
    this.category = ExpenseCategory.other,
    required this.title,
    required this.amount,
    required this.expenseDate,
    this.receiptPath,
    this.notes = '',
    required this.createdAt,
  });

  final String id;
  final String kostId;
  final ExpenseCategory category;
  final String title;

  /// Nominal pengeluaran (wajib > 0 sesuai CHECK constraint).
  final int amount;
  final DateTime expenseDate;

  /// Path foto nota di bucket privat `kost-private-docs`.
  final String? receiptPath;
  final String notes;
  final DateTime createdAt;

  bool get hasReceipt => receiptPath != null && receiptPath!.isNotEmpty;

  factory ExpenseModel.fromJson(Map<String, dynamic> json) => ExpenseModel(
        id: JsonParse.string(json['id']),
        kostId: JsonParse.string(json['kost_id']),
        category: ExpenseCategory.fromValue(json['category'] as String?),
        title: JsonParse.string(json['title']),
        amount: JsonParse.integer(json['amount']),
        expenseDate: JsonParse.date(json['expense_date']),
        receiptPath: JsonParse.stringOrNull(json['receipt_path']),
        notes: JsonParse.string(json['notes']),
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
        'category': category.value,
        'title': title.trim(),
        'amount': amount,
        'expense_date': DateHelper.toDbDate(expenseDate),
        'receipt_path': receiptPath,
        'notes': notes.trim(),
      };

  ExpenseModel copyWith({
    String? id,
    String? kostId,
    ExpenseCategory? category,
    String? title,
    int? amount,
    DateTime? expenseDate,
    Object? receiptPath = unset,
    String? notes,
    DateTime? createdAt,
  }) =>
      ExpenseModel(
        id: id ?? this.id,
        kostId: kostId ?? this.kostId,
        category: category ?? this.category,
        title: title ?? this.title,
        amount: amount ?? this.amount,
        expenseDate: expenseDate ?? this.expenseDate,
        receiptPath:
            identical(receiptPath, unset) ? this.receiptPath : receiptPath as String?,
        notes: notes ?? this.notes,
        createdAt: createdAt ?? this.createdAt,
      );

  @override
  bool operator ==(Object other) =>
      other is ExpenseModel &&
      other.id == id &&
      other.amount == amount &&
      other.title == title &&
      other.expenseDate == expenseDate;

  @override
  int get hashCode => Object.hash(id, amount, title, expenseDate);
}
