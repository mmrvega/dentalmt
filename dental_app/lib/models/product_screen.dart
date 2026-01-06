import 'home_screen.dart';
import 'package:flutter/material.dart';
import 'api_service.dart';
import 'product.dart';
import '../widgets/card2_product.dart';
import 'users.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'package:intl/intl.dart';
import 'add_product_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'cart_screen.dart';

class ProductScreen extends StatefulWidget {
  @override
  _ProductScreenState createState() => _ProductScreenState();
}

class _ProductScreenState extends State<ProductScreen> {
  final ApiService apiService = ApiService();
  late Future<List<Product>> products;
  bool isSupplier = false;
  String? supplierName;
  int? supplierId;

  String searchQuery = '';
  String? filterBrand;
  String? priceSort; // 'asc' or 'desc'
  int? filterPopularity; // min popularity, including 0
  bool showOnlyMyProducts = false;

  List<String> _brands = [];

  List<dynamic> _cartItems = [];
  int _cartTotalItems = 0;
  double _cartTotalPrice = 0.0;
  int? _buyerId;

  @override
  void initState() {
    super.initState();
    products = _getProducts();
    _checkIfSupplier();
    _fetchBuyerIdAndCart();
    _fetchBrands();
  }

  Future<List<Product>> _getProducts() async {
    return await apiService.fetchProducts();
  }

  Future<void> _fetchBrands() async {
    try {
      final productList = await apiService.fetchProducts();
      final brandsSet = <String>{};
      for (var p in productList) {
        if (p.brand != null && p.brand.isNotEmpty) brandsSet.add(p.brand);
      }
      setState(() {
        _brands = brandsSet.toList();
      });
    } catch (_) {}
  }

  List<Product> _applySearchAndFilter(List<Product> list) {
    var filtered = list;
    // Remove products that are out of stock (quantity == 0)
    filtered =
        filtered
            .where((p) => (p.quantity == null) || (p.quantity! > 0))
            .toList();
    if (searchQuery.isNotEmpty) {
      filtered =
          filtered
              .where(
                (p) => p.name.toLowerCase().contains(searchQuery.toLowerCase()),
              )
              .toList();
    }
    if (filterBrand != null && filterBrand!.isNotEmpty) {
      filtered = filtered.where((p) => p.brand == filterBrand).toList();
    }
    if (filterPopularity != null) {
      filtered =
          filtered.where((p) => p.popularity >= filterPopularity!).toList();
    }
    if (showOnlyMyProducts && supplierId != null) {
      filtered = filtered.where((p) => p.supplier == supplierId).toList();
    }
    // Sort by price
    if (priceSort == 'asc') {
      filtered.sort((a, b) => a.price.compareTo(b.price));
    } else if (priceSort == 'desc') {
      filtered.sort((a, b) => b.price.compareTo(a.price));
    }
    return filtered;
  }

