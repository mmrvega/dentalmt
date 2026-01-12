import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_service.dart';
import 'delivery_screen.dart';
import 'order.dart';
import 'dart:developer' as devloper;
import '../i18n.dart';

class NotificationScreen extends StatefulWidget {
  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  List notifications = [];
  List orders = [];
  bool isLoading = true;
  String? userType;
  int? currentUserId;
  int? currentuser;
  int? _supplierId;
  final ApiService apiService = ApiService();

  @override
  void initState() {
    super.initState();
    _initUserAndFetch();
  }

  Future<void> _initUserAndFetch() async {
    final profile = await apiService.getCurrentUser();
    setState(() {
      userType = profile?['user_type'];
      currentUserId = profile?['id'];
      currentuser = profile?['user'];
      _supplierId = profile?['supplier_profile'] ?? profile?['user'];
    });
    await _fetchNotifications();
  }

  Future<void> _fetchNotifications() async {
    final token = await apiService.getToken();
    final baseUrl = apiService.baseUrl;

    try {
      final responses = await Future.wait([
        http.get(
          Uri.parse('${baseUrl}notifications/'),
          headers: {'Authorization': 'Bearer $token'},
        ),
        http.get(
          Uri.parse('${baseUrl}orders/'),
          headers: {'Authorization': 'Bearer $token'},
        ),
      ]);

      final notificationsResp = responses[0];
      final ordersResp = responses[1];

      List fetchedNotifications = [];
      if (notificationsResp.statusCode == 200) {
        fetchedNotifications = json.decode(notificationsResp.body);
      }

      List fetchedOrders = [];
      if (ordersResp.statusCode == 200) {
        fetchedOrders = json.decode(ordersResp.body);
      }

      List filtered = [];

      if (userType == 'supplier') {
        // Only show order notifications that belong to orders assigned to this supplier
        if (_supplierId != null) {
          final int supplierId = _supplierId!;
          final supplierOrderIds = <int>{};

          for (var o in fetchedOrders) {
            try {
              final osupplier = o['supplier'];
              if (osupplier == null) continue;
              if (osupplier is int && osupplier == supplierId)
                supplierOrderIds.add(o['id']);
              else if (osupplier is Map &&
                  osupplier.containsKey('id') &&
                  osupplier['id'] == supplierId)
                supplierOrderIds.add(o['id']);
            } catch (_) {
              continue;
            }
          }

          filtered =
              fetchedNotifications.where((n) {
                if (n['notification_type'] != 'order') return false;
                final oid = n['order_id'];
                if (oid == null) return false;
                return supplierOrderIds.contains(oid);
              }).toList();
        } else {
          // fallback: if supplier id is unknown, try matching notifications addressed to this user
          try {
            filtered =
                fetchedNotifications
                    .where(
                      (n) =>
                          n['notification_type'] == 'order' &&
                          n['user'] == currentuser,
                    )
                    .toList();
          } catch (_) {
            filtered = [];
          }
        }
      } else if (userType == 'buyer') {
        filtered =
            fetchedNotifications
                .where(
                  (n) =>
                      n['notification_type'] == 'arrivel' &&
                      n['user'] == currentuser,
                )
                .toList();
        devloper.log('currentUserId: $currentUserId');
        devloper.log('Notification user: $currentuser');
      } else if (userType == 'courier') {
        filtered =
            fetchedNotifications
                .where((n) => n['notification_type'] == 'pickup')
                .toList();
      } else {
        filtered = [];
      }

      setState(() {
        notifications = filtered;
        orders = fetchedOrders;
        isLoading = false;
      });
    } catch (e) {
      devloper.log('Failed to fetch notifications: $e');
      setState(() {
        isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Filter notifications for couriers based on order status
    final Map<int, String> orderStatusMap = {
      for (var o in orders) o['id']: o['status'],
    };

    final List displayedNotifications =
        userType == 'courier'
            ? notifications.where((notif) {
              if (notif['notification_type'] == 'pickup') {
                final orderId = notif['order_id'];
                return orderStatusMap[orderId] == 'pickingup';
              }
              // Show non-order notifications like 'system'
              return true;
            }).toList()
            : notifications;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text(I18n.t('Notifications'))),
        body: isLoading
            ? Center(child: CircularProgressIndicator())
            : displayedNotifications.isEmpty
                ? Center(child: Text(I18n.t('No_notifications')))
                : ListView.builder(
                itemCount: displayedNotifications.length,
                itemBuilder: (context, idx) {
                  final notif = displayedNotifications[idx];
                  final isCourierOrder =
                      userType == 'courier' &&
                      notif['notification_type'] == 'pickup';

                  return GestureDetector(
                    onTap: () {
                      final orderId = notif['order_id'];
                      if (isCourierOrder) {
                        if (orderId != null) {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder:
                                  (context) => DeliveryScreen(orderId: orderId),
                            ),
                          );
                        }
                        return;
                      }

                      // For suppliers/buyers: navigate to Orders screen and highlight the specific order
                      if (orderId != null) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder:
                                (context) =>
                                    OrderScreen(initialOrderId: orderId),
                          ),
                        );
                      }
                    },
                    child: Container(
                      margin: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      padding: EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border:
                            isCourierOrder
                                ? Border(
                                  left: BorderSide(
                                    color: Colors.blueAccent,
                                    width: 5,
                                  ),
                                )
                                : null,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.grey.withOpacity(0.15),
                            blurRadius: 8,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            notif['title'] ?? '',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          ),
                          SizedBox(height: 8),
                          Text(
                            notif['message'] ?? '',
                            style: TextStyle(fontSize: 15),
                          ),
                          SizedBox(height: 8),
                          Text(
                            notif['created_at'] ?? '',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey[600],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
    ),
    );
  }
}
