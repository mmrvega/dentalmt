import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:geolocator/geolocator.dart';
import 'dart:developer' as developer;

class DeliveryScreen extends StatefulWidget {
  @override
  State<DeliveryScreen> createState() => _DeliveryScreenState();
}

class _DeliveryScreenState extends State<DeliveryScreen> {
  List<dynamic> orders = [];
  Map<int, dynamic> users = {};
  Map<int, dynamic> products = {};
  bool isLoading = true;
  LatLng? _currentLocation;
  Map<String, dynamic>? _onTransitPackage;

  @override
  void initState() {
    super.initState();
    _getCurrentLocation();
    _fetchAll();
    _fetchCourierPackage();
  }

  Future<String> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('token') ?? '';
  }

  int currentUserId = 0;
  Future<void> _fetchAll() async {
    final apiService = ApiService();
    final token = await _getToken();
    final baseUrl = apiService.baseUrl;

    try {
      final ordersResp = await http.get(
        Uri.parse('${baseUrl}orders/'),
        headers: {'Authorization': 'Bearer $token'},
      );
      final productsResp = await http.get(
        Uri.parse('${baseUrl}products/'),
        headers: {'Authorization': 'Bearer $token'},
      );
      final usersResp = await http.get(
        Uri.parse('${baseUrl}users/'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (ordersResp.statusCode == 200 &&
          productsResp.statusCode == 200 &&
          usersResp.statusCode == 200) {
        final ordersList = json.decode(ordersResp.body) as List;
        final productsList = json.decode(productsResp.body) as List;
        final usersList = json.decode(usersResp.body);
        setState(() {
          currentUserId = usersList['id'];
          orders = ordersList;
          products = {for (var p in productsList) p['id']: p};
          users = {usersList['id']: usersList};
          isLoading = false;
        });
      } else {
        setState(() {
          isLoading = false;
        });
      }
    } catch (_) {
      setState(() {
        isLoading = false;
      });
    }
  }

  Future<void> _fetchCourierPackage() async {
    final token = await _getToken();
    final baseUrl = ApiService().baseUrl;
    final resp = await http.get(
      Uri.parse('${baseUrl}courier_package/'),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (resp.statusCode == 200) {
      final List data = json.decode(resp.body);
      final onTransit = data.firstWhere(
        (pkg) => pkg['status'] == 'on_transit',
        orElse: () => null,
      );
      setState(() {
        _onTransitPackage = onTransit;
      });
    }
  }

  Future<void> _createCourierPackage(
    int courierid,
    int orderId,
    String earning,
  ) async {
    final token = await _getToken();
    final baseUrl = ApiService().baseUrl;
    final resp = await http.post(
      Uri.parse('${baseUrl}courier_package/'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'courier': courierid,
        'order': orderId,
        'earning': earning,
        'status': 'on_transit',
      }),
    );
    if (resp.statusCode == 201 || resp.statusCode == 200) {
      await _fetchCourierPackage();
      setState(() {});
    }
  }

  Future<void> _markCourierPackageDelivered(
    int courierPackageId,
    int orderId,
  ) async {
    final token = await _getToken();
    final baseUrl = ApiService().baseUrl;
    // Update courier package status
    await http.patch(
      Uri.parse('${baseUrl}courier_package/$courierPackageId/'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'status': 'delivered'}),
    );
    // Update order status
    await http.patch(
      Uri.parse('${baseUrl}orders/$orderId/'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'status': 'delivered'}),
    );
    await _fetchCourierPackage();
    await _fetchAll();

    setState(() {});
  }

  List<dynamic> _getOrderProducts(order) {
    final itemIds = order['items'] as List;
    return itemIds.map((id) => products[id]).where((p) => p != null).toList();
  }

  String _getUsername(int userId) {
    final user = users[userId];
    return user != null ? user['username'] ?? 'Unknown' : 'Unknown';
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
        _currentLocation = LatLng(position.latitude, position.longitude);
      });
    } catch (e) {
      // Ignore errors, keep default location
    }
  }

  double _calculateDistance(LatLng origin, LatLng destination) {
    final Distance distance = Distance();
    return distance.as(LengthUnit.Kilometer, origin, destination);
  }

  LatLng _parseLatLng(String? geo) {
    if (geo == null || geo.isEmpty) return LatLng(0, 0);
    final parts = geo.split(',');
    if (parts.length != 2) return LatLng(0, 0);
    return LatLng(
      double.tryParse(parts[0]) ?? 0,
      double.tryParse(parts[1]) ?? 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    List<dynamic> sortedOrders = List.from(orders);
    if (_currentLocation != null) {
      sortedOrders.sort((a, b) {
        final LatLng aLatLng = _parseLatLng(a['geolocation']);
        final LatLng bLatLng = _parseLatLng(b['geolocation']);
        final double aDist = _calculateDistance(_currentLocation!, aLatLng);
        final double bDist = _calculateDistance(_currentLocation!, bLatLng);
        return aDist.compareTo(bDist);
      });
    }

    // If there is an on_transit package, show only that order
    if (_onTransitPackage != null) {
      final orderId = _onTransitPackage!['order'];
      final order = orders.firstWhere(
        (o) => o['id'] == orderId,
        orElse: () => null,
      );
      if (order != null) {
        final latLng = _parseLatLng(order['geolocation']);
        final orderProducts = _getOrderProducts(order);
        final username = order['buyer_name'] ?? 'Unknown';
        return Scaffold(
          appBar: AppBar(title: Text('Delivery Orders')),
          body: ListView(
            children: [
              // ...your card UI for this order...
              Container(
                margin: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.grey.withOpacity(0.18),
                      blurRadius: 12,
                      offset: Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header: User info
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          // Show buyer_picture if available, else fallback to initial, else show empty avatar if null
                          order['buyer_picture'] != null &&
                                  order['buyer_picture'].toString().isNotEmpty
                              ? CircleAvatar(
                                backgroundImage: NetworkImage(
                                  order['buyer_picture'],
                                ),
                                radius: 22,
                              )
                              : (order['buyer_picture'] == null
                                  ? CircleAvatar(
                                    backgroundColor: Colors.grey[300],
                                    radius: 22,
                                    child: Icon(
                                      Icons.person,
                                      color: Colors.grey[600],
                                    ),
                                  )
                                  : CircleAvatar(
                                    backgroundColor: Colors.blue[100],
                                    radius: 22,
                                    child:
                                        (order['buyer_name'] != null &&
                                                order['buyer_name']
                                                    .toString()
                                                    .isNotEmpty)
                                            ? Text(
                                              order['buyer_name'][0]
                                                  .toUpperCase(),
                                              style: TextStyle(
                                                color: Colors.blue[900],
                                                fontWeight: FontWeight.bold,
                                                fontSize: 20,
                                              ),
                                            )
                                            : Icon(
                                              Icons.person,
                                              color: Colors.grey[600],
                                            ),
                                  )),
                          SizedBox(width: 10),
                          // Show buyer_name or null if not present
                          Text(
                            order['buyer_name'] ?? 'null',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          Spacer(),
                          Text(
                            'Order #${order['id']}',
                            style: TextStyle(
                              color: Colors.grey[600],
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: Colors.grey[300]),
                    // Product images row
                    if (orderProducts.isNotEmpty)
                      Container(
                        height: 90,
                        margin: EdgeInsets.only(top: 8, bottom: 8),
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: EdgeInsets.symmetric(horizontal: 16),
                          itemCount: orderProducts.length,
                          separatorBuilder: (_, __) => SizedBox(width: 10),
                          itemBuilder: (context, i) {
                            final product = orderProducts[i];
                            return ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child:
                                  product['image'] != null
                                      ? Image.network(
                                        product['image'],
                                        width: 80,
                                        height: 80,
                                        fit: BoxFit.cover,
                                      )
                                      : Container(
                                        width: 80,
                                        height: 80,
                                        color: Colors.grey[200],
                                        child: Icon(
                                          Icons.image_not_supported,
                                          color: Colors.grey[400],
                                        ),
                                      ),
                            );
                          },
                        ),
                      ),
                    // Product names and prices
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ...orderProducts.map(
                            (product) => Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    product['name'] ?? '',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        'IQD ${product['price']}',
                                        style: TextStyle(
                                          color: Colors.green[700],
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      Container(
                                        margin: const EdgeInsets.symmetric(
                                          vertical: 2,
                                        ),
                                        height: 1,
                                        width: 80,
                                        color: Colors.grey[300],
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SizedBox(height: 8),
                          Divider(thickness: 1, color: Colors.grey[400]),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Total Price:',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              Text(
                                'IQD ${order['total_price']}',
                                style: TextStyle(
                                  color: Colors.blue[900],
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: 10),
                    // Map and Delivered button
                    if (order['geolocation'] != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: SizedBox(
                                height: 180,
                                child: FlutterMap(
                                  options: MapOptions(
                                    center: latLng,
                                    zoom: 13,
                                    interactiveFlags: InteractiveFlag.none,
                                  ),
                                  children: [
                                    TileLayer(
                                      urlTemplate:
                                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                    ),
                                    MarkerLayer(
                                      markers: [
                                        Marker(
                                          point: latLng,
                                          width: 50,
                                          height: 50,
                                          child: Icon(
                                            Icons.location_pin,
                                            color: Colors.red,
                                            size: 50,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            SizedBox(height: 10),
                            if (_currentLocation != null)
                              Text(
                                'Distance: ${_calculateDistance(_currentLocation!, latLng).toStringAsFixed(2)} km',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.blueGrey,
                                ),
                              ),
                            SizedBox(height: 10),
                            ElevatedButton.icon(
                              icon: Icon(Icons.check_circle),
                              label: Text('Delivered'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green,
                                minimumSize: Size(double.infinity, 44),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              onPressed:
                                  (_currentLocation != null &&
                                          _calculateDistance(
                                                _currentLocation!,
                                                latLng,
                                              ) <
                                              1)
                                      ? () async {
                                        await _markCourierPackageDelivered(
                                          _onTransitPackage!['id'],
                                          orderId,
                                        );
                                      }
                                      : null, // Disabled if distance >= 1km
                            ),
                          ],
                        ),
                      ),
                    SizedBox(height: 10),
                  ],
                ),
              ),
            ],
          ),
        );
      } else {
        return Scaffold(
          appBar: AppBar(title: Text('Delivery Orders')),
          body: Center(child: Text('No order found for your delivery.')),
        );
      }
    }

    // Otherwise, show all "preparing" orders
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Delivery Orders',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.blue,
        elevation: 0,
      ),
      body:
          isLoading
              ? Center(child: CircularProgressIndicator())
              : ListView.builder(
                itemCount: sortedOrders.length,
                itemBuilder: (context, idx) {
                  final order = sortedOrders[idx];
                  if (order['status'] != 'preparing') {
                    return SizedBox.shrink();
                  }
                  final buyerId = order['buyer'];
                  final username = order['buyer_name'] ?? 'Unknown';
                  final orderProducts = _getOrderProducts(order);
                  final geo = order['geolocation'];
                  final latLng = _parseLatLng(geo);

                  return Container(
                    margin: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.grey.withOpacity(0.18),
                          blurRadius: 12,
                          offset: Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header: User info
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              // Show buyer_picture if available, else fallback to initial
                              order['buyer_picture'] != null &&
                                      order['buyer_picture']
                                          .toString()
                                          .isNotEmpty
                                  ? CircleAvatar(
                                    backgroundImage: NetworkImage(
                                      order['buyer_picture'],
                                    ),
                                    radius: 22,
                                  )
                                  : CircleAvatar(
                                    backgroundColor: Colors.blue[100],
                                    radius: 22,
                                    child:
                                        (order['buyer_name'] != null &&
                                                order['buyer_name']
                                                    .toString()
                                                    .isNotEmpty)
                                            ? Text(
                                              order['buyer_name'][0]
                                                  .toUpperCase(),
                                              style: TextStyle(
                                                color: Colors.blue[900],
                                                fontWeight: FontWeight.bold,
                                                fontSize: 20,
                                              ),
                                            )
                                            : Icon(
                                              Icons.person,
                                              color: Colors.grey[600],
                                            ),
                                  ),
                              SizedBox(width: 10),
                              Text(
                                order['buyer_name'] ?? 'Unknown',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              Spacer(),
                              Text(
                                'Order #${order['id']}',
                                style: TextStyle(
                                  color: Colors.grey[600],
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Divider(height: 1, color: Colors.grey[300]),
                        // Product images row
                        if (orderProducts.isNotEmpty)
                          Container(
                            height: 90,
                            margin: EdgeInsets.only(top: 8, bottom: 8),
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              padding: EdgeInsets.symmetric(horizontal: 16),
                              itemCount: orderProducts.length,
                              separatorBuilder: (_, __) => SizedBox(width: 10),
                              itemBuilder: (context, i) {
                                final product = orderProducts[i];
                                return ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child:
                                      product['image'] != null
                                          ? Image.network(
                                            product['image'],
                                            width: 80,
                                            height: 80,
                                            fit: BoxFit.cover,
                                          )
                                          : Container(
                                            width: 80,
                                            height: 80,
                                            color: Colors.grey[200],
                                            child: Icon(
                                              Icons.image_not_supported,
                                              color: Colors.grey[400],
                                            ),
                                          ),
                                );
                              },
                            ),
                          ),
                        // Product names and prices
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ...orderProducts.map(
                                (product) => Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        product['name'] ?? '',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            'IQD ${product['price']}',
                                            style: TextStyle(
                                              color: Colors.green[700],
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          Container(
                                            margin: const EdgeInsets.symmetric(
                                              vertical: 2,
                                            ),
                                            height: 1,
                                            width: 80,
                                            color: Colors.grey[300],
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              SizedBox(height: 8),
                              Divider(thickness: 1, color: Colors.grey[400]),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Total Price:',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                                  Text(
                                    'IQD ${order['total_price']}',
                                    style: TextStyle(
                                      color: Colors.blue[900],
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: 10),
                        // Map and Deliver button
                        if (geo != null)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: SizedBox(
                                    height: 180,
                                    child: FlutterMap(
                                      options: MapOptions(
                                        center: latLng,
                                        zoom: 13,
                                        interactiveFlags: InteractiveFlag.none,
                                      ),
                                      children: [
                                        TileLayer(
                                          urlTemplate:
                                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                        ),
                                        MarkerLayer(
                                          markers: [
                                            Marker(
                                              point: latLng,
                                              width: 50,
                                              height: 50,
                                              child: Icon(
                                                Icons.location_pin,
                                                color: Colors.red,
                                                size: 50,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                SizedBox(height: 10),
                                if (_currentLocation != null)
                                  Text(
                                    'Distance: ${_calculateDistance(_currentLocation!, latLng).toStringAsFixed(2)} km',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.blueGrey,
                                    ),
                                  ),
                                SizedBox(height: 10),
                                ElevatedButton.icon(
                                  icon: Icon(Icons.delivery_dining),
                                  label: Text('Deliver'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.green,
                                    minimumSize: Size(double.infinity, 44),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  onPressed: () async {
                                    await _createCourierPackage(
                                      currentUserId,
                                      order['id'],
                                      order['delivery_fee'].toString(),
                                    );
                                    await _fetchAll();
                                    await _fetchCourierPackage();
                                    //add google maps here so so ican open googe maps with this  url https://www.google.com/maps/dir/origin/ditination
                                    final originLat =
                                        _currentLocation!.latitude;
                                    final originLng =
                                        _currentLocation!.longitude;
                                    final destinationLat = latLng.latitude;
                                    final destinationLng = latLng.longitude;
                                    final url =
                                        'https://www.google.com/maps/dir/$originLat,$originLng/$destinationLat,$destinationLng';

                                    await launchUrl(Uri.parse(url));
                                  },
                                ),
                              ],
                            ),
                          ),
                        SizedBox(height: 10),
                      ],
                    ),
                  );
                },
              ),
    );
  }
}
