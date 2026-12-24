/// One row from GET /data/items. The API never sends cost prices.
class Item {
  final String itemId;
  final String code;
  final String name;
  final String? barcode;
  final String? unit;

  /// Null when the person does not have stock_lookup. Can be negative.
  final num? stock;

  /// Null when the person does not have price_lookup.
  final num? mrp;
  final num? price;

  const Item({
    required this.itemId,
    required this.code,
    required this.name,
    this.barcode,
    this.unit,
    this.stock,
    this.mrp,
    this.price,
  });

  factory Item.fromJson(Map<String, dynamic> json) => Item(
    itemId: json['itemId']?.toString() ?? '',
    code: json['code']?.toString() ?? '',
    name: json['name']?.toString() ?? '',
    barcode: json['barcode']?.toString(),
    unit: json['unit']?.toString(),
    stock: json['stock'] as num?,
    mrp: json['mrp'] as num?,
    price: json['price'] as num?,
  );
}

/// Shows the quantity as sent; only drops a trailing ".0".
String formatQuantity(num value) {
  final text = value.toString();
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
}

/// 484 -> "484", 432.5 -> "432.50". Never rounds.
String formatMoney(num value) {
  final text = formatQuantity(value);
  final dot = text.indexOf('.');
  return dot != -1 && text.length - dot == 2 ? '${text}0' : text;
}
