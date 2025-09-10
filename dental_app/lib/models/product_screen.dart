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
          filtered
              .where((p) => (p.popularity ?? 0) >= filterPopularity!)
              .toList();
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

class AddProductScreen extends StatefulWidget {
  final int? supplierId;
  final String supplierName;
  final Product? productToEdit; // If you support edit mode

  AddProductScreen({
    required this.supplierId,
    required this.supplierName,
    this.productToEdit,
  });

  @override
  _AddProductScreenState createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  final _formKey = GlobalKey<FormState>();
  String name = '';
  String brand = '';
  String price = '';
  String? pickupDateTime; // New field
  String? imagePath;
  File? imageFile;
  bool isLoading = false;
  String? errorMsg;

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: ImageSource.gallery);
    if (pickedFile != null) {
      setState(() {
        imagePath = pickedFile.path;
        imageFile = File(pickedFile.path);
      });
    }
  }

  Future<void> _pickPickupDateTime() async {
    DateTime? pickedDate = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime(2100),
    );
    if (pickedDate != null) {
      TimeOfDay? pickedTime = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.now(),
      );
      if (pickedTime != null) {
        final dt = DateTime(
          pickedDate.year,
          pickedDate.month,
          pickedDate.day,
          pickedTime.hour,
          pickedTime.minute,
        );
        setState(() {
          pickupDateTime = dt.toString();
        });
      }
    }
  }

  String? get formattedPickupDateTime {
    if (pickupDateTime == null) return null;
    try {
      final dt = DateTime.parse(pickupDateTime!);
      return DateFormat('yyyy-MM-dd HH:mm').format(dt);
    } catch (_) {
      return pickupDateTime;
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      isLoading = true;
      errorMsg = null;
    });
    _formKey.currentState!.save();

    try {
      final apiService = ApiService();
      final token = await apiService.getToken();
      final baseUrl = apiService.baseUrl;
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('${baseUrl}products/'),
      );
      request.headers['Authorization'] = 'Bearer $token';
      request.fields['name'] = name;
      request.fields['brand'] = brand;
      request.fields['price'] = price;
      request.fields['delivery_time'] = pickupDateTime ?? '';
      if (pickupDateTime != null) {
        request.fields['pickup_date_time'] = pickupDateTime!;
      }
      // Always send a supplier id, fallback to 1 if null (for admin)
      request.fields['supplier'] = (widget.supplierId ?? 1).toString();
      if (imageFile != null) {
        request.files.add(
          await http.MultipartFile.fromPath('image', imageFile!.path),
        );
      }
      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      if (response.statusCode == 201) {
        Navigator.pop(context, true);
      } else {
        setState(() {
          errorMsg = 'Failed to add product: ${response.body}';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Add Product',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Theme.of(context).primaryColor,
        elevation: 4,
      ),
      body: Center(
        child: Card(
          elevation: 8,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          margin: const EdgeInsets.all(24),
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Form(
              key: _formKey,
              child: ListView(
                shrinkWrap: true,
                children: [
                  if (errorMsg != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8.0),
                      child: Text(
                        errorMsg!,
                        style: TextStyle(
                          color: Colors.red,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  TextFormField(
                    decoration: InputDecoration(
                      labelText: 'Product Name',
                      prefixIcon: Icon(Icons.shopping_bag),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      filled: true,
                      fillColor: Colors.grey[100],
                    ),
                    validator:
                        (v) =>
                            v == null || v.isEmpty
                                ? 'Enter product name'
                                : null,
                    onSaved: (v) => name = v ?? '',
                  ),
                  SizedBox(height: 16),
                  TextFormField(
                    decoration: InputDecoration(
                      labelText: 'Brand',
                      prefixIcon: Icon(Icons.branding_watermark),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      filled: true,
                      fillColor: Colors.grey[100],
                    ),
                    validator:
                        (v) => v == null || v.isEmpty ? 'Enter brand' : null,
                    onSaved: (v) => brand = v ?? '',
                  ),
                  SizedBox(height: 16),
                  TextFormField(
                    decoration: InputDecoration(
                      labelText: 'Price (IQD)',
                      prefixIcon: Icon(Icons.attach_money),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      filled: true,
                      fillColor: Colors.grey[100],
                    ),
                    keyboardType: TextInputType.number,
                    validator:
                        (v) => v == null || v.isEmpty ? 'Enter price' : null,
                    onSaved: (v) => price = v ?? '',
                  ),
                  SizedBox(height: 16),
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    tileColor: Colors.grey[100],
                    title: Text(
                      imagePath == null
                          ? 'No image selected'
                          : 'Image: $imagePath',
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),
                    trailing: IconButton(
                      icon: Icon(
                        Icons.image,
                        color: Theme.of(context).primaryColor,
                      ),
                      onPressed: _pickImage,
                    ),
                  ),
                  SizedBox(height: 24),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Theme.of(context).primaryColor,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 4,
                    ),
                    onPressed: isLoading ? null : _submit,
                    child:
                        isLoading
                            ? CircularProgressIndicator(color: Colors.white)
                            : Text(
                              'Add Product',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                              ),
                            ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
