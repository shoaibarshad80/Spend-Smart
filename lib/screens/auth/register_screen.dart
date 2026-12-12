import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_strings.dart';
import '../../core/motion/app_logo.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/text_styles.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/premium_motion.dart';
import '../../models/user_profile.dart';
import '../../providers/auth_provider.dart';
import '../../providers/user_provider.dart';
import '../onboarding/onboarding_screen.dart';
import 'login_screen.dart';
import 'shared_auth_components.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _pwdCtrl = TextEditingController();
  final _confirmPwdCtrl = TextEditingController();
  bool _acceptTerms = false;
  bool _loading = false;
  bool _nameValid = false;
  bool _emailValid = false;
  bool _pwdValid = false;
  bool _confirmValid = false;
  // Track password text so the strength meter rebuilds on every keystroke
  // (not only when validity changes).
  String _pwdText = '';
  // Google sign-in state — mirrors login_screen.dart. On web the page
  // redirects away to Google; on Android/iOS the browser returns through
  // the deep link and [_onAuthChanged] completes the hand-off.
  bool _awaitingOAuth = false;
  bool _handedOff = false;
  bool _loadingGoogle = false;
  late final AuthProvider _auth;
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  @override
  void initState() {
    super.initState();
    _entrance.forward();
    _auth = context.read<AuthProvider>()..addListener(_onAuthChanged);
    _nameCtrl.addListener(() {
      final v = _nameCtrl.text.trim().isNotEmpty;
      if (v != _nameValid) setState(() => _nameValid = v);
    });
    _emailCtrl.addListener(() {
      final v = RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]+$')
          .hasMatch(_emailCtrl.text.trim());
      if (v != _emailValid) setState(() => _emailValid = v);
    });
    // Password listener — update validity AND the live strength meter text.
    // Also re-evaluate confirm match whenever password changes.
    _pwdCtrl.addListener(() {
      final v = _pwdCtrl.text.length >= 8;
      final confirmV = _confirmPwdCtrl.text.isNotEmpty &&
          _confirmPwdCtrl.text == _pwdCtrl.text;
      if (v != _pwdValid || confirmV != _confirmValid) {
        setState(() {
          _pwdValid = v;
          _pwdText = _pwdCtrl.text;
          _confirmValid = confirmV;
        });
      } else {
        setState(() => _pwdText = _pwdCtrl.text);
      }
    });
    _confirmPwdCtrl.addListener(() {
      final v = _confirmPwdCtrl.text.isNotEmpty &&
          _confirmPwdCtrl.text == _pwdCtrl.text;
      if (v != _confirmValid) setState(() => _confirmValid = v);
    });
  }

  bool get _isFormValid =>
      _nameValid && _emailValid && _pwdValid && _confirmValid && _acceptTerms;

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _pwdCtrl.dispose();
    _confirmPwdCtrl.dispose();
    _entrance.dispose();
    super.dispose();
  }

  /// Completes the OAuth return: when the browser hands the session
  /// back, AuthProvider publishes the signed-in state. New Google
  /// accounts see the tutorial first, then the income/budget setup —
  /// the same flow as [_register].
  void _onAuthChanged() {
    if (!_awaitingOAuth || _handedOff || !mounted) return;
    final auth = context.read<AuthProvider>();
    if (!auth.isLoggedIn) return;
    _awaitingOAuth = false;
    _handedOff = true;
    final userProv = context.read<UserProvider>();
    if (!userProv.isLoaded && userProv.user.email.isEmpty) {
      userProv.updateUser(UserProfile(
        fullName: auth.accountName,
        email: auth.sessionEmail ?? '',
        avatarUrl: auth.accountAvatarUrl,
      ));
    }
    showPremiumSuccess(context).then((_) {
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
            builder: (_) => const OnboardingScreen(setupAfter: true)),
        (_) => false,
      );
    });
  }

  Future<void> _signInWithGoogle() async {
    if (_loadingGoogle || _handedOff) return;
    _loadingGoogle = true;
    _awaitingOAuth = true;
    final error = await context.read<AuthProvider>().signInWithGoogle();
    if (!mounted) return;
    _loadingGoogle = false;
    if (error != null) {
      _awaitingOAuth = false;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(
          content: Text(error),
          behavior: SnackBarBehavior.floating,
        ));
    }
  }

  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_acceptTerms) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(AppStrings.errAcceptTerms)),
      );
      return;
    }
    setState(() => _loading = true);
    // Real local registration — the AuthProvider rejects duplicate
    // emails and stores a salted password hash in preferences.
    final error = await context.read<AuthProvider>().register(
          name: _nameCtrl.text.trim(),
          email: _emailCtrl.text.trim(),
          password: _pwdCtrl.text,
        );
    if (!mounted) return;
    if (error != null) {
      setState(() => _loading = false);
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(
          content: Text(error),
          behavior: SnackBarBehavior.floating,
        ));
      return;
    }
    context.read<UserProvider>().updateUser(UserProfile(
          fullName: _nameCtrl.text.trim(),
          email: _emailCtrl.text.trim(),
        ));
    await showPremiumSuccess(context);
    if (!mounted) return;
    // New accounts: register → tutorial → income/budget setup →
    // dashboard. The setup is the very first thing the app asks for
    // after the slides, and the splash gate re-checks it on relaunch.
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
          builder: (_) => const OnboardingScreen(setupAfter: true)),
      (_) => false,
    );
  }

  void _demoSnack(String label) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label — ${AppStrings.demoOnly}')),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Compact spacing for register so the entire form fits on a single
    // viewport without scrolling on typical phone screens.
    const gapBelowForm = AuthSpacing.sm;
    const gapAboveFooter = AuthSpacing.md;
    const gapBelowFooter = AuthSpacing.md;

    return AuthScreenScaffold(
      showBackButton: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ═══ Logo + heading (compact — smaller logo, no subtitle to
          // save vertical space for the new Confirm Password field) ═══
          AuthStaggerItem(
            controller: _entrance,
            start: 0.05,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const AppLogo(size: 84, variant: AppLogoVariant.markOnly),
                const SizedBox(height: AuthSpacing.sm),
                Text(
                  'Create Account',
                  style: TextStyles.h1(context).copyWith(
                    color: AppColors.darkTextPrimary,
                    fontSize: 24,
                    letterSpacing: -0.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AuthSpacing.sm),

          // ═══ Form (compact card — tighter 14px padding) ═══
          AuthStaggerItem(
            controller: _entrance,
            start: 0.12,
            child: AuthGlassContainer(
              padding: const EdgeInsets.all(14),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Full Name
                    AuthTextField(
                      controller: _nameCtrl,
                      validator: Validators.required,
                      label: 'Full Name',
                      hint: 'Your full name',
                      prefixIcon: Icons.person_outline_rounded,
                      autofillHints: const [AutofillHints.name],
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: AuthSpacing.sm),
                    // Email
                    AuthTextField(
                      controller: _emailCtrl,
                      validator: Validators.email,
                      keyboardType: TextInputType.emailAddress,
                      label: 'Email',
                      hint: 'you@example.com',
                      prefixIcon: Icons.alternate_email_rounded,
                      autofillHints: const [AutofillHints.email],
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: AuthSpacing.sm),
                    // Password — same permanent-label design as other fields.
                    AuthPasswordField(
                      controller: _pwdCtrl,
                      label: 'Password',
                      textInputAction: TextInputAction.next,
                    ),
                    // Strength meter — ONLY visible while the user is typing
                    // a password. When the field is empty, the meter fully
                    // collapses (AnimatedSize → 0px).
                    AnimatedSize(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: _pwdText.isNotEmpty
                          ? Padding(
                              padding: const EdgeInsets.only(top: AuthSpacing.xs),
                              child: PasswordStrengthMeter(password: _pwdText),
                            )
                          : const SizedBox.shrink(),
                    ),
                    const SizedBox(height: AuthSpacing.sm),
                    // ── Confirm Password ──
                    // New field requested by user. Validates that the value
                    // matches the password field above.
                    AuthPasswordField(
                      controller: _confirmPwdCtrl,
                      label: 'Confirm Password',
                      textInputAction: TextInputAction.done,
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please confirm your password';
                        }
                        if (value != _pwdCtrl.text) {
                          return 'Passwords do not match';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AuthSpacing.sm),
                    // Terms checkbox — uses the shared AuthTermsRow widget so
                    // the checkbox stays top-anchored and the RichText wraps
                    // cleanly on small screens.
                    AuthTermsRow(
                      accepted: _acceptTerms,
                      onToggle: (v) {
                        HapticFeedback.selectionClick();
                        setState(() => _acceptTerms = v);
                      },
                      onTermsTap: () => _demoSnack('Terms'),
                      onPrivacyTap: () => _demoSnack('Privacy Policy'),
                    ),
                    const SizedBox(height: AuthSpacing.sm),
                    // Create Account button — DISABLED until form is valid
                    // (name + email + password ≥ 8 + confirm matches + terms
                    // accepted).
                    MorphingLoadingButton(
                      label: 'Create Account',
                      loading: _loading,
                      onPressed: _isFormValid ? _register : null,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: gapBelowForm),

          // ═══ Social: compact icon-only circles in a Row ═══
          // Switched from full-width buttons to compact icon circles so the
          // new Confirm Password field fits without scrolling.
          AuthStaggerItem(
            controller: _entrance,
            start: 0.24,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AuthSocialCircle(
                    icon: Icons.g_mobiledata_rounded,
                    color: const Color(0xFFEA4335),
                    onTap: _signInWithGoogle,
                  ),
                  const SizedBox(width: AuthSpacing.md),
                  AuthSocialCircle(
                    icon: Icons.apple_rounded,
                    color: AppColors.darkTextPrimary,
                    onTap: () => _demoSnack('Apple sign-up'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: gapAboveFooter),

          // ═══ Sign in link (centered text — matching login) ═══
          AuthStaggerItem(
            controller: _entrance,
            start: 0.32,
            child: Center(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                  );
                },
                child: RichText(
                  textAlign: TextAlign.center,
                  text: const TextSpan(
                    style: TextStyle(
                      fontFamily: 'PlusJakartaSans',
                      fontSize: 14,
                      color: AppColors.darkTextSecondary,
                    ),
                    children: [
                      TextSpan(text: 'Already have an account? '),
                      TextSpan(
                        text: 'Sign In',
                        style: TextStyle(
                          color: AppColors.primaryIndigo,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: gapBelowFooter),
        ],
      ),
    );
  }
}
