class Product {
  final int id;
  final String name;
  final String image;
  final double price;
  final String brand;
  final String deliveryTime;
  final String? expirationDate;
  final int popularity;
  final String supplierName;
  final String? supplierProfilePicture;
  final int supplier; // <-- Add this field
  final String? supplierGeolocation;
  final int? quantity;
  final int? totalRemaining;
  final int? totalSold;
  final double? totalProfit;
  final int? totalExpired;
  final int? totalOutOfStock;
  final int? totalBought;
  final double? addedAmount;
  final double? extraPrice;

  Product({
    required this.id,
    required this.name,
    required this.image,
    required this.price,
    required this.brand,
    required this.deliveryTime,
    required this.expirationDate,
    required this.popularity,
    required this.supplierName,
    this.supplierProfilePicture,
    required this.supplier, // <-- Add this
    this.supplierGeolocation,
    this.quantity,
    this.totalRemaining,
    this.totalSold,
    this.totalProfit,
    this.totalExpired,
    this.totalOutOfStock,
    this.totalBought,
    this.addedAmount,
    this.extraPrice,
  });

  factory Product.fromJson(Map<String, dynamic> json) {
    return Product(
      id: json['id'],
      name: json['name'],
      image: json['image'],
      price: double.tryParse(json['price'].toString()) ?? 0.0,
      brand: json['brand'],
      deliveryTime: json['delivery_time'],
      expirationDate: json['expiration_date'],
      popularity: json['popularity'],
      supplierName: json['supplier_name'] ?? 'unknown',
      supplierProfilePicture: json['supplier_profile_picture'],
      supplier: json['supplier'], // <-- Add this
      supplierGeolocation: json['supplier_geolocation'],
      quantity:
          json['quantity'] != null
              ? (int.tryParse(json['quantity'].toString()) ?? null)
              : null,
      totalRemaining:
          json['total_remaining'] != null
              ? (int.tryParse(json['total_remaining'].toString()) ?? 0)
              : 0,
      totalSold:
          json['total_sold'] != null
              ? (int.tryParse(json['total_sold'].toString()) ?? 0)
              : 0,
      totalProfit:
          json['total_profit'] != null
              ? double.tryParse(json['total_profit'].toString()) ?? 0.0
              : 0.0,
      totalExpired:
          json['total_expired'] != null
              ? (int.tryParse(json['total_expired'].toString()) ?? 0)
              : 0,
      totalOutOfStock:
          json['total_out_of_stock'] != null
              ? (int.tryParse(json['total_out_of_stock'].toString()) ?? 0)
              : 0,
      totalBought:
          json['total_bought'] != null
              ? (int.tryParse(json['total_bought'].toString()) ?? 0)
              : 0,
        addedAmount: json['added_amount'] != null
          ? double.tryParse(json['added_amount'].toString()) ?? 0.0
          : null,
        extraPrice: json['extra_price'] != null
          ? double.tryParse(json['extra_price'].toString()) ?? 0.0
          : null,
    );
  }
}
