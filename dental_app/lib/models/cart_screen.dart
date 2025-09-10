import 'package:dental_app/models/home_screen.dart';
import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';
import 'product.dart';
import 'payment_screen.dart'; // Add this import

//compelete this page continue by adding prodcut images
class CartItemModel {
  final int id;
  final int quantity;
  final int buyer;
  final int product;
  final String? productImage;
  final String? productName;
  final double price;
  final String? supplierName;
  final String? supplierProfilePicture;

  CartItemModel({
    required this.id,
    required this.quantity,
    required this.buyer,
    required this.product,
    this.productImage,
    this.productName,
    required this.price,
    this.supplierName,
    this.supplierProfilePicture,
  });

  factory CartItemModel.fromJson(Map<String, dynamic> json) {
    return CartItemModel(
      id: json['id'],
      quantity: json['quantity'],
      buyer: json['buyer'],
      product: json['product'],
      productImage: json['product_image'],
      productName: json['product_name'],
      price: double.tryParse(json['price'].toString()) ?? 0.0,
      supplierName: json['supplier_name'],
      supplierProfilePicture: json['supplier_profile_picture'],
    );
  }
}

class CartScreen extends StatefulWidget {
  @override
  _CartScreenState createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  List<CartItemModel> cartItems = [];
  bool isLoading = true;
  String? errorMsg;
  double totalCartPrice = 0.0;
  String? supplierName;
  String? supplierProfilePicture;

  final ApiService apiService = ApiService();

  @override
  void initState() {
    super.initState();
    fetchCart();
  }