  Future<void> _checkIfSupplier() async {
    try {
      final token = await apiService.getToken();
      final baseUrl = apiService.baseUrl;
      final response = await http.get(
        Uri.parse('${baseUrl}profiles/'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        final profileList = json.decode(response.body);
        final profile =
            (profileList is List && profileList.isNotEmpty)
                ? profileList[0]
                : profileList;
        if (profile['user_type'] == 'supplier') {
          setState(() {
            isSupplier = true;
            supplierName = profile['clinic_name'] ?? '';
            supplierId = profile['user']; // Use user id for supplier field
          });
        }
      }
    } catch (e) {
      // ignore error, just don't show add button
    }
  }

  void _goToAddProduct() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (context) => AddProductScreen(
              supplierId: supplierId ?? 1,
              supplierName: supplierName ?? '',
            ),
      ),
    );
    if (result == true) {
      setState(() {
        products = _getProducts();
      });
    }
  }

  Future<void> _fetchBuyerIdAndCart() async {
    try {
      final apiService = ApiService();
      final profileJson = await apiService.getCurrentUser();
      final buyerId = profileJson?['user'];
      setState(() {
        _buyerId = buyerId;
      });
      if (buyerId != null) {
        await _fetchCartItems(buyerId);
      }
    } catch (_) {}
  }

  Future<void> _fetchCartItems(int buyerId) async {
    try {
      final apiService = ApiService();
      final token = await apiService.getToken();
      final baseUrl = apiService.baseUrl;
      final response = await http.get(
        Uri.parse('${baseUrl}cart/'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        final cartList = json.decode(response.body);
        double totalPrice = 0.0;
        int totalItems = 0;
        for (var item in cartList) {
          totalItems += (item['quantity'] ?? 1) as int;
          // Sum the "price" field (string) for each item
          final priceStr = item['price'] ?? "0";
          totalPrice += double.tryParse(priceStr) ?? 0.0;
        }
        setState(() {
          _cartItems = cartList;
          _cartTotalItems = totalItems;
          _cartTotalPrice = totalPrice;
        });
      }
    } catch (_) {}
  }

  Future<void> _refreshProducts() async {
    setState(() {
      products = _getProducts();
    });
    await products;
    if (_buyerId != null) {
      await _fetchCartItems(_buyerId!);
    }
  }

  void _showFilterSheet() {
    String? tempBrand = filterBrand;
    String? tempPriceSort = priceSort;
    int? tempPopularity = filterPopularity;
    showModalBottomSheet(
      context: context,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(20.0),
          child: StatefulBuilder(
            builder: (context, setModalState) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Filters',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                  const SizedBox(height: 16),
                  // Brand filter
                  DropdownButtonFormField<String>(
                    decoration: InputDecoration(
                      labelText: 'Brand',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    value: tempBrand,
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('Any Brand'),
                      ),
                      ..._brands.map(
                        (brand) =>
                            DropdownMenuItem(value: brand, child: Text(brand)),
                      ),
                    ],
                    onChanged: (v) => setModalState(() => tempBrand = v),
                  ),
                  const SizedBox(height: 16),
                  // Price sort
                  DropdownButtonFormField<String>(
                    decoration: InputDecoration(
                      labelText: 'Price Sort',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    value: tempPriceSort,
                    items: [
                      const DropdownMenuItem(value: null, child: Text('None')),
                      const DropdownMenuItem(
                        value: 'asc',
                        child: Text('Lowest to Highest'),
                      ),
                      const DropdownMenuItem(
                        value: 'desc',
                        child: Text('Highest to Lowest'),
                      ),
                    ],
                    onChanged: (v) => setModalState(() => tempPriceSort = v),
                  ),
                  const SizedBox(height: 16),
                  // Popularity filter
                  DropdownButtonFormField<int?>(
                    decoration: InputDecoration(
                      labelText: 'Min Popularity',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    value: tempPopularity,
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('Any Popularity'),
                      ),
                      ...List.generate(
                        6,
                        (i) => DropdownMenuItem(
                          value: i + 1,
                          child: Text('${i + 1} stars'),
                        ),
                      ),
                    ],
                    onChanged: (v) => setModalState(() => tempPopularity = v),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Theme.of(context).primaryColor,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () {
                      setState(() {
                        filterBrand = tempBrand;
                        priceSort = tempPriceSort;
                        filterPopularity = tempPopularity;
                      });
                      Navigator.pop(context);
                    },
                    child: Text(
                      'Apply',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (context) => HomeScreen()),
              (route) => false,
            );
          },
        ),
        title: SizedBox(
          height: 40,
          child: TextField(
            decoration: InputDecoration(
              hintText: 'Search',
              prefixIcon: Icon(Icons.search),
              contentPadding: EdgeInsets.symmetric(vertical: 0),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              filled: true,
              fillColor: Colors.white,
            ),
            style: TextStyle(fontSize: 16),
            onChanged: (value) {
              setState(() {
                searchQuery = value;
              });
            },
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.filter_alt),
            tooltip: 'Filter',
            onPressed: _showFilterSheet,
          ),
          if (isSupplier || _isAdmin)
            IconButton(
              icon: Icon(Icons.add),
              tooltip: 'Add Product',
              onPressed: _goToAddProduct,
            ),
        ],
        backgroundColor: Theme.of(context).primaryColor,
      ),
      body: Stack(
        children: [
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(8.0),
                child: Row(
                  children: [
                    if (isSupplier)
                      FilterChip(
                        label: Text('My Products'),
                        selected: showOnlyMyProducts,
                        onSelected: (selected) {
                          setState(() {
                            showOnlyMyProducts = selected;
                          });
                        },
                      ),
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _refreshProducts,
                  child: FutureBuilder<List<Product>>(
                    future: products,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return Center(child: CircularProgressIndicator());
                      } else if (snapshot.hasError) {
                        return Center(child: Text('Error: ${snapshot.error}'));
                      } else if (!snapshot.hasData || snapshot.data!.isEmpty) {
                        return Center(child: Text('No products available.'));
                      } else {
                        final filteredList = _applySearchAndFilter(
                          snapshot.data!,
                        );
                        if (filteredList.isEmpty) {
                          return Center(child: Text('No products found.'));
                        }
                        return ListView.builder(
                          itemCount: filteredList.length,
                          itemBuilder: (context, index) {
                            return ProductCard(
                              product: filteredList[index],
                              onProductDeleted: () {
                                setState(() {
                                  products = _getProducts();
                                });
                              },
                              onProductEdited: () {
                                setState(() {
                                  products = _getProducts();
                                });
                              },
                            );
                          },
                        );
                      }
                    },
                  ),
                ),
              ),
            ],
          ),
          if (_cartItems.isNotEmpty)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => CartScreen()),
                    );
                  },
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'IQD ${_cartTotalPrice.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 12,
                          //  fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'goto cart',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '${_cartTotalItems} items',
                        style: const TextStyle(fontSize: 12),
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

  bool _isAdmin = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _checkIfAdmin();
  }

  Future<void> _checkIfAdmin() async {
    try {
      final token = await apiService.getToken();
      final baseUrl = apiService.baseUrl;
      final response = await http.get(
        Uri.parse('${baseUrl}profiles/'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        final profileList = json.decode(response.body);
        final profile =
            (profileList is List && profileList.isNotEmpty)
                ? profileList[0]
                : profileList;
        if (profile['user_type'] == 'admin') {
          setState(() {
            _isAdmin = true;
          });
        }
      }
    } catch (e) {
      // ignore error
    }
  }

  // Helper to get unique brands from products
  List<String> _getBrands() {
    // This should be replaced with a dynamic list from products.
    return ['BrandA', 'BrandB', 'BrandC'];
  }
}

// AddProductScreen moved to separate file: add_product_screen.dart
