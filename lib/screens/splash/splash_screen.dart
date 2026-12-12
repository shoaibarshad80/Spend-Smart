import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/motion/app_logo.dart';
import '../../core/services/cloud_settings.dart';
import '../../core/services/oauth_return_error.dart';
import '../../core/services/supabase_service.dart';
import '../../core/theme/app_colors.dart';
import '../../providers/auth_provider.dart';
import '../auth/forgot_password_screen.dart';
import '../auth/login_screen.dart';
import '../auth/register_screen.dart';
import '../dashboard/main_shell.dart';
import '../onboarding/setup_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _intro;

  @override
  void initState() {
    super.initState();
    _intro = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    )..forward();
    _navigate();
  }

  Future<void> _navigate() async {
    await Future.delayed(const Duration(milliseconds: 1200));
    if (!mounted) return;
    final prefs = await SharedPreferences.getInstance();
    final auth = Uri.base.queryParameters['auth'];

    if (auth == 'login') {
      _goTo((_) => const LoginScreen());
      return;
    }
    if (auth == 'register') {
      _goTo((_) => const RegisterScreen());
      return;
    }
    if (auth == 'forgot') {
      _goTo((_) => const ForgotPasswordScreen());
      return;
    }

    // Wait for Supabase web OAuth PKCE/hash exchange when returning from Google.
    final client = SupabaseService.instance.client;
    final hasOAuthCallback = kIsWeb &&
        (Uri.base.queryParameters.containsKey('code') ||
            Uri.base.fragment.contains('access_token='));
    if (client != null && hasOAuthCallback) {
      final deadline =
          DateTime.now().add(const Duration(milliseconds: 10000));
      while (client.auth.currentSession == null &&
          DateTime.now().isBefore(deadline)) {
        await Future.delayed(const Duration(milliseconds: 200));
        if (!mounted) return;
      }
    }

    final cloudSession = client?.auth.currentSession != null;
    final session =
        cloudSession || prefs.getString(AuthProvider.sessionKey) != null;

    var setupDone = prefs.getBool(AuthProvider.setupDoneKey) ?? false;
    if (cloudSession) {
      await CloudSettings.instance.ensureLoaded();
      final cloudFlag =
          CloudSettings.instance.getBool(SettingKeys.setupDone);
      if (cloudFlag != null) {
        setupDone = cloudFlag;
        await prefs.setBool(AuthProvider.setupDoneKey, cloudFlag);
      }
    }
    if (!mounted) return;

    if (!session) {
      final oauthError = OAuthReturnError.message;
      OAuthReturnError.message = null;
      _goTo((_) => LoginScreen(initialError: oauthError));
    } else if (!setupDone) {
      _goTo((_) => const SetupScreen());
    } else {
      _goTo((_) => const MainShell());
    }
  }

  void _goTo(WidgetBuilder builder) {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: builder),
    );
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fade = CurvedAnimation(parent: _intro, curve: Curves.easeOut);
    final scale = Tween<double>(begin: 0.92, end: 1.0).animate(
      CurvedAnimation(parent: _intro, curve: Curves.easeOutCubic),
    );

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF21184D),
              Color(0xFF171A3F),
              Color(0xFF0D1224),
            ],
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              // Subtle brand glow keeps the logo distinct from the dark gradient.
              Center(
                child: Container(
                  width: 280,
                  height: 280,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        AppColors.primaryPurple.withValues(alpha: 0.2),
                        AppColors.primaryIndigo.withValues(alpha: 0.06),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.55, 1.0],
                    ),
                  ),
                ),
              ),
              Center(
                child: FadeTransition(
                  opacity: fade,
                  child: ScaleTransition(
                    scale: scale,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const AppLogo(
                            size: 210,
                            variant: AppLogoVariant.markOnly,
                            showGlow: false,
                          ),
                          const SizedBox(height: 20),
                          Text(
                            'Track · Manage · Plan · Grow',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'PlusJakartaSans',
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 1.4,
                              color: Colors.white.withValues(alpha: 0.72),
                            ),
                          ),
                          const SizedBox(height: 36),
                          SizedBox(
                            width: 120,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                minHeight: 3,
                                backgroundColor:
                                    Colors.white.withValues(alpha: 0.10),
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  AppColors.primaryIndigo,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
