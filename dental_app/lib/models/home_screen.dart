import 'package:flutter/material.dart';
import 'product_screen.dart';
import 'order.dart';
import 'cart_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'login_screen.dart';
import 'package:flutter/services.dart';
import 'api_service.dart';
import 'users.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';
import 'support_screen.dart';
import 'delivery_screen.dart';
import 'notification_screen.dart';
import 'supplier_inventory_screen.dart';

class HomeScreen extends StatefulWidget {
  @override
  _HomeScreenState createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  UserModel? user;
  ProfileModel? profile;
  String? errorMsg;
  bool isCartEmpty = true;
  bool _hasNotifications = false;
  int _cartItemCount = 0;
 // const button_color = const Color.fromARGB(255, 11, 83, 143);
  final ApiService apiService = ApiService();

  @override
  void initState() {
    super.initState();
    _requestLocationPermission();
    _loadCurrentUser();
    _checkCartStatus();
    _checkNotifications();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
    });
  }

  Future<void> _requestLocationPermission() async {
    await Geolocator.requestPermission();
  }

  Future<String> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('token') ?? '';
  }

  Future<void> _checkCartStatus() async {
    try {
      final token = await _getToken();
      final baseUrl = apiService.baseUrl;
      final response = await http.get(
        Uri.parse('${baseUrl}cart/'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        int count = 0;
        for (var item in data) {
          count += (item['quantity'] ?? 0) as int;
        }
        if (mounted) {
          setState(() {
            isCartEmpty = data.isEmpty;
            _cartItemCount = count;
          });
        }
      } else {
        // Handle error if needed, maybe show a snackbar
      }
    } catch (e) {
      // Handle error if needed
    }
  }

  Future<void> _checkNotifications() async {
    try {
      final token = await _getToken();
      final baseUrl = apiService.baseUrl;

      // Fetch notifications, orders, and profile in parallel
      final responses = await Future.wait([
        http.get(
          Uri.parse('${baseUrl}notifications/'),
          headers: {'Authorization': 'Bearer $token'},
        ),
        http.get(
          Uri.parse('${baseUrl}orders/'),
          headers: {'Authorization': 'Bearer $token'},
        ),
        apiService.getCurrentUser(),
      ]);

      final notificationsResp = responses[0] as http.Response;
      final ordersResp = responses[1] as http.Response;
      final profileData = responses[2] as Map<String, dynamic>?;

      if (notificationsResp.statusCode == 200 && ordersResp.statusCode == 200) {
        final List notifications = json.decode(notificationsResp.body);
        final List orders = json.decode(ordersResp.body);
        final userType = profileData?['user_type'];

        List displayedNotifications = [];
        if (userType == 'courier') {
          final Map<int, String> orderStatusMap = {
            for (var o in orders) o['id']: o['status'],
          };
          displayedNotifications =
              notifications.where((notif) {
                if (notif['notification_type'] == 'order') {
                  final orderId = notif['order_id'];
                  return orderStatusMap[orderId] == 'pickingup';
                }
                return true; // Show other notification types like 'system'
              }).toList();
        } else {
          displayedNotifications = notifications;
        }

        if (mounted) {
          setState(() {
            _hasNotifications = displayedNotifications.isNotEmpty;
          });
        }
      }
    } catch (e) {}
  }

  Future<void> _loadCurrentUser() async {
    try {
      final token = await _getToken();
      // Use baseUrl from ApiService
      final baseUrl = apiService.baseUrl;
      final userResponse = await http.get(
        Uri.parse('${baseUrl}users/'),
        headers: {'Authorization': 'Bearer $token'},
      );
      UserModel? loadedUser;
      if (userResponse.statusCode == 200) {
        final userMap = json.decode(userResponse.body);
        loadedUser = UserModel.fromJson(userMap);
      }

      final profileResponse = await http.get(
        Uri.parse('${baseUrl}profiles/'),
        headers: {'Authorization': 'Bearer $token'},
      );
      ProfileModel? loadedProfile;
      if (profileResponse.statusCode == 200) {
        final profileMap = json.decode(profileResponse.body);
        if (profileMap is List && profileMap.isNotEmpty) {
          loadedProfile = ProfileModel.fromJson(profileMap[0]);
        } else if (profileMap is Map<String, dynamic>) {
          loadedProfile = ProfileModel.fromJson(profileMap);
        }
      }

      if (mounted) {
        setState(() {
          user = loadedUser;
          profile = loadedProfile;
          errorMsg = user == null ? 'المستخدم غير موجود أو رمز الوصول غير صحيح.' : null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          errorMsg = 'خطأ: $e';
        });
      }
    }
  }

  Future<void> _logout(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('token');
    await prefs.remove('username');
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    String usernameText;
    if (errorMsg != null) {
      usernameText = errorMsg!;
    } else if (user != null &&
        user!.username != null &&
        user!.username!.isNotEmpty) {
      usernameText = user!.username!;
    } else {
      usernameText = 'User';
    }

    String? profilePicUrl = profile?.profilePicture;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        automaticallyImplyLeading: false,
        title: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundImage:
                  profilePicUrl != null && profilePicUrl.isNotEmpty
                      ? NetworkImage(profilePicUrl)
                      : null,
              backgroundColor: Colors.grey[300],
              child:
                  (profilePicUrl == null || profilePicUrl.isEmpty)
                      ? const Icon(
                        Icons.account_circle,
                        size: 30,
                        color: Colors.grey,
                      )
                      : null,
            ),
            SizedBox(width: 10),
            Text(
              usernameText,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: errorMsg != null ? Colors.red : Colors.black87,
              ),
            ),
          ],
        ),
        actions: [
          Stack(
            children: [
              IconButton(
                icon: Icon(Icons.notifications, color: const Color.fromARGB(255, 16, 72, 118)),
                tooltip: 'الإشعارات',
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => NotificationScreen(),
                    ),
                  ).then((_) => _checkNotifications()); // Refresh on return
                },
              ),
              if (_hasNotifications)
                Positioned(
                  right: 11,
                  top: 11,
                  child: Container(
                    padding: EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: Colors.red,
                      shape: BoxShape.circle,
                    ),
                    constraints: BoxConstraints(minWidth: 8, minHeight: 8),
                  ),
                ),
            ],
          ),
          if (!isCartEmpty)
            Stack(
              children: [
                IconButton(
                  icon: Icon(Icons.shopping_cart, color: const Color.fromARGB(255, 16, 72, 118)),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => CartScreen()),
                    );
                  },
                ),
                Positioned(
                  right: 5,
                  top: 5,
                  child: Container(
                    padding: EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: Colors.red,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    constraints: BoxConstraints(minWidth: 16, minHeight: 16),
                    child: Text(
                      '$_cartItemCount',
                      style: TextStyle(color: Colors.white, fontSize: 10),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
          IconButton(
            icon: const Icon(Icons.logout, color:  Color.fromARGB(255, 16, 72, 118)),
            onPressed: () => _logout(context),
            tooltip: 'تسجيل خروج',
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: GridView.count(
          crossAxisCount: 2,
          crossAxisSpacing: 20,
          mainAxisSpacing: 20,
          // Build menu buttons depending on the current user's role.
          children: () {
            final List<Widget> menuItems = [];
            final String? userType = profile?.userType;
             // Buyer: View Products, Support
            if (userType == 'buyer' || userType == 'customer') {
              menuItems.add(
                _buildMenuButton(
                  context,
                  'المنتجات',
                  Icons.shopping_bag,
                  () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => ProductScreen()),
                    );
                  },
                ),
              );
              menuItems.add(
                _buildMenuButton(context, 'المساعدة', Icons.support_agent, () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => SupportScreen()),
                  );
                }),
              );
              return menuItems;
            }

            // Supplier: Inventory, View Orders, View Products, Support
            if (userType == 'supplier') {
              menuItems.add(
                _buildMenuButton(
                  context,
                  'المنتجات',
                  Icons.shopping_bag,
                  () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => ProductScreen()),
                    );
                  },
                ),
              );
              menuItems.add(
                _buildMenuButton(context, 'المخزن', Icons.inventory, () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => SupplierInventoryScreen(),
                    ),
                  );
                }),
              );
              menuItems.add(
                _buildMenuButton(context, 'عرض الطلبات', Icons.receipt, () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => OrderScreen()),
                  );
                }),
              );
              
              menuItems.add(
                _buildMenuButton(context, 'المساعدة', Icons.support_agent, () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => SupportScreen()),
                  );
                }),
              );
              return menuItems;
            }

           

            // Courier: Delivery, Support
            if (userType == 'courier') {
              menuItems.add(
                _buildMenuButton(context, 'طلبات التوصيل', Icons.local_shipping, () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => DeliveryScreen()),
                  );
                }),
              );
              menuItems.add(
                _buildMenuButton(context, 'المساعدة', Icons.support_agent, () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => SupportScreen()),
                  );
                }),
              );
              return menuItems;
            }

            // Fallback while profile is loading or for unknown roles: show View Products and Support
            
            return menuItems;
          }(),
        ),
      ),
    );
  }

  Widget _buildMenuButton(
    BuildContext context,
    String title,
    IconData icon,
    VoidCallback onPressed,
  ) {
    return Container(
      decoration: BoxDecoration(
        boxShadow: [
          BoxShadow(
            color: Colors.blue.withOpacity(0.2),
            spreadRadius: 2,
            blurRadius: 10,
            offset: Offset(0, 4), // changes position of shadow
          ),
        ],
      ),
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color.fromARGB(255, 16, 72, 118),
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          padding: EdgeInsets.all(24),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 50),
            SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }
}
