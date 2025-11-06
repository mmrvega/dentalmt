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
  final int? quantity;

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
    this.quantity,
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
      quantity:
          json['quantity'] != null
              ? (int.tryParse(json['quantity'].toString()) ?? null)
              : null,
    );
  }
}
