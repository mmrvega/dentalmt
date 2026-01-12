import 'package:dental_app/i18n.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../i18n.dart';
class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  // A GlobalKey is used to identify the Form and validate its content.
  final _formKey = GlobalKey<FormState>();

  // Controllers to get the text from the form fields.
  final _subjectController = TextEditingController();
  final _messageController = TextEditingController();

  bool _isLoading = false;

  @override
  void dispose() {
    _subjectController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<String> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('token') ?? '';
  }

  Future<int?> _getCurrentUserId() async {
    final apiService = ApiService();
    final token = await _getToken();
    final baseUrl = apiService.baseUrl;
    final userResponse = await http.get(
      Uri.parse('${baseUrl}users/'),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (userResponse.statusCode == 200) {
      final userMap = json.decode(userResponse.body);
      return userMap['id'] as int?;
    }
    return null;
  }

  // This function simulates the API call to submit the support ticket.
  // In a real application, you would replace this with an actual
  // HTTP POST request to your backend API.

  Future<void> _submitTicket() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);
    _formKey.currentState!.save();

    final apiService = ApiService();
    final token = await _getToken();
    final baseUrl = apiService.baseUrl;
    final userId = await _getCurrentUserId();

    try {
      final response = await http.post(
        Uri.parse('${baseUrl}support_tickets/'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'user': userId,
          'subject': _subjectController.text,
          'message': _messageController.text,
          'status': 'open',
        }),
      );
      if (response.statusCode == 201 || response.statusCode == 200) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Support ticket submitted!')));
        Navigator.pop(context);
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed: ${response.body}')));
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      setState(() => _isLoading = false);
    }
  }

  // A helper function to show a brief message at the bottom of the screen.
  void _showSnackBar(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _goToTicketsScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => SupportTicketsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("اتصل بالدعم"),
        backgroundColor: const Color.fromARGB(255, 141, 183, 255),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Text(
                'الرجاء ملئ الحقل لارسال مشكلتك للدعم الفني.',
                style: TextStyle(fontSize: 16.0, color: Colors.black54),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24.0),
              TextFormField(
                controller: _subjectController,
                decoration: InputDecoration(
                  labelText: 'الموضوع',
                  hintText: 'مثال: مشكلة في تسجيل الدخول',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12.0),
                  ),
                  filled: true,
                  fillColor: Colors.grey[100],
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'الرجاء إدخال موضوع.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16.0),
              TextFormField(
                controller: _messageController,
                maxLines: 6,
                decoration: InputDecoration(
                  labelText: 'الرسالة',
                  hintText: 'صف مشكلتك بالتفصيل...',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12.0),
                  ),
                  filled: true,
                  fillColor: Colors.grey[100],
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'الرجاء إدخال الرسالة.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 24.0),
              _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : ElevatedButton(
                    onPressed: _submitTicket,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16.0),
                      backgroundColor: Colors.blueAccent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12.0),
                      ),
                    ),
                    child: const Text(
                      'ارسال التذكرة',
                      style: TextStyle(
                        fontSize: 18.0,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _goToTicketsScreen,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14.0),
                  backgroundColor: Colors.grey[700],
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12.0),
                  ),
                ),
                child: const Text(
                  'مراجعة تذاكر الدعم الفني الخاصة بي',
                  style: TextStyle(fontSize: 16.0, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// New screen to show support tickets
class SupportTicketsScreen extends StatefulWidget {
  @override
  State<SupportTicketsScreen> createState() => _SupportTicketsScreenState();
}

class _SupportTicketsScreenState extends State<SupportTicketsScreen> {
  List<dynamic> tickets = [];
  bool isLoading = true;

  Future<String> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('token') ?? '';
  }

  Future<void> _fetchTickets() async {
    final apiService = ApiService();
    final token = await _getToken();
    final baseUrl = apiService.baseUrl;
    try {
      final response = await http.get(
        Uri.parse('${baseUrl}support_tickets/'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        setState(() {
          tickets = json.decode(response.body) as List;
          isLoading = false;
        });
      } else {
        setState(() {
          tickets = [];
          isLoading = false;
        });
      }
    } catch (_) {
      setState(() {
        tickets = [];
        isLoading = false;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _fetchTickets();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('تذاكر الدعم الفني الخاصة بي')),
      body:
          isLoading
              ? Center(child: CircularProgressIndicator())
              : tickets.isEmpty
              ? Center(child: Text('لاتوجد تذكرة.'))
              : ListView.builder(
                itemCount: tickets.length,
                itemBuilder: (context, index) {
                  final ticket = tickets[index];
                  return Card(
                    margin: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: ListTile(
                      title: Text(ticket['subject'] ?? 'No subject'),
                      subtitle: Text(ticket['message'] ?? ''),
                      trailing: Text(ticket['status'] ?? ''),
                    ),
                  );
                },
              ),
    );
  }
}
