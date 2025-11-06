import 'package:flutter/material.dart';
import '../models/product.dart';
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/api_service.dart';
import '../models/profiles.dart';
import '../models/edit_product_screen.dart';
import '../models/add_to_cart_screen.dart';

// ProductCard to cart'
class ProductCard extends StatefulWidget {
  final Product product;
  final VoidCallback? onProductDeleted;
  final VoidCallback? onProductEdited;

  const ProductCard({
    super.key,
    required this.product,
    this.onProductDeleted,
    this.onProductEdited,
  });

  @override
  State<ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<ProductCard> {
  int _quantity = 1;

  String formatDateTime(String? dateTimeStr) {
    if (dateTimeStr == null) return '';
    try {
      final dt = DateTime.parse(dateTimeStr);
      return DateFormat('yyyy-MM-dd HH:mm').format(dt);
    } catch (_) {
      return dateTimeStr;
    }
  }

  Future<Map<String, dynamic>?> _getCurrentProfile() async {
    final apiService = ApiService();
    return await apiService.getCurrentUser();
  }

  Future<void> _addToCart(int buyerId) async {
    try {
      final apiService = ApiService();
      final token = await apiService.getToken();
      final baseUrl = apiService.baseUrl;

      final response = await http.post(
        Uri.parse('${baseUrl}cart/'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body:
            '{"buyer": "$buyerId", "product": ${widget.product.id}, "quantity": $_quantity}',
      );

      if (response.statusCode == 201 || response.statusCode == 200) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Added to cart')));
        if (widget.onProductEdited != null) {
          widget.onProductEdited!();
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to add to cart: ${response.body}')),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  void _deleteProduct(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Delete Product'),
            content: const Text(
              'Are you sure you want to delete this product?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text(
                  'Delete',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            ],
          ),
    );
    if (confirmed != true) return;

    try {
      final apiService = ApiService();
      final token = await apiService.getToken();
      final baseUrl = apiService.baseUrl;
      final response = await http.delete(
        Uri.parse('${baseUrl}products/${widget.product.id}/'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 204 || response.statusCode == 200) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Product deleted')));
        if (widget.onProductDeleted != null) {
          widget.onProductDeleted!();
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to delete: ${response.body}')),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>?>(
      future: _getCurrentProfile(),
      builder: (context, snapshot) {
        final profile = snapshot.data;
        final userType = profile?['user_type'];
        final userId = profile?['user'];

        final showEdit =
            (userType == 'supplier' && userId == widget.product.supplier) ||
            userType == 'admin';
        final showDelete = showEdit;

        return Stack(
          children: [
            GestureDetector(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder:
                        (context) => AddToCartScreen(product: widget.product),
                  ),
                );
              },
              child: Card(
                elevation: 4,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Supplier header
                    Padding(
                      padding: const EdgeInsets.all(8.0),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(30),
                            child: Image.network(
                              widget.product.supplierProfilePicture ?? '',
                              height: 40,
                              width: 40,
                              fit: BoxFit.cover,
                              errorBuilder:
                                  (ctx, _, __) => const Icon(
                                    Icons.account_circle,
                                    size: 40,
                                  ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Supplier: ${widget.product.supplierName}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Product image
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        widget.product.image,
                        width: double.infinity,
                        height: 250,
                        fit: BoxFit.cover,
                        errorBuilder:
                            (ctx, _, __) =>
                                const Icon(Icons.broken_image, size: 250),
                      ),
                    ),

                    // Details
                    Padding(
                      padding: const EdgeInsets.all(8.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.product.name,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'Price: IQD ${widget.product.price.toStringAsFixed(2)}',
                            style: const TextStyle(
                              color: Colors.green,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text('Brand: ${widget.product.brand}'),
                          const SizedBox(height: 5),

                          // Expiration date (if provided)
                          if (widget.product.expirationDate != null &&
                              widget.product.expirationDate!.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 5.0),
                              child: Text(
                                'Expires: ${formatDateTime(widget.product.expirationDate)}',
                              ),
                            ),

                          const SizedBox(height: 5),

                          // Show quantity only for suppliers
                          if (userType == 'supplier')
                            Padding(
                              padding: const EdgeInsets.only(top: 5.0),
                              child: Text(
                                'Quantity: ${widget.product.quantity ?? 0}',
                              ),
                            ),
                          const SizedBox(height: 5),
                          // Popularity as 6 stars
                          Row(
                            children: [
                              const Text('Popularity: '),
                              ...List.generate(
                                6,
                                (i) => Icon(
                                  i < widget.product.popularity
                                      ? Icons.star
                                      : Icons.star_border,
                                  color: Colors.amber,
                                  size: 18,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (showEdit)
              Positioned(
                bottom: 8,
                right: 72,
                child: FloatingActionButton(
                  mini: true,
                  backgroundColor: Colors.blue,
                  onPressed: () async {
                    final result = await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder:
                            (context) => AddProductScreen(
                              supplierId: widget.product.supplier,
                              supplierName: widget.product.supplierName,
                              productToEdit: widget.product,
                            ),
                      ),
                    );
                    if (result == true && widget.onProductEdited != null) {
                      widget.onProductEdited!();
                    }
                  },
                  child: const Icon(Icons.edit, color: Colors.white),
                  heroTag: 'edit_${widget.product.id}',
                ),
              ),
            if (showDelete)
              Positioned(
                bottom: 8,
                right: 16,
                child: FloatingActionButton(
                  mini: true,
                  backgroundColor: Colors.red,
                  onPressed: () => _deleteProduct(context),
                  child: const Icon(Icons.delete, color: Colors.white),
                  heroTag: 'delete_${widget.product.id}',
                ),
              ),
          ],
        );
      },
    );
  }
}

// Edit & Delete FABs