  Future<String> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('token') ?? '';
  }

  Future<void> fetchCart() async {
    try {
      final token = await _getToken();
      final baseUrl = apiService.baseUrl;
      final response = await http.get(
        Uri.parse('${baseUrl}cart/'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);

        // Fetch all products info from /products/
        final productsResp = await http.get(
          Uri.parse('${baseUrl}products/'),
          headers: {'Authorization': 'Bearer $token'},
        );
        Map<int, dynamic> productsMap = {};
        if (productsResp.statusCode == 200) {
          final List<dynamic> productsList = json.decode(productsResp.body);
          for (var p in productsList) {
            productsMap[p['id']] = p;
          }
        }

        // Combine items with the same product id
        final Map<int, CartItemModel> combined = {};
        for (var e in data) {
          final item = CartItemModel.fromJson(e);
          final prod = productsMap[item.product];
          final productName =
              prod != null ? prod['name'] as String? : item.productName;
          final productImage =
              prod != null ? prod['image'] as String? : item.productImage;
          if (combined.containsKey(item.product)) {
            final existing = combined[item.product]!;
            combined[item.product] = CartItemModel(
              id: existing.id, // keep the first id
              quantity: existing.quantity + item.quantity,
              buyer: existing.buyer,
              product: existing.product,
              productImage:
                  productImage ?? existing.productImage ?? item.productImage,
              productName:
                  productName ?? existing.productName ?? item.productName,
              price: existing.price + item.price,
              supplierName: existing.supplierName ?? item.supplierName,
              supplierProfilePicture:
                  existing.supplierProfilePicture ??
                  item.supplierProfilePicture,
            );
          } else {
            combined[item.product] = CartItemModel(
              id: item.id,
              quantity: item.quantity,
              buyer: item.buyer,
              product: item.product,
              productImage: productImage ?? item.productImage,
              productName: productName ?? item.productName,
              price: item.price,
              supplierName: item.supplierName,
              supplierProfilePicture: item.supplierProfilePicture,
            );
          }
        }
        final items = combined.values.toList();

        double total = 0.0;
        String? supplier;
        String? supplierPic;
        if (items.isNotEmpty) {
          supplier = items[0].supplierName;
          supplierPic = items[0].supplierProfilePicture;
        }
        for (var item in items) {
          total += item.price;
        }
        setState(() {
          cartItems = items;
          totalCartPrice = total;
          supplierName = supplier;
          supplierProfilePicture = supplierPic;
        });
      } else {
        setState(() {
          errorMsg = 'Failed to load cart';
        });
      }
    } catch (e) {
      setState(() {
        errorMsg = 'Error: $e';
      });
    } finally {
      setState(() {
        isLoading = false;
      });
    }
  }

  Future<void> updateQuantity(CartItemModel item, int newQuantity) async {
    if (newQuantity < 1) {
      // Remove one cart item with this product id
      setState(() => isLoading = true);
      final token = await _getToken();
      final baseUrl = apiService.baseUrl;
      // Find all cart items with this product id
      final response = await http.get(
        Uri.parse('${baseUrl}cart/'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        final toDelete = data.firstWhere(
          (e) => e['product'] == item.product,
          orElse: () => null,
        );
        if (toDelete != null) {
          final deleteResp = await http.delete(
            Uri.parse('${baseUrl}cart/${toDelete['id']}/'),
            headers: {'Authorization': 'Bearer $token'},
          );
          // Ignore deleteResp status, just refresh
        }
      }
      await fetchCart();
      return;
    }
    setState(() => isLoading = true);
    final token = await _getToken();
    final baseUrl = apiService.baseUrl;
    // If increasing quantity, add a new cart item via POST
    if (newQuantity > item.quantity) {
      // Get buyerId from item
      final buyerId = item.buyer;
      final response = await http.post(
        Uri.parse('${baseUrl}cart/'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'buyer': buyerId,
          'product': item.product,
          'quantity': 1,
        }),
      );
      if (response.statusCode == 201 || response.statusCode == 200) {
        await fetchCart();
      } else {
        setState(() => isLoading = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to add quantity')));
      }
    } else {
      // If decreasing, remove one cart item with this product id
      final response = await http.get(
        Uri.parse('${baseUrl}cart/'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        final toDelete = data.firstWhere(
          (e) => e['product'] == item.product,
          orElse: () => null,
        );
        if (toDelete != null) {
          final deleteResp = await http.delete(
            Uri.parse('${baseUrl}cart/${toDelete['id']}/'),
            headers: {'Authorization': 'Bearer $token'},
          );
          // Ignore deleteResp status, just refresh
        }
      }
      await fetchCart();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return Scaffold(
        appBar: AppBar(title: Text('Cart')),
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (errorMsg != null) {
      return Scaffold(
        appBar: AppBar(title: Text('Cart')),
        body: Center(child: Text(errorMsg!)),
      );
    }

    // If cart is empty after loading, pop the screen
    if (cartItems.isEmpty) {
      // Use a post-frame callback to pop the navigator safely after the build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => HomeScreen()),
          );
        } else {
          ();
        }
      });
      // Return a placeholder widget, like an empty container or a message.
      return Scaffold(appBar: AppBar(title: Text('Cart')), body: Container());
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Cart'),
        actions: [
          if (supplierProfilePicture != null)
            Padding(
              padding: const EdgeInsets.only(right: 8.0),
              child: CircleAvatar(
                backgroundImage: NetworkImage(supplierProfilePicture!),
                radius: 18,
                onBackgroundImageError: (_, __) {},
              ),
            ),
          if (supplierName != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 16.0),
                child: Text(
                  supplierName!,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              itemCount: cartItems.length,
              itemBuilder: (context, index) {
                final item = cartItems[index];
                return Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: Row(
                      children: [
                        // Product image
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child:
                              item.productImage != null
                                  ? Image.network(
                                    item.productImage!,
                                    width: 80,
                                    height: 80,
                                    fit: BoxFit.cover,
                                    errorBuilder:
                                        (ctx, _, __) => const Icon(
                                          Icons.broken_image,
                                          size: 80,
                                        ),
                                  )
                                  : const Icon(Icons.broken_image, size: 80),
                        ),
                        const SizedBox(width: 12),
                        // Product info
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.productName ?? 'Product',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Total: IQD ${(item.price * item.quantity).toStringAsFixed(2)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                  color: Colors.green,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Unit Price: IQD ${item.price.toStringAsFixed(2)}',
                                style: const TextStyle(fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                        // Quantity controls
                        Column(
                          children: [
                            IconButton(
                              icon: const Icon(
                                Icons.add_circle,
                                color: Colors.green,
                              ),
                              onPressed:
                                  () => updateQuantity(item, item.quantity + 1),
                            ),
                            Text(
                              '${item.quantity}',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.remove_circle,
                                color: Colors.red,
                              ),
                              onPressed:
                                  () => updateQuantity(item, item.quantity - 1),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          // Show Complete Buying button only if cart is not empty
          if (cartItems.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              color: Colors.white,
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color.fromARGB(255, 100, 189, 103),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder:
                            (context) => PaymentScreen(
                              totalPrice: totalCartPrice,
                              deliveryTime: DateTime.now().add(
                                Duration(hours: 2),
                              ), // Example default
                            ),
                      ),
                    );
                  },
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Text(
                        'Complete Buying',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        'IQD ${totalCartPrice.toStringAsFixed(0)}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
