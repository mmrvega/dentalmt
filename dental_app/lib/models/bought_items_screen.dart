import 'package:flutter/material.dart';
import 'product.dart';
import 'api_service.dart';
import 'edit_product_screen.dart';

class BoughtItemsScreen extends StatefulWidget {
  final List<dynamic> products; // raw product maps

  const BoughtItemsScreen({Key? key, required this.products}) : super(key: key);

  @override
  State<BoughtItemsScreen> createState() => _BoughtItemsScreenState();
}

class _BoughtItemsScreenState extends State<BoughtItemsScreen> {
  final ApiService apiService = ApiService();
  late List<dynamic> products;
  bool isLoading = false;

  @override
  void initState() {
    super.initState();
    products = widget.products;
  }

  Future<void> _openEdit(dynamic p) async {
    // Reuse AddProductScreen for editing
    Product? prod;
    try {
      prod = Product.fromJson(Map<String, dynamic>.from(p));
    } catch (_) {
      prod = null;
    }

    final supplierId = p['supplier'] is int ? p['supplier'] as int : null;
    final supplierName = p['supplier_name']?.toString() ?? '';

    final res = await Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (context) => AddProductScreen(
              supplierId: supplierId,
              supplierName: supplierName,
              productToEdit: prod,
            ),
      ),
    );

    if (res == true) {
      // Optionally update UI: remove or refresh
      setState(() {
        products.removeWhere(
          (item) => (item['id'] ?? item['pk']) == (p['id'] ?? p['pk']),
        );
      });
      if (products.isEmpty) Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalBought = products.fold<int>(
      0,
      (acc, p) =>
          acc +
          ((p['bought_items'] is int)
              ? p['bought_items'] as int
              : (int.tryParse((p['bought_items'] ?? '0').toString()) ?? 0)),
    );

    return Scaffold(
      appBar: AppBar(title: Text('Bought items ($totalBought)')),
      body:
          isLoading
              ? Center(child: CircularProgressIndicator())
              : products.isEmpty
              ? Center(child: Text('No bought items'))
              : ListView.builder(
                itemCount: products.length,
                itemBuilder: (context, idx) {
                  final p = products[idx];
                  final name = p['name'] ?? 'Unnamed';
                  final qty = p['quantity'] ?? 0;
                  final bought =
                      (p['bought_items'] is int)
                          ? p['bought_items'] as int
                          : (int.tryParse(
                                (p['bought_items'] ?? '0').toString(),
                              ) ??
                              0);
                  final image = p['image'] ?? '';
                  return Card(
                    margin: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: ListTile(
                      leading:
                          image != null && image.toString().isNotEmpty
                              ? Image.network(
                                image.toString(),
                                width: 56,
                                height: 56,
                                fit: BoxFit.cover,
                                errorBuilder:
                                    (c, e, s) => Icon(Icons.broken_image),
                              )
                              : Container(
                                width: 56,
                                height: 56,
                                color: Colors.grey[200],
                                child: Icon(Icons.image),
                              ),
                      title: Text(name.toString()),
                      subtitle: Text('Qty: $qty • Bought: $bought'),
                      trailing: IconButton(
                        icon: Icon(Icons.edit),
                        onPressed: () => _openEdit(p),
                      ),
                    ),
                  );
                },
              ),
    );
  }
}
