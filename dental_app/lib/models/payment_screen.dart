import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'api_service.dart';
import 'cart_screen.dart';
import 'map_screen.dart';
import './add_card_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PaymentScreen extends StatefulWidget {
  final double totalPrice;
  final DateTime deliveryTime;

  const PaymentScreen({
    super.key,
    required this.totalPrice,
    required this.deliveryTime,
  });

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  DateTime _deliveryTime = DateTime.now().add(Duration(hours: 2));
  LatLng _location = LatLng(
    0.0,
    0.0,
  ); // Default to Baghda, 44.3661); // Default to Baghdad
  String _paymentMethod = "cod"; // 'cod', 'card', 'mobile'
  String? _promoCode;
  double _deliveryAmount = 3000; // Example
  bool _isSubmitting = false;
  bool _hasCard = false;

  @override
  void initState() {
    super.initState();
    _deliveryTime = DateTime.now();
    _requestLocationPermission();
    _getCurrentLocation();
    _checkCardStatus();
  }

  Future<String> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('token') ?? '';
  }

  Future<void> _checkCardStatus() async {
    final apiService = ApiService();
    final token = await _getToken();
    final baseUrl = apiService.baseUrl;
    final response = await http.get(
      Uri.parse('${baseUrl}add-card/'),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (response.statusCode == 200) {
      final cardList = json.decode(response.body) as List;
      setState(() {
        _hasCard = cardList.isNotEmpty;
      });
    }
  }

  Future<void> _requestLocationPermission() async {
    await Geolocator.requestPermission();
  }

  Future<void> _getCurrentLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) return;
      }
      if (permission == LocationPermission.deniedForever) return;
      final position = await Geolocator.getCurrentPosition();
      setState(() {
        _location = LatLng(position.latitude, position.longitude);
      });
    } catch (e) {
      // Ignore errors, keep default location
    }
  }

  void _changeDeliveryTime() async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _deliveryTime,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(Duration(days: 365)),
    );
    if (pickedDate != null) {
      final pickedTime = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(_deliveryTime),
      );
      if (pickedTime != null) {
        setState(() {
          _deliveryTime = DateTime(
            pickedDate.year,
            pickedDate.month,
            pickedDate.day,
            pickedTime.hour,
            pickedTime.minute,
          );
        });
      }
    }
  }

  void _openMapScreen() async {
    final selectedLocation = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MapScreen(initialLocation: _location),
      ),
    );
    if (selectedLocation != null) {
      setState(() {
        _location = selectedLocation;
      });
    }
  }

  void _showPaymentMethodDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Select Payment Method'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RadioListTile<String>(
                title: const Text('Cash on Delivery'),
                value: 'cod',
                groupValue: _paymentMethod,
                onChanged: (v) {
                  setState(() => _paymentMethod = v!);
                  Navigator.pop(context);
                },
              ),
              RadioListTile<String>(
                title: Row(
                  children: [
                    if (_hasCard)
                      const Icon(Icons.credit_card, color: Colors.red),
                    const Text('Card'),
                    if (!_hasCard) const Text('add card'),
                  ],
                ),
                value: 'card',
                groupValue: _paymentMethod,
                onChanged: (v) {
                  setState(() => _paymentMethod = v!);
                  Navigator.pop(context);
                  if (!_hasCard) {
                    _addCreditCard();
                  }
                },
              ),
              //.. RadioListTile<String>(
              //title: const Text('Mobile Payment'),
              //value: 'mobile',
              //groupValue: _paymentMethod,
              //onChanged: (v) {
              //setState(() => _paymentMethod = v!);
              //  Navigator.pop(context);
              //  },
              //),
            ],
          ),
        );
      },
    );
  }

  void _addCreditCard() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => AddCreditCardScreen()),
    ).then((_) => _checkCardStatus());
  }

  double get totalWithDelivery => widget.totalPrice + _deliveryAmount;

  Future<void> _submitOrder() async {
    setState(() => _isSubmitting = true);
    try {
      final apiService = ApiService();
      final token = await apiService.getToken();
      final baseUrl = apiService.baseUrl;
      final profile = await apiService.getCurrentUser();
      final buyerId = profile?['user'];

      final buyerName = await apiService.getCurrentUsername() ?? 'User';
      // Fetch cart items for buyer
      final cartResp = await http.get(
        Uri.parse('${baseUrl}cart/?buyer=$buyerId'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (cartResp.statusCode != 200) throw Exception('Failed to fetch cart');
      final cartList = json.decode(cartResp.body) as List;
      // Group cart items by supplier so we create one order per supplier
      final Map<dynamic, List<dynamic>> supplierMap = {};
      final Map<int, dynamic> productCache = {};

      for (var cart in cartList) {
        final prodId = cart['product'];
        dynamic prodData = productCache[prodId];
        if (prodData == null) {
          final prodResp = await http.get(
            Uri.parse('${baseUrl}products/$prodId/'),
            headers: {'Authorization': 'Bearer $token'},
          );
          if (prodResp.statusCode == 200) {
            prodData = json.decode(prodResp.body);
            productCache[prodId] = prodData;
          } else {
            // fallback grouping by unknown supplier
            prodData = null;
          }
        }

        dynamic supplierId;
        if (prodData != null) {
          if (prodData.containsKey('supplier')) {
            final s = prodData['supplier'];
            if (s is int)
              supplierId = s;
            else if (s is Map && s.containsKey('id'))
              supplierId = s['id'];
            else
              supplierId = s;
          } else if (prodData.containsKey('supplier_profile')) {
            final s = prodData['supplier_profile'];
            if (s is int)
              supplierId = s;
            else if (s is Map && s.containsKey('id'))
              supplierId = s['id'];
            else
              supplierId = s;
          }
        }
        supplierId ??= 'unknown';
        supplierMap.putIfAbsent(supplierId, () => []).add({
          'cart': cart,
          'product': prodData,
        });
      }

      final supplierCount = supplierMap.keys.length;
      int successCount = 0;

      for (var entry in supplierMap.entries) {
        final sId = entry.key;
        final itemsForSupplier = entry.value;

        // compute subtotal for this supplier
        double subtotal = 0.0;
        List<int> itemsPayload = [];
        for (var pair in itemsForSupplier) {
          final cart = pair['cart'];
          final prod = pair['product'];
          final qty = cart['quantity'] ?? 1;
          final pid = cart['product'];
          // add product id qty times (backend currently expects flat list)
          for (int i = 0; i < qty; i++) itemsPayload.add(pid);
          if (prod != null && prod.containsKey('price')) {
            subtotal +=
                (double.tryParse(prod['price'].toString()) ?? 0.0) * qty;
          }
        }

        final deliveryPerSupplier =
            supplierCount > 0
                ? (_deliveryAmount / supplierCount)
                : _deliveryAmount;
        final totalForSupplier = subtotal + deliveryPerSupplier;

        final invoiceNumber =
            'INV${DateTime.now().millisecondsSinceEpoch}_${sId.toString()}';

        final orderBody = {
          'buyer': buyerId,
          'items': itemsPayload,
          'total_price': totalForSupplier.toStringAsFixed(2),
          'subtotal': subtotal.toStringAsFixed(2),
          'delivery_fee': deliveryPerSupplier.toStringAsFixed(2),
          'payment_method': _paymentMethod,
          'status': 'preparing',
          'invoice_number': invoiceNumber,
          'delivery_time': _deliveryTime.toIso8601String(),
          'geolocation': '${_location.latitude},${_location.longitude}',
        };
        // include supplier if known and integer
        if (sId != 'unknown' && sId != null) {
          orderBody['supplier'] = sId;
        }

        final response = await http.post(
          Uri.parse('${baseUrl}orders/'),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: json.encode(orderBody),
        );

        if (response.statusCode == 201 || response.statusCode == 200) {
          successCount += 1;
          // delete only the cart items that belonged to this supplier
          for (var pair in itemsForSupplier) {
            final cart = pair['cart'];
            final cartId = cart['id'];
            try {
              await http.delete(
                Uri.parse('${baseUrl}cart/$cartId/'),
                headers: {'Authorization': 'Bearer $token'},
              );
            } catch (e) {
              // ignore individual deletion errors
            }
          }
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Order failed for supplier $sId: ${response.body}'),
            ),
          );
        }
      }

      if (successCount > 0) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Order(s) completed!')));
        Navigator.pop(context);
        Navigator.pop(context);
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => CartScreen()),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Order error: $e')));
    } finally {
      setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Complete Payment'),
        elevation: 0,
        backgroundColor: const Color.fromARGB(0, 202, 167, 167),
        foregroundColor: Colors.black,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            elevation: 4,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Delivery Details',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  ListTile(
                    leading: Icon(
                      Icons.calendar_today,
                      color: Theme.of(context).primaryColor,
                    ),
                    title: Text('Delivery Time'),
                    subtitle: Text(
                      DateFormat('yyyy-MM-dd hh:mm a').format(_deliveryTime),
                    ),
                    trailing: TextButton(
                      onPressed: _changeDeliveryTime,
                      child: const Text('Change'),
                    ),
                  ),
                  const Divider(),
                  ListTile(
                    leading: Icon(
                      Icons.location_on,
                      color: Theme.of(context).primaryColor,
                    ),
                    title: Text('Deliver to'),
                    subtitle: Text(
                      'Lat: ${_location.latitude.toStringAsFixed(4)}, Lng: ${_location.longitude.toStringAsFixed(4)}',
                    ),
                    trailing: TextButton(
                      onPressed: _openMapScreen,
                      child: const Text('Set'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            elevation: 4,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Payment Method',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  ListTile(
                    leading: Icon(
                      Icons.payment,
                      color: Theme.of(context).primaryColor,
                    ),
                    title: Text(
                      _paymentMethod == "cod"
                          ? "Cash on Delivery"
                          : _paymentMethod == "card"
                          ? "Card"
                          : "Mobile Payment",
                    ),
                    trailing: TextButton(
                      onPressed: _showPaymentMethodDialog,
                      child: const Text('Change'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            elevation: 4,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Promo Code',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Enter promo code',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) => setState(() => _promoCode = v),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Card(
            elevation: 4,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Order Summary',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Subtotal'),
                      Text('IQD ${widget.totalPrice.toStringAsFixed(2)}'),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Delivery Fee'),
                      Text('IQD ${_deliveryAmount.toStringAsFixed(2)}'),
                    ],
                  ),
                  const Divider(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Total',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(
                        'IQD ${totalWithDelivery.toStringAsFixed(2)}',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: Theme.of(context).primaryColor,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 80),
        ],
      ),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.all(16.0),
        child: ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.green,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed:
              (_isSubmitting ||
                      _location.latitude == 0.0 ||
                      _location.longitude == 0.0)
                  ? null
                  : _submitOrder,
          child:
              _isSubmitting
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Text(
                    'Complete Order',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: Colors.white,
                    ),
                  ),
        ),
      ),
    );
  }
}
