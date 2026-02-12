import 'package:dental_app/i18n.dart';
import 'package:flutter/material.dart';
import 'api_service.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:intl/intl.dart';

class AddProductScreen extends StatefulWidget {
  final int? supplierId;
  final String supplierName;
  // Optional productToEdit retained for edit support
  final dynamic productToEdit;

  AddProductScreen({
    required this.supplierId,
    required this.supplierName,
    this.productToEdit,
  });

  @override
  _AddProductScreenState createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  final _formKey = GlobalKey<FormState>();
  String name = '';
  String brand = '';
  String price = '';
  String? pickupDateTime; // New field
  String? expirationDate;
  String? imagePath;
  XFile? imageXFile;
  String quantity = '';
  bool isLoading = false;
  String? errorMsg;

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: ImageSource.gallery);
    if (pickedFile != null) {
      setState(() {
        imagePath = pickedFile.path;
        imageXFile = pickedFile;
      });
    }
  }

  Future<void> _pickPickupDateTime() async {
    DateTime? pickedDate = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime(2100),
    );
    if (pickedDate != null) {
      TimeOfDay? pickedTime = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.now(),
      );
      if (pickedTime != null) {
        final dt = DateTime(
          pickedDate.year,
          pickedDate.month,
          pickedDate.day,
          pickedTime.hour,
          pickedTime.minute,
        );
        setState(() {
          pickupDateTime = dt.toString();
        });
      }
    }
  }

  Future<void> _pickExpirationDate() async {
    DateTime? pickedDate = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (pickedDate != null) {
      setState(() {
        expirationDate = pickedDate.toIso8601String();
      });
    }
  }

  String? get formattedPickupDateTime {
    if (pickupDateTime == null) return null;
    try {
      final dt = DateTime.parse(pickupDateTime!);
      return DateFormat('yyyy-MM-dd HH:mm').format(dt);
    } catch (_) {
      return pickupDateTime;
    }
  }

  String? get formattedExpirationDate {
    if (expirationDate == null) return null;
    try {
      final dt = DateTime.parse(expirationDate!);
      return DateFormat('yyyy-MM-dd').format(dt);
    } catch (_) {
      return expirationDate;
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      isLoading = true;
      errorMsg = null;
    });
    _formKey.currentState!.save();

    try {
      final apiService = ApiService();
      final token = await apiService.getToken();
      final baseUrl = apiService.baseUrl;
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('${baseUrl}products/'),
      );
      request.headers['Authorization'] = 'Bearer $token';
      request.fields['name'] = name;
      request.fields['brand'] = brand;
      request.fields['price'] = price;
      request.fields['delivery_time'] = pickupDateTime ?? '';
      request.fields['expiration_date'] = expirationDate ?? '';
      request.fields['quantity'] = quantity;
      if (pickupDateTime != null) {
        request.fields['pickup_date_time'] = pickupDateTime!;
      }
      // Always send a supplier id, fallback to 1 if null (for admin)
      request.fields['supplier'] = (widget.supplierId ?? 1).toString();
      if (imageXFile != null) {
        if (kIsWeb) {
          final bytes = await imageXFile!.readAsBytes();
          request.files.add(
            http.MultipartFile.fromBytes(
              'image',
              bytes,
              filename: imageXFile!.name,
            ),
          );
        } else {
          request.files.add(
            await http.MultipartFile.fromPath('image', imageXFile!.path),
          );
        }
      }
      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      if (response.statusCode == 201) {
        Navigator.pop(context, true);
      } else {
        setState(() {
          errorMsg = 'Failed to add product: ${response.body}';
        });
      }
    } catch (e) {
      setState(() {
        errorMsg = 'Error: $e';
      });
    } finally {
      setState(() {
        isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          I18n.t('add_product'),
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Color.fromARGB(255, 16, 72, 118),
        elevation: 4,
      ),
      body: Center(
        child: Card(
          elevation: 8,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          margin: const EdgeInsets.all(24),
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Form(
              key: _formKey,
              child: ListView(
                shrinkWrap: true,
                children: [
                  if (errorMsg != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8.0),
                      child: Text(
                        errorMsg!,
                        style: TextStyle(
                          color: Colors.red,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  TextFormField(
                    decoration: InputDecoration(
                      labelText: I18n.t('Product_Name'),
                      prefixIcon: Icon(Icons.shopping_bag),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      filled: true,
                      fillColor: Colors.grey[100],
                    ),
                    validator:
                        (v) =>
                            v == null || v.isEmpty
                                ? I18n.t('Enter_product_name')
                                : null,
                    onSaved: (v) => name = v ?? '',
                  ),
                  SizedBox(height: 16),
                  TextFormField(
                    decoration: InputDecoration(
                      labelText: I18n.t('Brand'),
                      prefixIcon: Icon(Icons.branding_watermark),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      filled: true,
                      fillColor: Colors.grey[100],
                    ),
                    validator:
                        (v) => v == null || v.isEmpty ? I18n.t('Enter_brand') : null,
                    onSaved: (v) => brand = v ?? '',
                  ),
                  SizedBox(height: 16),
                  TextFormField(
                    decoration: InputDecoration(
                      labelText: I18n.t('Price') + ' (IQD)',
                      prefixIcon: Icon(Icons.attach_money),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      filled: true,
                      fillColor: Colors.grey[100],
                    ),
                    keyboardType: TextInputType.number,
                    validator:
                        (v) => v == null || v.isEmpty ? I18n.t('Enter_price') : null,
                    onSaved: (v) => price = v ?? '',
                  ),
                  SizedBox(height: 16),
                  TextFormField(
                    decoration: InputDecoration(
                      labelText: I18n.t('Quantity'),
                      prefixIcon: Icon(Icons.storage),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      filled: true,
                      fillColor: Colors.grey[100],
                    ),
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      if (v == null || v.isEmpty) return I18n.t('Enter_quantity');
                      final n = int.tryParse(v);
                      if (n == null || n < 0) return I18n.t('Enter_valid_quantity');
                      return null;
                    },
                    onSaved: (v) => quantity = v ?? '',
                  ),
                  SizedBox(height: 16),
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    tileColor: Colors.grey[100],
                    title: Text(
                      formattedExpirationDate == null
                          ? I18n.t('Select_expiration_date')
                          : 'Expires: ${formattedExpirationDate}',
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),
                    trailing: IconButton(
                      icon: Icon(
                        Icons.calendar_today,
                        color: Color.fromARGB(255, 16, 72, 118),
                      ),
                      onPressed: _pickExpirationDate,
                    ),
                  ),
                  SizedBox(height: 16),
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    tileColor: Colors.grey[100],
                    title: Text(
                      imagePath == null
                          ? I18n.t('No_image_selected')
                          : I18n.t('Image') + ': $imagePath',
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),
                    trailing: IconButton(
                      icon: Icon(
                        Icons.image,
                        color: Color.fromARGB(255, 16, 72, 118),
                      ),
                      onPressed: _pickImage,
                    ),
                  ),
                  SizedBox(height: 24),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Color.fromARGB(255, 16, 72, 118),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 4,
                    ),
                    onPressed: isLoading ? null : _submit,
                    child:
                        isLoading
                            ? CircularProgressIndicator(color: Colors.white)
                            : Text(
                              I18n.t('add_product'),
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 18,

                                color: const Color.fromARGB(255, 255, 255, 255),
                              ),
                            ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
