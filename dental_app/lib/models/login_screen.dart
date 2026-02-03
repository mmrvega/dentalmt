import 'dart:ui'; // Required for ImageFilter
import 'dart:async'; // Required for Timer
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:altcha_widget/widget.dart';
import 'api_service.dart'; // Keep your API Service
import 'home_screen.dart'; // Keep your Home Screen
import '../i18n.dart'; // Keep your Localization

/// Modern Blue Glassmorphism Login Screen
/// Features: 5-Attempt Lockout ("Captcha" style), Blue Theme, Animations
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with SingleTickerProviderStateMixin {
  // Logic Controllers
  final TextEditingController usernameController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final ApiService apiService = ApiService();
  
  // UI State
  bool _isLoading = false;
  bool _isDarkMode = false; // Local theme state
  bool _obscurePassword = true;
  String _errorMessage = '';
  
  // "Captcha" / Security Logic
  int _failedAttempts = 0;
  bool _isLockedOut = false;
  Timer? _lockoutTimer;
  int _remainingLockoutSeconds = 0;
  String? _altchaPayload;
  bool _altchaVerified = false;

  // Animation Controllers
  late AnimationController _animationController;
  late Animation<double> _logoFadeAnimation;
  late Animation<Offset> _logoSlideAnimation;
  late Animation<double> _cardFadeAnimation;
  late Animation<Offset> _cardSlideAnimation;
  late Animation<double> _buttonFadeAnimation;
  late Animation<double> _buttonScaleAnimation;

  // --- BRAND COLORS (BLUE THEME) ---
  final Color primaryBlue = const Color(0xFF1565C0); // Blue 800
  final Color darkBlue = const Color(0xFF0D47A1);    // Blue 900
  final Color accentBlue = const Color(0xFF2196F3);  // Blue 500

  @override
  void initState() {
    super.initState();
    
    // Force portrait orientation
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);

    // Initialize Animations
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    // 1. Logo enters first
    _logoFadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.0, 0.4, curve: Curves.easeOut),
      ),
    );
    _logoSlideAnimation = Tween<Offset>(
      begin: const Offset(0, -0.5),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.0, 0.4, curve: Curves.easeOutCubic),
      ),
    );

    // 2. Card enters second
    _cardFadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.2, 0.6, curve: Curves.easeOut),
      ),
    );
    _cardSlideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.2),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.2, 0.6, curve: Curves.easeOutCubic),
      ),
    );

    // 3. Button/Actions enter last
    _buttonFadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.5, 1.0, curve: Curves.easeOut),
      ),
    );
    _buttonScaleAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.5, 1.0, curve: Curves.easeOutBack),
      ),
    );

    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    _lockoutTimer?.cancel();
    usernameController.dispose();
    passwordController.dispose();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    super.dispose();
  }

  // --- Logic Methods ---

  void _startLockoutTimer() {
    setState(() {
      _isLockedOut = true;
      _remainingLockoutSeconds = 900; // Lock for 30 seconds
      _errorMessage = ''; // Clear other errors to show lockout message
    });

    _lockoutTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_remainingLockoutSeconds > 0) {
        setState(() {
          _remainingLockoutSeconds--;
        });
      } else {
        _unlock();
      }
    });
  }

  void _unlock() {
    _lockoutTimer?.cancel();
    setState(() {
      _isLockedOut = false;
      _failedAttempts = 0;
      _remainingLockoutSeconds = 0;
    });
  }

  Future<void> loginUser() async {
    if (_isLockedOut) return;

    // If reached the threshold require Altcha verification
    if (_failedAttempts >= 5 && !_altchaVerified) {
      setState(() => _errorMessage = 'الرجاء إكمال التحقق (Captcha) قبل المحاولة');
      return;
    }

    // Basic Validation
    if (usernameController.text.isEmpty || passwordController.text.isEmpty) {
      setState(() => _errorMessage = I18n.t('please_fill_all_fields'));
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final token = await apiService.login(
        usernameController.text,
        passwordController.text,
      );

      final prefs = await SharedPreferences.getInstance();
      prefs.setString('token', token);

      // Reset attempts on success
      setState(() => _failedAttempts = 0);

      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => HomeScreen()),
        );
      }
    } catch (e) {
      // HANDLE FAILURE & ATTEMPTS
      setState(() {
        _failedAttempts++;
        _errorMessage = I18n.t('login_failed') ?? 'بيانات الدخول غير صحيحة';
        
        if (_failedAttempts >= 5) {
          _startLockoutTimer();
        }
      });
      
      if (mounted && !_isLockedOut) {
         // Optional: Shake animation could be triggered here
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showRegisterDialog() async {
    final TextEditingController regUsername = TextEditingController();
    final TextEditingController regEmail = TextEditingController();
    final TextEditingController regPassword = TextEditingController();
    final TextEditingController regConfirm = TextEditingController();
    String? regAltchaPayload;
    bool regAltchaVerified = false;

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text(I18n.t('register_as_buyer')),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(controller: regUsername, decoration: InputDecoration(labelText: I18n.t('username'))),
                    const SizedBox(height: 8),
                    TextField(controller: regEmail, decoration: InputDecoration(labelText: 'البريد الإلكتروني')),
                    const SizedBox(height: 8),
                    TextField(controller: regPassword, obscureText: true, decoration: InputDecoration(labelText: I18n.t('password'))),
                    const SizedBox(height: 8),
                    TextField(controller: regConfirm, obscureText: true, decoration: InputDecoration(labelText: 'تأكيد كلمة المرور')),
                    const SizedBox(height: 12),
                    // Altcha for registration
                    if (!regAltchaVerified)
                      Column(
                        children: [
                          AltchaWidget(
                            challengeUrl: apiService.captchaChallengeUrl,
                            onVerified: (String payload) {
                              setState(() {
                                regAltchaPayload = payload;
                                regAltchaVerified = true;
                              });
                            },
                            onFailed: (error) {
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Captcha failed: $error')));
                            },
                          ),
                          const SizedBox(height: 8),
                        ],
                      )
                    else
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.green.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.green.withOpacity(0.2)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.check_circle_outline, color: Colors.green),
                            const SizedBox(width: 8),
                            const Expanded(child: Text('Captcha verified')),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context), child: Text(I18n.t('Cancel'))),
                ElevatedButton(
                  onPressed: () async {
                    final username = regUsername.text.trim();
                    final email = regEmail.text.trim();
                    final password = regPassword.text;
                    final confirm = regConfirm.text;

                    if (username.isEmpty || email.isEmpty || password.isEmpty) return;
                    if (password != confirm) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(I18n.t('passwords_do_not_match'))));
                      return;
                    }

                    if (!regAltchaVerified) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Please complete the captcha')));
                      return;
                    }

                    try {
                      await apiService.register(username, email, password, captchaPayload: regAltchaPayload);
                      Navigator.pop(context);

                      // Auto-login
                      final token = await apiService.login(username, password);
                      final prefs = await SharedPreferences.getInstance();
                      prefs.setString('token', token);

                      if (mounted) {
                        Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => HomeScreen()));
                      }
                    } catch (e) {
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('${I18n.t('registration_failed')} ${e.toString()}')),
                      );
                    }
                  },
                  child: Text(I18n.t('register_as_buyer')),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // --- View Methods ---

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Scaffold(
      backgroundColor: _isDarkMode ? const Color(0xFF05111A) : const Color(0xFFE3F2FD),
      body: Stack(
        children: [
          // --- Layer 1: Animated Background Elements (Blue Theme) ---
          _buildBackgroundGradient(_isDarkMode),

          // Ambient circles
          Positioned(
            top: -100,
            right: -100,
            child: _buildAmbientCircle(
              size: 400,
              color: primaryBlue.withOpacity(_isDarkMode ? 0.2 : 0.15)
            ),
          ),
          Positioned(
            bottom: -50,
            left: -50,
            child: _buildAmbientCircle(
              size: 300,
              color: (_isDarkMode ? Colors.tealAccent : Colors.lightBlueAccent).withOpacity(_isDarkMode ? 0.1 : 0.15)
            ),
          ),

          // --- Layer 2: Theme Toggle ---
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: Container(
                margin: const EdgeInsets.only(left: 16, top: 8),
                decoration: BoxDecoration(
                  color: _isDarkMode ? Colors.white.withOpacity(0.1) : Colors.white.withOpacity(0.4),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white.withOpacity(0.2)),
                ),
                child: IconButton(
                  icon: Icon(
                    _isDarkMode ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                    color: _isDarkMode ? Colors.white : const Color(0xFF1565C0),
                  ),
                  onPressed: () => setState(() => _isDarkMode = !_isDarkMode),
                  tooltip: 'تبديل الوضع',
                ),
              ),
            ),
          ),

          // --- Layer 3: Main Content ---
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // 1. Animated Logo
                    FadeTransition(
                      opacity: _logoFadeAnimation,
                      child: SlideTransition(
                        position: _logoSlideAnimation,
                        child: _buildLogo(_isDarkMode),
                      ),
                    ),

                    const SizedBox(height: 40),

                    // 2. Glassmorphism Card
                    FadeTransition(
                      opacity: _cardFadeAnimation,
                      child: SlideTransition(
                        position: _cardSlideAnimation,
                        child: _buildGlassCard(
                          isDark: _isDarkMode,
                          theme: theme,
                        ),
                      ),
                    ),

                    const SizedBox(height: 30),

                    // 3. Register Button (Outside card)
                    FadeTransition(
                      opacity: _buttonFadeAnimation,
                      child: ScaleTransition(
                        scale: _buttonScaleAnimation,
                        child: TextButton.icon(
                          onPressed: _showRegisterDialog,
                          style: TextButton.styleFrom(
                            backgroundColor: _isDarkMode
                                ? Colors.black.withOpacity(0.3)
                                : Colors.white.withOpacity(0.5),
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                          ),
                          icon: Icon(
                            Icons.person_add_rounded,
                            size: 20,
                            color: _isDarkMode ? Colors.white70 : primaryBlue,
                          ),
                          label: Text(
                            I18n.t('register_as_buyer'),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: _isDarkMode ? Colors.white70 : primaryBlue,
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --- Widget Builders ---

  Widget _buildBackgroundGradient(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [const Color(0xFF0A1929), const Color(0xFF0D47A1), const Color(0xFF002171)]
              : [const Color(0xFFE3F2FD), const Color(0xFFBBDEFB), const Color(0xFF90CAF9)],
          stops: const [0.0, 0.5, 1.0],
        ),
      ),
    );
  }

  Widget _buildAmbientCircle({required double size, required Color color}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        boxShadow: [
          BoxShadow(
            color: color,
            blurRadius: 80,
            spreadRadius: 20,
          ),
        ],
      ),
    );
  }

  Widget _buildLogo(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [
            Colors.white.withOpacity(0.6),
            Colors.white.withOpacity(0.1),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : primaryBlue).withOpacity(0.3),
            blurRadius: 30,
            offset: const Offset(0, 15),
          ),
        ],
      ),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isDark ? const Color(0xFF1E293B) : Colors.white.withOpacity(0.9),
        ),
        child: ClipOval(
          child: Image.asset(
            'assets/logo.png',
            width: 80,
            height: 80,
            fit: BoxFit.contain,
            errorBuilder: (ctx, err, stack) => Icon(
              Icons.lock_person_rounded,
              size: 50,
              color: isDark ? Colors.white : primaryBlue,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGlassCard({
    required bool isDark,
    required ThemeData theme,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(30),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 420),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF0F172A).withOpacity(0.6)
                : Colors.white.withOpacity(0.75),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: Colors.white.withOpacity(isDark ? 0.1 : 0.6),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: primaryBlue.withOpacity(isDark ? 0.2 : 0.1),
                blurRadius: 40,
                offset: const Offset(0, 20),
              ),
            ],
          ),
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                I18n.t('login'),
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : const Color(0xFF1565C0),
                  letterSpacing: -0.5,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'مرحباً بعودتك',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: isDark ? Colors.white54 : Colors.grey.shade600,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 32),

              _buildTextField(
                isDark: isDark,
                controller: usernameController,
                label: I18n.t('username'),
                icon: Icons.person_outline_rounded,
                theme: theme,
                enabled: !_isLockedOut,
              ),

              const SizedBox(height: 16),

              _buildTextField(
                isDark: isDark,
                controller: passwordController,
                label: I18n.t('password'),
                icon: Icons.lock_outline_rounded,
                theme: theme,
                isPassword: true,
                enabled: !_isLockedOut,
              ),

              const SizedBox(height: 24),

              // --- STATUS AREA (Lockout / Error / Attempts) ---
              _buildStatusArea(theme, isDark),

              const SizedBox(height: 12),
              // --- Altcha widget: shown when failed attempts >= 5 and not yet verified ---
              if (_failedAttempts >= 5 && !_altchaVerified)
                Column(
                  children: [
                    AltchaWidget(
                      // Use ApiService-provided challenge URL
                      challengeUrl: apiService.captchaChallengeUrl,
                      onVerified: (String payload) {
                        setState(() {
                          _altchaPayload = payload;
                          _altchaVerified = true;
                          _errorMessage = '';
                        });
                        // Optionally auto-submit after verification
                        // loginUser();
                      },
                      onFailed: (error) {
                        setState(() => _errorMessage = 'Captcha failed: $error');
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                ),

              const SizedBox(height: 8),

              // Login Button
              _buildLoginButton(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusArea(ThemeData theme, bool isDark) {
    if (_isLockedOut) {
      return Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.red.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.red.withOpacity(0.3)),
        ),
        child: Column(
          children: [
            const Icon(Icons.timer_off_outlined, color: Colors.red, size: 28),
            const SizedBox(height: 8),
            const Text(
              'تم قفل النظام مؤقتاً',
              style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
            ),
            Text(
              'حاول مجدداً بعد $_remainingLockoutSeconds ثانية',
              style: TextStyle(color: Colors.red.shade700, fontSize: 13),
            ),
          ],
        ),
      );
    }

    if (_errorMessage.isNotEmpty) {
      return Column(
        children: [
          // 5-Attempt Progress Bar (Captcha Logic)
          if (_failedAttempts > 0)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orange.withOpacity(0.3)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: _failedAttempts / 5,
                        backgroundColor: Colors.orange.withOpacity(0.2),
                        valueColor: AlwaysStoppedAnimation(
                          _failedAttempts >= 4 ? Colors.red : Colors.orange
                        ),
                        minHeight: 4,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '$_failedAttempts/5',
                    style: const TextStyle(
                      color: Colors.orange,
                      fontWeight: FontWeight.bold,
                      fontSize: 12
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 16),
                ],
              ),
            ),
          
          // Error Text
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.red.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.red.withOpacity(0.3)),
            ),
            child: Row(
              textDirection: TextDirection.rtl,
              children: [
                const Icon(Icons.error_outline, color: Colors.red, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _errorMessage,
                    style: const TextStyle(color: Colors.red, fontSize: 13, fontWeight: FontWeight.w500),
                    textAlign: TextAlign.right,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildTextField({
    required bool isDark,
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required ThemeData theme,
    required bool enabled,
    bool isPassword = false,
  }) {
    final borderColor = isDark ? Colors.white24 : Colors.blue.withOpacity(0.15);
    final focusColor = primaryBlue;
    final fillColor = isDark ? Colors.black26 : Colors.white.withOpacity(0.7);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        enabled: enabled,
        obscureText: isPassword && _obscurePassword,
        style: theme.textTheme.bodyLarge?.copyWith(
          fontWeight: FontWeight.w600,
          color: isDark ? Colors.white : const Color(0xFF1E3A8A),
        ),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(
            color: isDark ? Colors.white54 : Colors.blueGrey,
            fontSize: 14,
          ),
          filled: true,
          fillColor: fillColor,
          prefixIcon: Icon(icon, color: focusColor.withOpacity(0.7)),
          suffixIcon: isPassword
              ? IconButton(
                  icon: Icon(
                    _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                    color: isDark ? Colors.white54 : Colors.blueGrey,
                  ),
                  onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                )
              : null,
          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: borderColor),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: borderColor),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: focusColor, width: 2),
          ),
        ),
      ),
    );
  }

  Widget _buildLoginButton() {
    bool isDisabled = _isLoading || _isLockedOut;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      height: 56,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: isDisabled
            ? LinearGradient(colors: [Colors.grey.shade400, Colors.grey.shade500])
            : LinearGradient(
                colors: [primaryBlue, accentBlue],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
        boxShadow: isDisabled
            ? []
            : [
                BoxShadow(
                  color: primaryBlue.withOpacity(0.4),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: isDisabled ? null : loginUser,
          child: Center(
            child: _isLoading
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        I18n.t('login'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 20),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}