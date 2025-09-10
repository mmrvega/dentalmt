import 'package:flutter/material.dart';
import 'models/login_screen.dart';  // Import your login screen
import 'package:flutter/services.dart'; // Add this import

void main() {
  WidgetsFlutterBinding.ensureInitialized(); // Ensure binding before setting orientation
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dental App',
      theme: ThemeData(
        primarySwatch: Colors.blue,
      ),
      home: LoginScreen(),  // Start with login screen
    );
  }
}
