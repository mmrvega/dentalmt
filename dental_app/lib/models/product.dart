class Product {
  final int id;
  final String name;
  final String image;
  final double price;
  final String brand;
  final String deliveryTime;
  final int popularity;
  final String supplierName;
  final String? supplierProfilePicture;
  final int supplier; // <-- Add this field

  Product({
    required this.id,
    required this.name,
    required this.image,
    required this.price,
    required this.brand,
    required this.deliveryTime,
    required this.popularity,
    required this.supplierName,
    this.supplierProfilePicture,
    required this.supplier, // <-- Add this
  });

  factory Product.fromJson(Map<String, dynamic> json) {
    return Product(
      id: json['id'],
      name: json['name'],
      image: json['image'],
      price: double.tryParse(json['price'].toString()) ?? 0.0,
      brand: json['brand'],
      deliveryTime: json['delivery_time'],
      popularity: json['popularity'],
      supplierName: json['supplier_name'] ?? 'unknown',
      supplierProfilePicture: json['supplier_profile_picture'],
      supplier: json['supplier'], // <-- Add this
    );
  }
}
