import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'product.dart'; // Import your Product model
import 'order.dart'; // Import your Order model

class ApiService {
  final String baseUrl = 'https://v3ga0.ddns.net/api/';

  // Fetch token from SharedPreferences
  Future<String> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('token') ??
        ''; // Return empty string if token is not found
  }

  // Add this public method
  Future<String> getToken() async {
    return await _getToken();
  }

  // Login method
  Future<String> login(String username, String password) async {
    final response = await http.post(
      Uri.parse(baseUrl + 'token/'),
      headers: {'Content-Type': 'application/json'},
      body: json.encode({'username': username, 'password': password}),
    );

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      return data['access']; // Assuming 'access' is the token field in your response
    } else {
      throw Exception('Failed to log in');
    }
  }

  // Register a new buyer
  Future<Map<String, dynamic>> register(
    String username,
    String email,
    String password, {
    String? captchaPayload,
  }) async {
    final body = {
      'username': username,
      'email': email,
      'password': password,
      'password2': password,
    };

    if (captchaPayload != null) {
      body['captcha'] = captchaPayload;
    }

    final response = await http.post(
      Uri.parse(baseUrl + 'register/'),
      headers: {'Content-Type': 'application/json'},
      body: json.encode(body),
    );

    if (response.statusCode == 201) {
      return json.decode(response.body) as Map<String, dynamic>;
    } else {
      // Forward server error message for UI display
      throw Exception('Failed to register: ${response.body}');
    }
  }

  // Fetch Products
  Future<List<Product>> fetchProducts() async {
    final token = await _getToken(); // Get the token
    final response = await http.get(
      Uri.parse(baseUrl + 'products/'),
      headers: {'Authorization': 'Bearer $token'},
    );

    if (response.statusCode == 200) {
      final List<dynamic> data = json.decode(response.body);
      return data.map((product) => Product.fromJson(product)).toList();
    } else {
      throw Exception('Failed to load products');
    }
  }

  // Get current username info from Django users API /users
  Future<String?> getCurrentUsername() async {
    final token = await _getToken();
    if (token.isEmpty) return null;
    final response = await http.get(
      Uri.parse(baseUrl + 'users/'),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (response.statusCode == 200) {
      final decoded = json.decode(response.body);
      final userId = _getUserIdFromToken(token);
      if (userId != null) {
        if (decoded is List) {
          final user = decoded.firstWhere(
            (u) => u['id'] == userId,
            orElse: () => null,
          );
          return user != null ? user['username'] as String? : null;
        } else if (decoded is Map<String, dynamic>) {
          // If response is a single user object
          if (decoded['id'] == userId) {
            return decoded['username'] as String?;
          }
        }
      }
    }
    return null;
  }

  // Get current user info from Django users API
  Future<Map<String, dynamic>?> getCurrentUser() async {
    final token = await _getToken();
    if (token.isEmpty) return null;
    final response = await http.get(
      Uri.parse(baseUrl + 'profiles/'),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (response.statusCode == 200) {
      final List users = json.decode(response.body);
      // Try to decode user id from token to match the correct user
      final userId = _getUserIdFromToken(token);
      if (userId != null) {
        return users.firstWhere(
          (u) => u['id'] == userId,
          orElse: () => users.isNotEmpty ? users[0] : null,
        );
      }
      return users.isNotEmpty ? users[0] : null;
    }
    return null;
  }

  // --- Captcha / Altcha helpers ---
  /// Returns the full challenge URL for the captcha service
  String get captchaChallengeUrl => baseUrl + 'captcha/challenge/';

  /// Verify captcha/altcha payload on the server. Returns true if valid.
  Future<bool> verifyCaptchaPayload(String payload) async {
    final response = await http.post(
      Uri.parse(baseUrl + 'captcha/verify/'),
      headers: {'Content-Type': 'application/json'},
      body: json.encode({'payload': payload}),
    );

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      return data['valid'] == true;
    }
    return false;
  }

  // Fetch all users from Django users API
  Future<List<Map<String, dynamic>>> getAllUsers() async {
    final token = await _getToken();
    if (token.isEmpty) return [];
    final response = await http.get(
      Uri.parse(baseUrl + 'users/'),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (response.statusCode == 200) {
      final List users = json.decode(response.body);
      return List<Map<String, dynamic>>.from(users);
    }
    return [];
  }

  int? _getUserIdFromToken(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;
      final payload = parts[1];
      final normalized = base64.normalize(payload);
      final payloadMap = json.decode(utf8.decode(base64Url.decode(normalized)));
      if (payloadMap is Map && payloadMap.containsKey('user_id')) {
        return payloadMap['user_id'];
      }
    } catch (_) {}
    return null;
  }
}
