import 'package:flutter/material.dart';
import 'dart:ui' as ui;
import '../models/product.dart';
import 'package:intl/intl.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../i18n.dart';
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
  final Map<int, String?> _supplierLocationCache = {};
  final Map<int, String?> _supplierGeoCache = {};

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

  Future<String?> _fetchSupplierLocation(int supplierId) async {
    if (_supplierLocationCache.containsKey(supplierId)) {
      return _supplierLocationCache[supplierId];
    }
    try {
      final apiService = ApiService();
      final token = await apiService.getToken();
      final baseUrl = apiService.baseUrl;
      final resp = await http.get(
        Uri.parse('${baseUrl}profiles/'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (resp.statusCode != 200) {
        _supplierLocationCache[supplierId] = null;
        return null;
      }
      final List<dynamic> profiles = json.decode(resp.body);
      for (var p in profiles) {
        if (p is Map<String, dynamic>) {
          // Match by supplier_profile, user, or id
          if ((p['supplier_profile'] != null && p['supplier_profile'] == supplierId) ||
              (p['user'] != null && p['user'] == supplierId) ||
              (p['id'] != null && p['id'] == supplierId)) {
            final clinic = p['clinic_name'] as String?;
            _supplierLocationCache[supplierId] = clinic;
            return clinic;
          }
        }
      }
    } catch (_) {}
    _supplierLocationCache[supplierId] = null;
    return null;
  }

  Future<String?> _fetchSupplierGeolocation(int supplierId) async {
    if (_supplierGeoCache.containsKey(supplierId)) {
      return _supplierGeoCache[supplierId];
    }
    try {
      final apiService = ApiService();
      final token = await apiService.getToken();
      final baseUrl = apiService.baseUrl;
      final resp = await http.get(
        Uri.parse('${baseUrl}profiles/'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (resp.statusCode != 200) {
        _supplierGeoCache[supplierId] = null;
        return null;
      }
      final List<dynamic> profiles = json.decode(resp.body);
      for (var p in profiles) {
        if (p is Map<String, dynamic>) {
          if ((p['supplier_profile'] != null && p['supplier_profile'] == supplierId) ||
              (p['user'] != null && p['user'] == supplierId) ||
              (p['id'] != null && p['id'] == supplierId)) {
            final geo = p['geolocation'] as String?;
            _supplierGeoCache[supplierId] = geo;
            return geo;
          }
        }
      }
    } catch (_) {}
    _supplierGeoCache[supplierId] = null;
    return null;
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
        ).showSnackBar(SnackBar(content: Text(I18n.t('added_to_cart'))));
        if (widget.onProductEdited != null) {
          widget.onProductEdited!();
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${I18n.t('failed_add_to_cart')}${response.body}')),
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
            title: Text(I18n.t('delete_product')),
            content: Text(
              I18n.t('delete_confirm'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(I18n.t('cancel')),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text(
                  'حذف',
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
        ).showSnackBar(SnackBar(content: Text(I18n.t('product_deleted'))));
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
      ).showSnackBar(SnackBar(content: Text('خطأ: $e')));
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
        // The API returns `supplier_profile` (SupplierProfile id) and `user` (user id).
        // Products use SupplierProfile PK in their `supplier` field, so prefer that.
        final supplierProfileId = profile?['supplier_profile'] ?? profile?['user'];

        final showEdit =
          (userType == 'supplier' && supplierProfileId == widget.product.supplier) ||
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
              child: Directionality(
                textDirection: ui.TextDirection.rtl,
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
                            '${I18n.t('supplier')}: ${widget.product.supplierName}',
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

                    // Detailzs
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
                            '${I18n.t('price')}: IQD ${(widget.product.extraPrice ?? widget.product.price).toStringAsFixed(2)}',
                            style: const TextStyle(
                              color: Colors.green,
                              fontSize: 14,
                            ),
                          ),
                          
                          const SizedBox(height: 5),
                          Text('${I18n.t('brand_label')}: ${widget.product.brand}'),
                          const SizedBox(height: 5),

                          // Expiration date (if provided)
                          if (widget.product.expirationDate != null &&
                              widget.product.expirationDate!.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 5.0),
                              child: Text(
                                '${I18n.t('expires')}: ${formatDateTime(widget.product.expirationDate)}',
                              ),
                            ),

                          const SizedBox(height: 5),

                          // Show quantity only for suppliers
                          if (userType == 'supplier')
                            Padding(
                              padding: const EdgeInsets.only(top: 5.0),
                              child: Text(
                                '${I18n.t('quantity')}: ${widget.product.quantity ?? 0}',
                              ),
                            ),
                          const SizedBox(height: 5),

                        
                          // Popularity as 6 stars
                          Row(
                            children: [
                              Text('${I18n.t('popularity')}: '),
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
