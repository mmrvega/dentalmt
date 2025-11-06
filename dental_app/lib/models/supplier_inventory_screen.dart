import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';

class SupplierInventoryScreen extends StatefulWidget {
  const SupplierInventoryScreen({super.key});

  @override
  State<SupplierInventoryScreen> createState() =>
      _SupplierInventoryScreenState();
}

class _SupplierInventoryScreenState extends State<SupplierInventoryScreen> {
  final ApiService apiService = ApiService();
  List<dynamic> inventory = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchInventory();
  }

  Future<String> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('token') ?? '';
  }

  Future<void> _fetchInventory() async {
    setState(() => isLoading = true);
    final token = await _getToken();
    final baseUrl = apiService.baseUrl;
    try {
      final resp = await http.get(
        Uri.parse('${baseUrl}supplierinventory/'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (resp.statusCode == 200) {
        setState(() {
          inventory = json.decode(resp.body) as List;
        });
      }
    } catch (e) {
      // ignore
    } finally {
      setState(() => isLoading = false);
    }
  }

  Future<void> _updateQuantity(int id, int newQty) async {
    final token = await _getToken();
    final baseUrl = apiService.baseUrl;
    try {
      final resp = await http.patch(
        Uri.parse('${baseUrl}supplierinventory/$id/'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({'quantity': newQty}),
      );
      if (resp.statusCode == 200) {
        await _fetchInventory();
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to update quantity')));
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Request error')));
    }
  }

  void _showEditDialog(Map item) {
    final qtyController = TextEditingController(text: '${item['quantity']}');
    showDialog(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text('Edit Quantity'),
            content: TextField(
              controller: qtyController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: 'Quantity'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () {
                  final newQty =
                      int.tryParse(qtyController.text) ?? item['quantity'];
                  Navigator.of(context).pop();
                  _updateQuantity(item['id'], newQty);
                },
                child: Text('Save'),
              ),
            ],
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Inventory')),
      body:
          isLoading
              ? Center(child: CircularProgressIndicator())
              : inventory.isEmpty
              ? Center(child: Text('No inventory found.'))
              : RefreshIndicator(
                onRefresh: _fetchInventory,
                child: ListView.builder(
                  itemCount: inventory.length,
                  itemBuilder: (context, idx) {
                    final item = inventory[idx];
                    final productName =
                        item['product_name'] ?? item['product'].toString();
                    final itemType = item['item_type'] ?? '';
                    final qty = item['quantity'] ?? 0;
                    final lastUpdated = item['last_updated'] ?? '';
                    return ListTile(
                      title: Text(productName),
                      subtitle: Text('$itemType • Qty: $qty'),
                      trailing: IconButton(
                        icon: Icon(Icons.edit),
                        onPressed: () => _showEditDialog(item),
                      ),
                    );
                  },
                ),
              ),
    );
  }
}
