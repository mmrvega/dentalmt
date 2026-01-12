import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';
import '../i18n.dart';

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
  final int? supplier;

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
    required this.supplier,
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
      supplier:
          json.containsKey('supplier')
              ? (json['supplier'] is int
                  ? json['supplier'] as int
                  : (json['supplier'] is Map
                      ? json['supplier']['id'] as int?
                      : null))
              : null,
    );
  }
}

class OrderScreen extends StatefulWidget {
  final int? initialOrderId;

  OrderScreen({this.initialOrderId});

  @override
  _OrderScreenState createState() => _OrderScreenState();
}

class _OrderScreenState extends State<OrderScreen> {
  List<OrderModel> orders = [];
  bool isLoading = true;
  String? errorMsg;
  final ApiService apiService = ApiService();
  bool _isAdmin = false;
  bool _isSupplier = false;
  int? _supplierId;
  Map<int, String> _productNames = {};
  Map<int, String> _productImages = {};
  // When true, the screen should show only the initialOrderId (if found)
  bool _singleOrderMode = false;
  String? _singleOrderTitle;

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
    // also check if supplier via profile
    try {
      final profile = await apiService.getCurrentUser();
      if (profile != null && profile['user_type'] == 'supplier') {
        setState(() {
          _isSupplier = true;
          _supplierId = profile['supplier_profile'] ?? profile['user'];
        });
      }
    } catch (e) {
      // ignore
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
        List<OrderModel> fetched =
            data.map((e) => OrderModel.fromJson(e)).toList();

        // if supplier, first try to filter by order.supplier (server-side)
        if (_isSupplier && _supplierId != null) {
          // If API included 'supplier' on orders, prefer server-side filtering
          if (fetched.any((o) => o.supplier != null)) {
            fetched = fetched.where((o) => o.supplier == _supplierId).toList();
          } else {
            // fallback: fetch supplier products and filter orders that contain supplier's products
            try {
              final prodResp = await http.get(
                Uri.parse('${baseUrl}products/?supplier=${_supplierId}'),
                headers: {'Authorization': 'Bearer $token'},
              );
              if (prodResp.statusCode == 200) {
                final List<dynamic> prodData = json.decode(prodResp.body);
                final supplierProductIds =
                    prodData.map<int>((p) => p['id'] as int).toSet();
                fetched =
                    fetched
                        .where(
                          (o) => o.items.any(
                            (it) => supplierProductIds.contains(it),
                          ),
                        )
                        .toList();
                // Also build product name cache for supplier products
                try {
                  for (var p in prodData) {
                    final pid = p['id'] as int;
                    final pname =
                        p['name'] ?? p['product_name'] ?? p['title'] ?? '';
                    _productNames[pid] = pname.toString();
                  }
                } catch (e) {
                  // ignore
                }
              }
            } catch (e) {
              // ignore and show no orders
              fetched = [];
            }
          }
        }

        // For any item ids not in our cache, fetch product details to get names
        try {
          final missingIds = <int>{};
          for (var o in fetched) {
            for (var id in o.items) {
              if (!_productNames.containsKey(id)) missingIds.add(id);
            }
          }
          for (var mid in missingIds) {
            try {
              final prodResp = await http.get(
                Uri.parse('${baseUrl}products/$mid/'),
                headers: {'Authorization': 'Bearer $token'},
              );
              if (prodResp.statusCode == 200) {
                final pd = json.decode(prodResp.body);
                _productNames[mid] =
                    (pd['name'] ?? pd['product_name'] ?? '').toString();
                // cache image if available
                if (pd.containsKey('image') && pd['image'] != null) {
                  _productImages[mid] = pd['image'].toString();
                }
              }
            } catch (e) {
              // ignore individual failures
            }
          }
        } catch (e) {
          // ignore
        }

        setState(() {
          // If opened with an initialOrderId (from a notification), prefer showing only that order
          if (widget.initialOrderId != null) {
            final matches =
                fetched.where((o) => o.id == widget.initialOrderId).toList();
            if (matches.isNotEmpty) {
              orders = matches;
              _singleOrderMode = true;
              _singleOrderTitle = '${I18n.t('Order')} #${matches.first.invoiceNumber}';
            } else {
              // fallback to normal list if not found
              orders = fetched;
            }
          } else {
            orders = fetched;
          }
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

  Future<void> _acceptOrder(int orderId) async {
    final token = await _getToken();
    final baseUrl = apiService.baseUrl;
    try {
      final resp = await http.patch(
        Uri.parse('${baseUrl}orders/$orderId/'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({'status': 'pickingup'}),
      );
      if (resp.statusCode == 200) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(I18n.t('Order_accepted'))));
        await fetchOrders();
      } else {
        // Try to extract a helpful error message from the server response
        String reason = resp.body;
        try {
          final Map<String, dynamic> jb = json.decode(resp.body);
          if (jb.containsKey('detail')) {
            reason = jb['detail'].toString();
          } else if (jb.containsKey('message')) {
            reason = jb['message'].toString();
          } else {
            // Join other string fields if present
            reason = jb.values
                .where((v) => v is String)
                .map((v) => v.toString())
                .join(' ');
            if (reason.trim().isEmpty) reason = resp.body;
          }
        } catch (e) {
          // Non-JSON response; keep raw body
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${I18n.t('Failed_to_accept_order')}: $reason')),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(I18n.t('Request_error'))));
    }
  }

  Future<void> _declineOrder(int orderId) async {
    final token = await _getToken();
    final baseUrl = apiService.baseUrl;
    try {
      final resp = await http.patch(
        Uri.parse('${baseUrl}orders/$orderId/'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({'status': 'declined'}),
      );
      if (resp.statusCode == 200) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(I18n.t('Order_declined'))));
        await fetchOrders();
      } else {
        String reason = resp.body;
        try {
          final Map<String, dynamic> jb = json.decode(resp.body);
          if (jb.containsKey('detail')) {
            reason = jb['detail'].toString();
          } else if (jb.containsKey('message')) {
            reason = jb['message'].toString();
          } else {
            reason = jb.values
                .where((v) => v is String)
                .map((v) => v.toString())
                .join(' ');
            if (reason.trim().isEmpty) reason = resp.body;
          }
        } catch (e) {}

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${I18n.t('Failed_to_decline_order')}: $reason')),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(I18n.t('Request_error'))));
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
      ).showSnackBar(SnackBar(content: Text(I18n.t('Order_deleted'))));
      setState(() {
        // Refresh orders list after deletion
      });
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(I18n.t('Failed_to_delete_order'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: Text(I18n.t('Orders'))),
          body: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    if (errorMsg != null) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: Text(I18n.t('Orders'))),
          body: Center(child: Text(errorMsg!)),
        ),
      );
    }
    if (_singleOrderMode) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: Text(_singleOrderTitle ?? I18n.t('Order'))),
          body: isLoading
              ? Center(child: CircularProgressIndicator())
              : orders.isEmpty
                  ? Center(child: Text(I18n.t('Order_not_found')))
                  : _buildOrderList(orders),
        ),
      );
    }

    final preparing = orders.where((o) => o.status == 'preparing').toList();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text(I18n.t('Preparing_Orders'))),
        body: isLoading
            ? Center(child: CircularProgressIndicator())
            : preparing.isEmpty
                ? Center(child: Text(I18n.t('No_preparing_orders')))
                : _buildOrderList(preparing),
      ),
    );
  }

  void _showOrdersDialog(List<OrderModel> items, String title) {
    showDialog(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(title),
            content: Container(
              width: double.maxFinite,
              child:
                  items.isEmpty
                      ? Text(I18n.t('No_orders'))
                      : SizedBox(
                        height: 400,
                        child: ListView.builder(
                          itemCount: items.length,
                          itemBuilder: (context, idx) {
                            final o = items[idx];
                            return ListTile(
                              title: Text('${I18n.t('Order')} #${o.invoiceNumber}'),
                              subtitle: Text(
                                '${I18n.t('Total')}: \$${o.totalPrice.toStringAsFixed(2)} • ${I18n.t('Status')}: ${o.status}',
                              ),
                            );
                          },
                        ),
                      ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(I18n.t('Close')),
              ),
            ],
          ),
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
            title: Text(
              '${I18n.t('Order')} ID: ${order.id} \n • ${I18n.t('Items')}: ${order.items.map((id) => _productNames.containsKey(id) ? _productNames[id] : id.toString()).join(', ')}',
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(height: 8),
                // Show product images inline (horizontal scroll)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children:
                        order.items.map<Widget>((pid) {
                          final img =
                              _productImages.containsKey(pid)
                                  ? _productImages[pid]
                                  : null;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8.0),
                            child:
                                img != null && img.isNotEmpty
                                    ? Image.network(
                                      img,
                                      width: 96,
                                      height: 96,
                                      fit: BoxFit.cover,
                                      errorBuilder:
                                          (c, e, s) => Container(
                                            width: 56,
                                            height: 56,
                                            color: Colors.grey[200],
                                            child: Icon(
                                              Icons.broken_image,
                                              size: 24,
                                            ),
                                          ),
                                    )
                                    : Container(
                                      width: 56,
                                      height: 56,
                                      color: Colors.grey[200],
                                      child: Icon(Icons.image, size: 24),
                                    ),
                          );
                        }).toList(),
                  ),
                ),
                Text('${I18n.t('Total')}: \$${order.totalPrice.toStringAsFixed(2)}'),
                Text('${I18n.t('Status')}: ${order.status}'),
                Text('${I18n.t('Payment')}: ${order.paymentMethod}'),
                Text('${I18n.t('Created')}: ${order.createdAt}'),
                Text('${I18n.t('Order')} #${order.invoiceNumber}'),
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_isAdmin)
                  IconButton(
                    icon: Icon(Icons.delete, color: Colors.red),
                    onPressed: () async {
                      await _deleteOrder(order.id);
                    },
                  ),
                if (_isSupplier) ...[
                  // show Accept/Decline buttons for suppliers when order is not already picking up or declined
                  if (order.status != 'pickingup' && order.status != 'declined')
                    TextButton(
                      onPressed: () async {
                        await _acceptOrder(order.id);
                      },
                      child: Text(I18n.t('Accept')),
                    ),
                  if (order.status != 'declined')
                    TextButton(
                      onPressed: () async {
                        await _declineOrder(order.id);
                      },
                      child: Text(
                        I18n.t('Decline'),
                        style: TextStyle(color: Colors.red),
                      ),
                    ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
