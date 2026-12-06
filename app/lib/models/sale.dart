double parseMoney(Object? value) {
  if (value is num) {
    return value.toDouble();
  }
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

int parseQuantity(Object? value) {
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse(value?.toString() ?? '') ?? 1;
}

class Sale {
  const Sale({
    required this.id,
    required this.itemName,
    required this.quantity,
    required this.price,
    required this.loggedBy,
    required this.createdAt,
    this.rawTranscript,
  });

  final String id;
  final String itemName;
  final int quantity;
  final double price;
  final String loggedBy;
  final String? rawTranscript;
  final DateTime createdAt;

  bool get isToday {
    final now = DateTime.now();
    return createdAt.year == now.year &&
        createdAt.month == now.month &&
        createdAt.day == now.day;
  }

  factory Sale.fromMap(Map<String, dynamic> map) {
    final rawCreatedAt = map['created_at']?.toString();
    final parsedCreatedAt = rawCreatedAt == null
        ? null
        : DateTime.tryParse(rawCreatedAt);

    return Sale(
      id: map['id']?.toString() ?? '',
      itemName: map['item_name']?.toString() ?? 'Unknown item',
      quantity: parseQuantity(map['quantity']),
      price: parseMoney(map['price']),
      loggedBy: map['logged_by']?.toString() ?? 'Shop',
      rawTranscript: map['raw_transcript']?.toString(),
      createdAt: (parsedCreatedAt ?? DateTime.now()).toLocal(),
    );
  }
}
