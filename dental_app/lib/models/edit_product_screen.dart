import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:intl/intl.dart';
import 'api_service.dart';
import 'product.dart';

class AddProductScreen extends StatefulWidget {
  final int? supplierId;
  final String supplierName;
  final Product? productToEdit;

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
  String quantity = '';
  String location = '';
  String? pickupDateTime;
  String? expirationDate;
  String? imagePath;
  File? imageFile;
  bool isLoading = false;
  String? errorMsg;

  @override
  void initState() {
    super.initState();
    if (widget.productToEdit != null) {
      final product = widget.productToEdit!;
      name = product.name;
      brand = product.brand;
      price = product.price.toString();
      quantity = product.quantity?.toString() ?? '';
      pickupDateTime = product.deliveryTime;
      expirationDate = product.expirationDate;
      imagePath = product.image; // Set to old image URL by default
      imageFile = null;
    }
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: ImageSource.gallery);
    if (pickedFile != null) {
      setState(() {
        imagePath = pickedFile.path;
        imageFile = File(pickedFile.path);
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
    DateTime initial = DateTime.now();
    if (expirationDate != null) {
      try {
        initial = DateTime.parse(expirationDate!);
      } catch (_) {}
    }
    DateTime? pickedDate = await showDatePicker(
      context: context,
      initialDate: initial,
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
      final isEdit = widget.productToEdit != null;
      final url =
          isEdit
              ? Uri.parse('${baseUrl}products/${widget.productToEdit!.id}/')
              : Uri.parse('${baseUrl}products/');
      final request = http.MultipartRequest(isEdit ? 'PUT' : 'POST', url);
      request.headers['Authorization'] = 'Bearer $token';
      request.fields['name'] = name;
      request.fields['brand'] = brand;
      request.fields['price'] = price;
      request.fields['delivery_time'] = pickupDateTime ?? '';
      if (pickupDateTime != null) {
        request.fields['pickup_date_time'] = pickupDateTime!;
      }
      // include expiration date if present
      request.fields['expiration_date'] = expirationDate ?? '';
      // Always send a supplier id, fallback to widget.supplierId or 1 for admin
      final supplierIdToSend = widget.supplierId ?? 1;
      request.fields['supplier'] = supplierIdToSend.toString();
      // send quantity (fallback to 0 if empty)
      request.fields['quantity'] = quantity.isNotEmpty ? quantity : '0';

      // Always send an image: if user picked a new one, use it, else use the old image URL
      if (imageFile != null) {
        request.files.add(
          await http.MultipartFile.fromPath('image', imageFile!.path),
        );
      } else if (imagePath != null &&
          imagePath!.isNotEmpty &&
          imagePath!.startsWith('http')) {
        // Download the image from the URL and re-upload it
        final response = await http.get(Uri.parse(imagePath!));
          if (response.statusCode == 200) {
            if (kIsWeb) {
              // On web we cannot write to a temp file; attach bytes directly
              request.files.add(
                http.MultipartFile.fromBytes(
                  'image',
                  response.bodyBytes,
                  filename: 'image_${DateTime.now().millisecondsSinceEpoch}.jpg',
                ),
              );
            } else {
              final tempDir = Directory.systemTemp;
              final tempFile = File(
                '${tempDir.path}/temp_image_${DateTime.now().millisecondsSinceEpoch}.jpg',
              );
              await tempFile.writeAsBytes(response.bodyBytes);
              request.files.add(
                await http.MultipartFile.fromPath('image', tempFile.path),
              );
            }
          }
      }
      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      if (response.statusCode == 201 || response.statusCode == 200) {
        Navigator.pop(context, true);
      } else {
        setState(() {
          errorMsg =
              'Failed to ${isEdit ? 'edit' : 'add'} product: ${response.body}';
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
          widget.productToEdit != null ? 'Edit Product' : 'Add Product',
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: ListView(
            children: [
              if (errorMsg != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8.0),
                  child: Text(errorMsg!, style: TextStyle(color: Colors.red)),
                ),
              TextFormField(
                initialValue: name,
                decoration: InputDecoration(labelText: 'Product Name'),
                validator:
                    (v) => v == null || v.isEmpty ? 'Enter product name' : null,
                onSaved: (v) => name = v ?? '',
              ),
              SizedBox(height: 12),
              TextFormField(
                initialValue: brand,
                decoration: InputDecoration(labelText: 'Brand'),
                validator: (v) => v == null || v.isEmpty ? 'Enter brand' : null,
                onSaved: (v) => brand = v ?? '',
              ),
              SizedBox(height: 12),
              TextFormField(
                initialValue: price,
                decoration: InputDecoration(labelText: 'Price (IQD)'),
                keyboardType: TextInputType.number,
                validator: (v) => v == null || v.isEmpty ? 'Enter price' : null,
                onSaved: (v) => price = v ?? '',
              ),
              SizedBox(height: 12),
              TextFormField(
                initialValue: quantity,
                decoration: InputDecoration(labelText: 'Quantity'),
                keyboardType: TextInputType.number,
                validator:
                    (v) => v == null || v.isEmpty ? 'Enter quantity' : null,
                onSaved: (v) => quantity = v ?? '',
              ),
              SizedBox(height: 12),
              ListTile(
                title: Text(
                  formattedExpirationDate == null
                      ? 'Select Expiration Date'
                      : 'Expires: ${formattedExpirationDate}',
                ),
                trailing: Icon(Icons.calendar_today),
                onTap: _pickExpirationDate,
              ),
              SizedBox(height: 12),
              ListTile(
                title:
                    imageFile != null
                        ? Text('Image: ${imageFile!.path}')
                        : (imagePath != null && imagePath!.isNotEmpty
                            ? Row(
                              children: [
                                Image.network(
                                  imagePath!,
                                  height: 40,
                                  width: 40,
                                  fit: BoxFit.cover,
                                  errorBuilder:
                                      (context, error, stackTrace) =>
                                          const Icon(
                                            Icons.broken_image,
                                            size: 40,
                                          ),
                                ),
                                const SizedBox(width: 8),
                                Text('Current image'),
                              ],
                            )
                            : Text('No image selected')),
                trailing: IconButton(
                  icon: Icon(Icons.image),
                  onPressed: _pickImage,
                ),
              ),
              SizedBox(height: 12),
              SizedBox(height: 24),
              ElevatedButton(
                onPressed: isLoading ? null : _submit,
                child:
                    isLoading
                        ? CircularProgressIndicator(color: Colors.white)
                        : Text(
                          widget.productToEdit != null
                              ? 'Save Changes'
                              : 'Add Product',
                        ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
