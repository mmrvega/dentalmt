import 'dart:convert';
import 'package:dental_app/i18n.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';
import 'out_of_stock_screen.dart';
import 'expired_items_screen.dart';
import 'bought_items_screen.dart';
import '../i18n.dart';
//bought items , expiration , sold items , remaining items
class SupplierInventoryScreen extends StatefulWidget {
  const SupplierInventoryScreen({super.key});

  @override
  State<SupplierInventoryScreen> createState() =>
      _SupplierInventoryScreenState();
}

class _SupplierInventoryScreenState extends State<SupplierInventoryScreen> {
  final ApiService apiService = ApiService();
  List<dynamic> inventory = [];
  bool isLoading = true;
  List<dynamic> myProducts = [];
  bool isProductsLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchInventory();
    _fetchMyProducts();
  }

  Future<void> _fetchMyProducts() async {
    setState(() => isProductsLoading = true);
    try {
      final profile = await apiService.getCurrentUser();
      final prefsToken = await _getToken();
      if (profile == null) {
        setState(() {
          myProducts = [];
        });
        return;
      }
      final supplierId = profile['supplier_profile'] ?? profile['user'];
      final resp = await http.get(
        Uri.parse('${apiService.baseUrl}products/?supplier=$supplierId'),
        headers: {'Authorization': 'Bearer $prefsToken'},
      );
      if (resp.statusCode == 200) {
        setState(() {
          myProducts = json.decode(resp.body) as List;
        });
      } else {
        setState(() {
          myProducts = [];
        });
      }
    } catch (e) {
      setState(() {
        myProducts = [];
      });
    } finally {
      setState(() => isProductsLoading = false);
    }
  }

  Future<String> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('token') ?? '';
  }

  Future<void> _fetchInventory() async {
    setState(() => isLoading = true);
    final token = await _getToken();
    final baseUrl = apiService.baseUrl;
    try {
      final resp = await http.get(
        Uri.parse('${baseUrl}supplierinventory/'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (resp.statusCode == 200) {
        setState(() {
          inventory = json.decode(resp.body) as List;
        });
      }
    } catch (e) {
      // ignore
    } finally {
      setState(() => isLoading = false);
    }
  }

  Future<void> _updateQuantity(int id, int newQty) async {
    final token = await _getToken();
    final baseUrl = apiService.baseUrl;
    try {
      final resp = await http.patch(
        Uri.parse('${baseUrl}supplierinventory/$id/'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({'quantity': newQty}),
      );
      if (resp.statusCode == 200) {
        await _fetchInventory();
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to update quantity')));
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Request error')));
    }
  }

  // ignore: unused_element
  void _showEditDialog(Map item) {
    final qtyController = TextEditingController(text: '${item['quantity']}');
    showDialog(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text('Edit Quantity'),
            content: TextField(
              controller: qtyController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: 'Quantity'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text('Cancel'),
              ),
              TextButton(
                onPressed: () async {
                  final newQty =
                      int.tryParse(qtyController.text) ?? item['quantity'] ?? 0;
                  final id = item['id'] ?? item['pk'] ?? 0;
                  Navigator.of(context).pop();
                  await _updateQuantity(id, newQty);
                },
                child: Text('Save'),
              ),
            ],
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
      appBar: AppBar(title: Text(I18n.t('My_Products'))),
      body:
          isProductsLoading
              ? Center(child: CircularProgressIndicator())
              : myProducts.isEmpty
              ? Center(child: Text(I18n.t('No_products_found')))
              : RefreshIndicator(
                onRefresh: _fetchMyProducts,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12.0),
                      child: Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () async {
                                final outs =
                                    myProducts
                                        .where((p) => (p['quantity'] ?? 0) == 0)
                                        .toList();
                                final res = await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder:
                                        (context) =>
                                            OutOfStockScreen(products: outs),
                                  ),
                                );
                                if (res == true) await _fetchMyProducts();
                              },
                              child: Card(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Container(
                                  height: 130,
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Text(
                                        I18n.t('Out_of_stock'),
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        '${myProducts.where((p) => (p['quantity'] ?? 0) == 0).length}',
                                        style: TextStyle(fontSize: 24),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: GestureDetector(
                              onTap: () async {
                                final now = DateTime.now();
                                final exp =
                                    myProducts.where((p) {
                                      final ed = p['expiration_date'];
                                      if (ed == null || ed.toString().isEmpty)
                                        return false;
                                      try {
                                        final dt = DateTime.parse(
                                          ed.toString(),
                                        );
                                        return dt.isBefore(now);
                                      } catch (e) {
                                        return false;
                                      }
                                    }).toList();
                                final res = await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder:
                                        (context) =>
                                            ExpiredItemsScreen(products: exp),
                                  ),
                                );
                                if (res == true) await _fetchMyProducts();
                              },
                              child: Card(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Container(
                                  height: 130,
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Text(
                                        I18n.t('Expired_items'),
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        '${myProducts.where((p) {
                                          final ed = p['expiration_date'];
                                          if (ed == null || ed.toString().isEmpty) return false;
                                          try {
                                            final dt = DateTime.parse(ed.toString());
                                            return dt.isBefore(DateTime.now());
                                          } catch (e) {
                                            return false;
                                          }
                                        }).length}',
                                        style: TextStyle(fontSize: 24),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Bought items card
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12.0),
                      child: GestureDetector(
                        onTap: () async {
                          final bought =
                              myProducts.where((p) {
                                try {
                                  final b = p['bought_items'];
                                  if (b == null) return false;
                                  if (b is int) return b > 0;
                                  return int.tryParse(b.toString()) != null &&
                                      int.parse(b.toString()) > 0;
                                } catch (_) {
                                  return false;
                                }
                              }).toList();
                          final res = await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder:
                                  (context) =>
                                      BoughtItemsScreen(products: bought),
                            ),
                          );
                          if (res == true) await _fetchMyProducts();
                        },
                        child: Card(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Container(
                            height: 130,
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      I18n.t('Bought_items'),
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '${myProducts.fold<int>(0, (acc, p) {
                                        try {
                                          final b = p['bought_items'];
                                          if (b == null) return acc;
                                          if (b is int) return acc + b;
                                          return acc + (int.tryParse(b.toString()) ?? 0);
                                        } catch (_) {
                                          return acc;
                                        }
                                      })}',
                                      style: TextStyle(fontSize: 18),
                                    ),
                                  ],
                                ),
                                Icon(Icons.bar_chart),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
    ),
);
  }

  // Note: filtered dialogs were replaced by full-screen views for out-of-stock/expired items.
}
