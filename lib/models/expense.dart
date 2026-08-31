/// An out-of-pocket expense that reduces profit.
class Expense {
  const Expense({
    this.id,
    required this.title,
    required this.amount,
    required this.spentAt,
    this.note,
  });

  final int? id;
  final String title;

  /// Total amount spent (positive, deducted from profit).
  final double amount;

  final DateTime spentAt;
  final String? note;

  Expense copyWith({
    int? id,
    String? title,
    double? amount,
    DateTime? spentAt,
    String? note,
  }) {
    return Expense(
      id: id ?? this.id,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      spentAt: spentAt ?? this.spentAt,
      note: note ?? this.note,
    );
  }

  factory Expense.fromMap(Map<String, Object?> map) {
    return Expense(
      id: map['id'] as int?,
      title: map['title'] as String,
      amount: (map['amount'] as num).toDouble(),
      spentAt: DateTime.fromMillisecondsSinceEpoch(map['spent_at'] as int),
      note: map['note'] as String?,
    );
  }

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'title': title,
      'amount': amount,
      'spent_at': spentAt.millisecondsSinceEpoch,
      'note': note,
    };
  }
}
