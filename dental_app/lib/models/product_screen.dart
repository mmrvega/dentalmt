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
import '../i18n.dart';
import 'package:geolocator/geolocator.dart';
import 'dart:math' as math;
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
  String? locationSort; // 'nearest' or 'farthest' or null

  List<String> _brands = [];

  List<dynamic> _cartItems = [];
  int _cartTotalItems = 0;
  double _cartTotalPrice = 0.0;
  int? _buyerId;
  Product? _nearestProduct;
  double? _nearestDistanceKm;
  bool _nearestComputed = false;
  final Map<int, double> _productDistances = {}; // productId -> distance (meters)
  int? _nearestSupplierId;
  int? _farthestSupplierId;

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

    // Sort by location if requested and distances are available
    if (locationSort != null) {
      // If we computed per-supplier nearest/farthest, filter to products from that supplier
      if (locationSort == 'nearest' && _nearestSupplierId != null) {
        filtered = filtered.where((p) => p.supplier == _nearestSupplierId).toList();
      } else if (locationSort == 'farthest' && _farthestSupplierId != null) {
        filtered = filtered.where((p) => p.supplier == _farthestSupplierId).toList();
      } else if (_productDistances.isNotEmpty) {
        // No per-supplier ids available: fall back to raw distance sorting
        if (locationSort == 'nearest') {
          filtered.sort((a, b) {
            final da = _productDistances[a.id] ?? double.infinity;
            final db = _productDistances[b.id] ?? double.infinity;
            return da.compareTo(db);
          });
        } else if (locationSort == 'farthest') {
          filtered.sort((a, b) {
            final da = _productDistances[a.id] ?? double.negativeInfinity;
            final db = _productDistances[b.id] ?? double.negativeInfinity;
            return db.compareTo(da);
          });
        }
      }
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
            // Use SupplierProfile id when available; fall back to user id
            supplierId = profile['supplier_profile'] ?? profile['user'];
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
    // Reset nearest flag so it will be recomputed for refreshed products
    setState(() {
      _nearestComputed = false;
      _nearestProduct = null;
      _nearestDistanceKm = null;
      _productDistances.clear();
      _nearestSupplierId = null;
      _farthestSupplierId = null;
    });
  }

  Future<void> _computeNearestProduct(List<Product> productList) async {
    if (_nearestComputed) return;
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          return;
        }
      }
      final Position buyerPos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.best);

      // Compute distances for all products using supplier geolocation present in product payload
      _productDistances.clear();
      for (var prod in productList) {
        try {
          final geo = prod.supplierGeolocation;
          if (geo == null || geo.isEmpty) continue;
          final parts = geo.split(RegExp(r"[,\s]+"));
          if (parts.length < 2) continue;
          final lat = double.tryParse(parts[0]);
          final lon = double.tryParse(parts[1]);
          if (lat == null || lon == null) continue;
          final distMeters = Geolocator.distanceBetween(
              buyerPos.latitude, buyerPos.longitude, lat, lon);
          _productDistances[prod.id] = distMeters;
        } catch (_) {
          // ignore per-product errors
        }
      }

      // Derive nearest product if any distances were computed
      double bestDist = double.infinity;
      Product? bestProduct;
      _productDistances.forEach((pid, dist) {
        if (dist < bestDist) {
          bestDist = dist;
          bestProduct = productList.firstWhere((p) => p.id == pid, orElse: () => null as Product);
        }
      });

      // Determine nearest/farthest supplier based on product distances
      _nearestSupplierId = null;
      _farthestSupplierId = null;
      if (_productDistances.isNotEmpty) {
        final Map<int, double> supplierMinDist = {}; // supplierId -> min distance
        _productDistances.forEach((pid, dist) {
          final prod = productList.firstWhere((p) => p.id == pid, orElse: () => null as Product);
          if (prod == null) return;
          final sid = prod.supplier;
          if (supplierMinDist.containsKey(sid)) {
            supplierMinDist[sid] = math.min(supplierMinDist[sid]!, dist);
          } else {
            supplierMinDist[sid] = dist;
          }
        });
        if (supplierMinDist.isNotEmpty) {
          int nearestSid = supplierMinDist.keys.first;
          int farthestSid = nearestSid;
          double minD = supplierMinDist[nearestSid]!;
          double maxD = minD;
          supplierMinDist.forEach((sid, d) {
            if (d < minD) {
              minD = d;
              nearestSid = sid;
            }
            if (d > maxD) {
              maxD = d;
              farthestSid = sid;
            }
          });
          _nearestSupplierId = nearestSid;
          _farthestSupplierId = farthestSid;
        }
      }

      if (mounted) {
        setState(() {
          _nearestComputed = true;
          _nearestProduct = bestProduct;
          _nearestDistanceKm = (bestDist.isFinite) ? bestDist / 1000.0 : null;
        });
      }
    } catch (e) {
      // ignore errors for now
      if (mounted) {
        setState(() {
          _nearestComputed = true;
        });
      }
    }
  }

  void _showFilterSheet() {
    String? tempBrand = filterBrand;
    String? tempPriceSort = priceSort;
    int? tempPopularity = filterPopularity;
    String? tempLocation = locationSort;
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
                    I18n.t('filters'),
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                  const SizedBox(height: 16),
                  // Location sort: nearest or farthest
                  DropdownButtonFormField<String?>(
                    decoration: InputDecoration(
                      labelText: I18n.t('location_sort'),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    value: tempLocation,
                    items: [
                      DropdownMenuItem(value: null, child: Text(I18n.t('none'))),
                      DropdownMenuItem(value: 'nearest', child: Text(I18n.t('nearest'))),
                      DropdownMenuItem(value: 'farthest', child: Text(I18n.t('farthest'))),
                    ],
                    onChanged: (v) => setModalState(() => tempLocation = v),
                  ),
                  const SizedBox(height: 16),
                  // Brand filter
                  DropdownButtonFormField<String>(
                    decoration: InputDecoration(
                      labelText: I18n.t('brand'),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    value: tempBrand,
                    items: [
                      DropdownMenuItem(
                        value: null,
                        child: Text(I18n.t('any_brand')),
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
                      labelText: I18n.t('price_sort'),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    value: tempPriceSort,
                    items: [
                      DropdownMenuItem(value: null, child: Text(I18n.t('none'))),
                      DropdownMenuItem(
                        value: 'asc',
                        child: Text(I18n.t('lowest_to_highest')),
                      ),
                      DropdownMenuItem(
                        value: 'desc',
                        child: Text(I18n.t('highest_to_lowest')),
                      ),
                    ],
                    onChanged: (v) => setModalState(() => tempPriceSort = v),
                  ),
                  const SizedBox(height: 16),
                  // Popularity filter
                  DropdownButtonFormField<int?>(
                    decoration: InputDecoration(
                      labelText: I18n.t('min_popularity'),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    value: tempPopularity,
                    items: [
                      DropdownMenuItem(
                        value: null,
                        child: Text(I18n.t('any_popularity')),
                      ),
                      ...List.generate(
                        6,
                        (i) => DropdownMenuItem(
                          value: i + 1,
                          child: Text('${i + 1} ${I18n.t('stars')}'),
                        ),
                      ),
                    ],
                    onChanged: (v) => setModalState(() => tempPopularity = v),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Color.fromARGB(255, 16, 72, 118),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () async {
                      setState(() {
                        filterBrand = tempBrand;
                        priceSort = tempPriceSort;
                        filterPopularity = tempPopularity;
                        locationSort = tempLocation;
                        // Force recompute of distances when location sort is changed
                        _nearestComputed = false;
                        _productDistances.clear();
                      });
                      Navigator.pop(context);
                      try {
                        final list = await products;
                        await _computeNearestProduct(list);
                        final count = _productDistances.length;
                        final nid = _nearestSupplierId != null ? _nearestSupplierId : 'none';
                        final fid = _farthestSupplierId != null ? _farthestSupplierId : 'none';
                        setState(() {});
                      } catch (_) {}
                    },
                    child: Text(
                      I18n.t('apply'),
                      style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                     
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
              hintText: I18n.t('search_hint'),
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
            tooltip: I18n.t('stars'),
            onPressed: _showFilterSheet,
          ),
          if (isSupplier || _isAdmin)
            IconButton(
              icon: Icon(Icons.add),
              tooltip: I18n.t('add_product'),
              onPressed: _goToAddProduct,
            ),
        ],
        backgroundColor: Color.fromARGB(255, 16, 72, 118),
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
                        label: Text(I18n.t('my_products')),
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
                          return Center(child: Text(I18n.t('no_products_available')));
                      } else {
                        final filteredList = _applySearchAndFilter(
                          snapshot.data!,
                        );
                        if (filteredList.isEmpty) {
                          return Center(child: Text(I18n.t('no_products_found')));
                        }
                        // Trigger nearest-product computation once when products arrive
                        if (!_nearestComputed) {
                          _computeNearestProduct(snapshot.data!);
                        }

                        // If nearest product was found, move it to top of filtered list
                        if (_nearestProduct != null) {
                          filteredList.removeWhere((p) => p.id == _nearestProduct!.id);
                          filteredList.insert(0, _nearestProduct!);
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
                        I18n.t('goto_cart'),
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
