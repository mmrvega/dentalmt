import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';

class OrderModel {
  final int id;
  final double totalPrice;
  final String paymentMethod;
  final String status;
  final String createdAt;
  final String invoiceNumber;
  final bool isReordered;
  final int buyer;
  final List<int> items;

  OrderModel({
    required this.id,
    required this.totalPrice,
    required this.paymentMethod,
    required this.status,
    required this.createdAt,
    required this.invoiceNumber,
    required this.isReordered,
    required this.buyer,
    required this.items,
  });

  factory OrderModel.fromJson(Map<String, dynamic> json) {
    return OrderModel(
      id: json['id'],
      totalPrice: double.tryParse(json['total_price'].toString()) ?? 0.0,
      paymentMethod: json['payment_method'],
      status: json['status'],
      createdAt: json['created_at'],
      invoiceNumber: json['invoice_number'],
      isReordered: json['is_reordered'],
      buyer: json['buyer'],
      items: List<int>.from(json['items']),
    );
  }
}

class OrderScreen extends StatefulWidget {
  @override
  _OrderScreenState createState() => _OrderScreenState();
}

class _OrderScreenState extends State<OrderScreen> {
  List<OrderModel> orders = [];
  bool isLoading = true;
  String? errorMsg;
  final ApiService apiService = ApiService();
  bool _isAdmin = false;

  @override
  void initState() {
    super.initState();
    _checkIfAdmin();
    fetchOrders();
  }

  Future<String> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('token') ?? '';
  }

  Future<void> _checkIfAdmin() async {
    final apiService = ApiService();
    final token = await _getToken();
    final baseUrl = apiService.baseUrl;
    final response = await http.get(
      Uri.parse('${baseUrl}users/'),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (response.statusCode == 200) {
      final userMap = json.decode(response.body);
      if (userMap['user_type'] == 'admin') {
        setState(() {
          _isAdmin = true;
        });
      }
    }
  }

  Future<void> fetchOrders() async {
    try {
      final token = await _getToken();
      final baseUrl = apiService.baseUrl;
      final response = await http.get(
        Uri.parse('${baseUrl}orders/'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        setState(() {
          orders = data.map((e) => OrderModel.fromJson(e)).toList();
          isLoading = false;
        });
      } else {
        setState(() {
          errorMsg = 'Failed to load orders';
          isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        errorMsg = 'Error: $e';
        isLoading = false;
      });
    }
  }

  Future<void> _deleteOrder(int orderId) async {
    final apiService = ApiService();
    final token = await _getToken();
    final baseUrl = apiService.baseUrl;
    final response = await http.delete(
      Uri.parse('${baseUrl}orders/$orderId/'),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (response.statusCode == 204 || response.statusCode == 200) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Order deleted')));
      setState(() {
        // Refresh orders list after deletion
      });
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to delete order')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return Scaffold(
        appBar: AppBar(title: Text('Orders')),
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (errorMsg != null) {
      return Scaffold(
        appBar: AppBar(title: Text('Orders')),
        body: Center(child: Text(errorMsg!)),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text('Orders')),
      body: _buildOrderList(orders),
    );
  }

  Widget _buildOrderList(List orders) {
    return ListView.builder(
      itemCount: orders.length,
      itemBuilder: (context, index) {
        final order = orders[index];
        return Card(
          margin: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: ListTile(
            title: Text('Order #${order.invoiceNumber}'),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Total: \$${order.totalPrice.toStringAsFixed(2)}'),
                Text('Status: ${order.status}'),
                Text('Payment: ${order.paymentMethod}'),
                Text('Created: ${order.createdAt}'),
                Text('Items: ${order.items.join(', ')}'),
              ],
            ),
            trailing:
                _isAdmin
                    ? IconButton(
                      icon: Icon(Icons.delete, color: Colors.red),
                      onPressed: () async {
                        await _deleteOrder(order.id);
                      },
                    )
                    : null,
          ),
        );
      },
    );
  }
}
