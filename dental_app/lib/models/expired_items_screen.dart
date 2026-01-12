import 'package:flutter/material.dart';
import 'product.dart';
import 'edit_product_screen.dart';
import 'api_service.dart';
import '../i18n.dart';
class ExpiredItemsScreen extends StatefulWidget {
  final List<dynamic> products; // raw product maps

  const ExpiredItemsScreen({Key? key, required this.products})
    : super(key: key);

  @override
  State<ExpiredItemsScreen> createState() => _ExpiredItemsScreenState();
}

class _ExpiredItemsScreenState extends State<ExpiredItemsScreen> {
  final ApiService apiService = ApiService();
  late List<dynamic> products;
  bool isLoading = false;

  @override
  void initState() {
    super.initState();
    products = widget.products;
  }

  Future<void> _openEdit(dynamic p) async {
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
      // Remove from expired list if updated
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
return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
      appBar: AppBar(title: Text(I18n.t('Expired_items'))),
      body:
          isLoading
              ? Center(child: CircularProgressIndicator())
              : products.isEmpty
              ? Center(child: Text(I18n.t('No_products_found')))
              : ListView.builder(
                itemCount: products.length,
                itemBuilder: (context, idx) {
                  final p = products[idx];
                  final name = p['name'] ?? 'Unnamed';
                  final qty = p['quantity'] ?? 0;
                  final exp = p['expiration_date'] ?? '';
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
                      subtitle: Text(
                        '${I18n.t('quantity')}: $qty${exp != null && exp.toString().isNotEmpty ? ' • ${I18n.t('expires')}: $exp' : ''}',
                      ),
                      trailing: IconButton(
                        icon: Icon(Icons.edit),
                        onPressed: () => _openEdit(p),
                      ),
                    ),
                  );
                },
              ),
    ),
);
  }
}
