/// A single product sale: what it cost us, what it sold for, and when.
class SaleRecord {
  const SaleRecord({
    this.id,
    required this.productName,
    required this.quantity,
    required this.unitCost,
    required this.unitPrice,
    required this.soldAt,
    this.note,
  });

  final int? id;
  final String productName;
  final int quantity;

  /// Cost of one unit (what we paid).
  final double unitCost;

  /// Price one unit sold for (what the customer paid).
  final double unitPrice;

  final DateTime soldAt;
  final String? note;

  double get totalCost => unitCost * quantity;
  double get revenue => unitPrice * quantity;
  double get profit => revenue - totalCost;

  /// Profit as a percentage of cost. Returns null when cost is zero.
  double? get margin => totalCost == 0 ? null : profit / totalCost * 100;

  SaleRecord copyWith({
    int? id,
    String? productName,
    int? quantity,
    double? unitCost,
    double? unitPrice,
    DateTime? soldAt,
    String? note,
  }) {
    return SaleRecord(
      id: id ?? this.id,
      productName: productName ?? this.productName,
      quantity: quantity ?? this.quantity,
      unitCost: unitCost ?? this.unitCost,
      unitPrice: unitPrice ?? this.unitPrice,
      soldAt: soldAt ?? this.soldAt,
      note: note ?? this.note,
    );
  }

  factory SaleRecord.fromMap(Map<String, Object?> map) {
    return SaleRecord(
      id: map['id'] as int?,
      productName: map['product_name'] as String,
      quantity: map['quantity'] as int,
      unitCost: (map['unit_cost'] as num).toDouble(),
      unitPrice: (map['unit_price'] as num).toDouble(),
      soldAt: DateTime.fromMillisecondsSinceEpoch(map['sold_at'] as int),
      note: map['note'] as String?,
    );
  }

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'product_name': productName,
      'quantity': quantity,
      'unit_cost': unitCost,
      'unit_price': unitPrice,
      'sold_at': soldAt.millisecondsSinceEpoch,
      'note': note,
    };
  }
}
