import 'package:flutter/material.dart';
import 'models/login_screen.dart'; // Import your login screen
import 'models/home_screen.dart';
import 'package:flutter/services.dart'; // Add this import
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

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
      theme: ThemeData(primarySwatch: Colors.blue),
      home: Launcher(),
    );
  }
}

class Launcher extends StatefulWidget {
  @override
  _LauncherState createState() => _LauncherState();
}

class _LauncherState extends State<Launcher> {
  static const _launchCountKey = 'launch_count';
  static const _githubReleasesUrl =
      'https://api.github.com/repos/mmrvega/bcmon/releases';

  @override
  void initState() {
    super.initState();
    // Request location permission early so browser shows prompt on load
    _ensureLocationPermission();
    _checkLaunchAndMaybeUpdate();
  }

  Future<void> _ensureLocationPermission() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        // Do not block startup if location services are off; just attempt to request permission.
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.deniedForever) {
        // Permission permanently denied; can't request. We'll continue without blocking.
        return;
      }

      // On web some browsers only show the prompt when getCurrentPosition is called.
      // Try to get current position to ensure the browser shows the permission dialog.
      try {
        await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.low);
      } catch (_) {
        // ignore errors here; we don't want to block app startup
      }
    } catch (e) {
      // Ignore any errors and continue startup
    }
  }

  Future<void> _checkLaunchAndMaybeUpdate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      int count = prefs.getInt(_launchCountKey) ?? 0;
      count += 1;
      await prefs.setInt(_launchCountKey, count);

      // Check every 3 launches - DISABLED
      // if (count % 3 == 0) {
      //   await _checkForUpdate();
      // }
    } catch (e) {
      // ignore errors silently and proceed to login
    } finally {
      // After checks, navigate to HomeScreen if token exists, otherwise LoginScreen
      if (mounted) {
        Future.microtask(() async {
          try {
            final prefs = await SharedPreferences.getInstance();
            final token = prefs.getString('token') ?? '';
            if (token.isNotEmpty) {
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(builder: (_) => HomeScreen()),
              );
            } else {
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(builder: (_) => LoginScreen()),
              );
            }
          } catch (e) {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (_) => LoginScreen()),
            );
          }
        });
      }
    }
  }

  Future<void> _checkForUpdate() async {
    try {
      // Get current app version
      final info = await PackageInfo.fromPlatform();
      final currentVersion = info.version; // e.g. "1.0.0"

      final resp = await http.get(
        Uri.parse(_githubReleasesUrl),
        headers: {
          'Accept': 'application/vnd.github.v3+json',
          'User-Agent': 'dental_app',
        },
      );
      if (resp.statusCode != 200) return;
      final List<dynamic> releases = json.decode(resp.body);
      if (releases.isEmpty) return;

      // Find the first non-draft release (most recent)
      Map<String, dynamic>? latest;
      for (var r in releases) {
        if (r is Map<String, dynamic>) {
          final draft = r['draft'] ?? false;
          if (!draft) {
            latest = r;
            break;
          }
        }
      }
      if (latest == null) latest = releases[0] as Map<String, dynamic>;

      final String tagName =
          (latest['tag_name'] ?? latest['name'] ?? '') as String;
      final String releaseUrl =
          (latest['html_url'] ?? 'https://github.com/mmrvega/bcmon/releases')
              as String;

      // If the release has assets, prefer the browser_download_url of the first asset (APK)
      String? downloadUrl;
      try {
        final assets = latest['assets'];
        if (assets is List && assets.isNotEmpty) {
          final first = assets[0];
          if (first is Map<String, dynamic>) {
            downloadUrl = first['browser_download_url'] as String?;
          }
        }
      } catch (_) {
        downloadUrl = null;
      }

      if (tagName.isEmpty) return;

      final latestVersion = _normalizeVersion(tagName);
      final localVersion = _normalizeVersion(currentVersion);

      if (_isVersionGreater(latestVersion, localVersion)) {
        // Show update dialog
        if (mounted) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            // Pass both the direct download URL (may be null) and the release page URL
            _showUpdateDialog(tagName, downloadUrl, releaseUrl);
          });
        }
      }
    } catch (e) {
      // network or parse failure - ignore
    }
  }

  String _normalizeVersion(String raw) {
    // Remove leading 'v' or other non-numeric prefix and take first three numeric parts
    raw = raw.trim();
    if (raw.startsWith('v') || raw.startsWith('V')) raw = raw.substring(1);
    return raw;
  }

  List<int> _versionParts(String v) {
    try {
      final parts = v.split(RegExp(r'[^0-9]+'));
      final nums = <int>[];
      for (var p in parts) {
        if (p.isEmpty) continue;
        nums.add(int.tryParse(p) ?? 0);
        if (nums.length >= 3) break;
      }
      while (nums.length < 3) nums.add(0);
      return nums;
    } catch (_) {
      return [0, 0, 0];
    }
  }

  bool _isVersionGreater(String a, String b) {
    final pa = _versionParts(a);
    final pb = _versionParts(b);
    for (int i = 0; i < 3; i++) {
      if (pa[i] > pb[i]) return true;
      if (pa[i] < pb[i]) return false;
    }
    return false;
  }

  void _showUpdateDialog(
    String latestTag,
    String? downloadUrl,
    String releasePageUrl,
  ) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          title: Text('Update available'),
          content: Text(
            'A new version ($latestTag) is available. Would you like to update the app?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.of(context).pop();
                // Try direct download URL first (if provided), then fallback to release page.
                // Use launchUrl directly and treat a false return or exceptions as failure.
                bool launched = false;
                try {
                  if (downloadUrl != null && downloadUrl.isNotEmpty) {
                    final dlUri = Uri.parse(downloadUrl);
                    launched = await launchUrl(
                      dlUri,
                      mode: LaunchMode.externalApplication,
                    );
                  }
                } catch (e) {
                  launched = false;
                }

                if (!launched) {
                  try {
                    final pageUri = Uri.parse(releasePageUrl);
                    launched = await launchUrl(
                      pageUri,
                      mode: LaunchMode.externalApplication,
                    );
                  } catch (e) {
                    launched = false;
                  }
                }

                if (!launched) {
                  // Could not open either URL; notify the user with actionable guidance.
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Could not open update link. Please copy the release URL and open it in a browser: $releasePageUrl',
                      ),
                    ),
                  );
                }
              },
              child: Text('Update'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // Splash / loading screen shown while Launcher performs startup checks
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        color: Theme.of(context).scaffoldBackgroundColor,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Optional: app logo if you have one in assets
            // Image.asset('assets/logo.png', width: 120, height: 120),
            const SizedBox(height: 8),
            Text(
              'Dental App',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text(
              kIsWeb ? 'Loading app in browser...' : 'Starting app...',
              style: TextStyle(fontSize: 14, color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }
}
