import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';
import 'delivery_screen.dart';
import 'dart:developer' as devloper;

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
        filtered =
            fetchedNotifications
                .where((n) => n['notification_type'] == 'order')
                .toList();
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

    return Scaffold(
      appBar: AppBar(title: Text('Notifications')),
      body:
          isLoading
              ? Center(child: CircularProgressIndicator())
              : displayedNotifications.isEmpty
              ? Center(child: Text('No notifications yet.'))
              : ListView.builder(
                itemCount: displayedNotifications.length,
                itemBuilder: (context, idx) {
                  final notif = displayedNotifications[idx];
                  final isCourierOrder =
                      userType == 'courier' &&
                      notif['notification_type'] == 'pickup';
                  return GestureDetector(
                    onTap:
                        isCourierOrder
                            ? () {
                              final orderId = notif['order_id'];
                              if (orderId != null) {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder:
                                        (context) =>
                                            DeliveryScreen(orderId: orderId),
                                  ),
                                );
                              }
                            }
                            : null,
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
    );
  }
}
