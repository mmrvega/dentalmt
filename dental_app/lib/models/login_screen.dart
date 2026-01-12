import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart'; // Import your ApiService file
import 'home_screen.dart'; // Import your Home Screen (or wherever you want to navigate after login)
import 'package:flutter/services.dart'; // <-- Add this import
import 'dart:ui'; // For BackdropFilter
import '../i18n.dart';

class LoginScreen extends StatefulWidget {
  @override
  _LoginScreenState createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController usernameController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();

  final ApiService apiService = ApiService();

  @override
  void initState() {
    super.initState();
    // Force portrait orientation
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
  }

  @override
  void dispose() {
    // Restore all orientations when leaving this screen
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    super.dispose();
  }

  Future<void> loginUser() async {
    try {
      final token = await apiService.login(
        usernameController.text,
        passwordController.text,
      );

      final prefs = await SharedPreferences.getInstance();
      prefs.setString('token', token); // Save token in shared preferences

      // Navigate to home screen or another page
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => HomeScreen()),
      );
    } catch (e) {
      // Handle login error (e.g. show an alert)
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('فشل تسجيل الدخول')));
    }
  }

  Future<void> _showRegisterDialog() async {
    final TextEditingController regUsername = TextEditingController();
    final TextEditingController regEmail = TextEditingController();
    final TextEditingController regPassword = TextEditingController();
    final TextEditingController regConfirm = TextEditingController();

    await showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(I18n.t('register_as_buyer')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: regUsername,
                  decoration: InputDecoration(labelText: I18n.t('username')),
                ),
                SizedBox(height: 8),
                TextField(
                  controller: regEmail,
                  decoration: InputDecoration(labelText: 'البريد الإلكتروني'),
                ),
                SizedBox(height: 8),
                TextField(
                  controller: regPassword,
                  obscureText: true,
                  decoration: InputDecoration(labelText: I18n.t('password')),
                ),
                SizedBox(height: 8),
                TextField(
                  controller: regConfirm,
                  obscureText: true,
                  decoration: InputDecoration(labelText: 'تأكيد كلمة المرور'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(I18n.t('Cancel')),
            ),
            ElevatedButton(
              onPressed: () async {
                final username = regUsername.text.trim();
                final email = regEmail.text.trim();
                final password = regPassword.text;
                final confirm = regConfirm.text;

                if (username.isEmpty || email.isEmpty || password.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(I18n.t('please_fill_all_fields'))),
                  );
                  return;
                }
                if (password != confirm) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(I18n.t('passwords_do_not_match'))),
                  );
                  return;
                }

                try {
                  final result = await apiService.register(
                    username,
                    email,
                    password,
                  );
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(I18n.t('registered_success')),
                    ),
                  );
                  // Auto-login after successful registration
                  final token = await apiService.login(username, password);
                  final prefs = await SharedPreferences.getInstance();
                  prefs.setString('token', token);
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(builder: (context) => HomeScreen()),
                  );
                } catch (e) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('${I18n.t('registration_failed')}${e.toString()}'),
                    ),
                  );
                }
              },
              child: Text(I18n.t('register_as_buyer')),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Remove the AppBar by commenting or deleting the next line
      // appBar: AppBar(title: Text('Login')),
      body: Stack(
        children: [
          // Background image or color (optional)
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Colors.blue.shade200, Colors.blueGrey.shade100],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(30.0),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18.0, sigmaY: 18.0),
                child: Container(
                  width: 340,
                  padding: EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(30.0),
                    border: Border.all(
                      color: Colors.white.withOpacity(0.3),
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Add logo at the top
                      Padding(
                        padding: const EdgeInsets.only(bottom: 24.0),
                        child: Image.asset('assets/logo.png', height: 180),
                      ),
                      TextField(
                        controller: usernameController,
                        decoration: InputDecoration(
                          labelText: I18n.t('username'),
                          filled: true,
                          fillColor:
                              Colors
                                  .white, // changed from Colors.white.withOpacity(0.6)
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      SizedBox(height: 16),
                      TextField(
                        controller: passwordController,
                        obscureText: true,
                        decoration: InputDecoration(
                          labelText: I18n.t('password'),
                          filled: true,
                          fillColor:
                              Colors
                                  .white, // changed from Colors.white.withOpacity(0.6)
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      SizedBox(height: 24),
                      ElevatedButton(
                        onPressed: loginUser,
                        style: ElevatedButton.styleFrom(
                          minimumSize: Size(double.infinity, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(I18n.t('login')),
                      ),
                      SizedBox(height: 8),
                      TextButton(
                        onPressed: _showRegisterDialog,
                        child: Text(I18n.t('register_as_buyer')),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
