import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/motion/app_logo.dart';
import '../../core/services/cloud_settings.dart';
import '../../core/services/oauth_return_error.dart';
import '../../core/services/supabase_service.dart';
import '../../core/theme/app_gradients.dart';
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
        decoration: const BoxDecoration(gradient: AppGradients.splash),
        child: SafeArea(
          child: Center(
            child: FadeTransition(
              opacity: fade,
              child: ScaleTransition(
                scale: scale,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const AppLogo(size: 190, variant: AppLogoVariant.markOnly),
                    const SizedBox(height: 28),
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
