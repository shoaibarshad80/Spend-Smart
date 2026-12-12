import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../services/cloud_settings.dart';
import '../theme/app_colors.dart';
import '../theme/app_gradients.dart';
import '../theme/text_styles.dart';
import '../../providers/user_provider.dart';

/// Salted one-way hash for the app-lock PIN. Same FNV-1a scheme as the
/// demo account store — deliberately NOT cryptographic: the PIN only
/// gates casual access to the UI on this device, and the hash never
/// leaves it (it is synced as an account setting only when the user is
/// signed in).
String appLockPinHash(String pin, String salt) {
  var h = 0x811c9dc5;
  for (final code in ('$salt:$pin').codeUnits) {
    h ^= code;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }
  return h.toRadixString(16);
}

/// Full-screen lock shown by MainShell while App Lock is enabled.
///
/// First run: no PIN has been chosen yet — the first 4 digits entered
/// BECOME the PIN (with a confirmation step). After that the same
/// screen verifies it. The PIN hash is an account setting, so it
/// follows the user to other devices.
class AppLockScreen extends StatefulWidget {
  final VoidCallback onUnlocked;

  const AppLockScreen({super.key, required this.onUnlocked});

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

enum _LockStage { choose, confirm, verify }

class _AppLockScreenState extends State<AppLockScreen> {
  String _enteredPin = '';
  String _firstPin = '';
  bool _error = false;
  _LockStage _stage = _LockStage.verify;
  bool _needsSetup = true;
  bool _busy = true;
  late Timer _timer;
  String _currentTime = '';
  String _currentDate = '';

  @override
  void initState() {
    super.initState();
    _updateTime();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _updateTime());
    _init();
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  Future<void> _init() async {
    final settings = CloudSettings.instance;
    await settings.ensureLoaded();
    final hash = settings.getString(SettingKeys.appLockPin);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _needsSetup = hash == null || hash.isEmpty;
      _stage = _needsSetup ? _LockStage.choose : _LockStage.verify;
    });
  }

  void _updateTime() {
    final now = DateTime.now();
    if (mounted) {
      setState(() {
        _currentTime = DateFormat('hh:mm a').format(now);
        _currentDate = DateFormat('EEEE, MMMM d').format(now);
      });
    }
  }

  Future<void> _onDigit(String digit) async {
    HapticFeedback.lightImpact();
    if (_enteredPin.length >= 4) return;
    setState(() {
      _enteredPin += digit;
      _error = false;
    });
    if (_enteredPin.length == 4) await _onComplete();
  }

  Future<void> _onComplete() async {
    final settings = CloudSettings.instance;
    final user = context.read<UserProvider>();
    final email = user.user.email.isEmpty
        ? 'spendsmart'
        : user.user.email.trim().toLowerCase();
    switch (_stage) {
      case _LockStage.choose:
        setState(() {
          _firstPin = _enteredPin;
          _enteredPin = '';
          _stage = _LockStage.confirm;
        });
        return;
      case _LockStage.confirm:
        if (_enteredPin != _firstPin) {
          setState(() {
            _error = true;
            _enteredPin = '';
            _firstPin = '';
            _stage = _LockStage.choose;
          });
          return;
        }
        await settings.set(SettingKeys.appLockPin, appLockPinHash(_enteredPin, email));
        HapticFeedback.mediumImpact();
        widget.onUnlocked();
        return;
      case _LockStage.verify:
        final hash = settings.getString(SettingKeys.appLockPin);
        if (hash != null && appLockPinHash(_enteredPin, email) == hash) {
          HapticFeedback.mediumImpact();
          widget.onUnlocked();
        } else {
          HapticFeedback.heavyImpact();
          setState(() {
            _error = true;
            _enteredPin = '';
          });
        }
        return;
    }
  }

  void _onDelete() {
    HapticFeedback.lightImpact();
    if (_enteredPin.isNotEmpty) {
      setState(() {
        _enteredPin = _enteredPin.substring(0, _enteredPin.length - 1);
        _error = false;
      });
    }
  }

  String get _hint {
    switch (_stage) {
      case _LockStage.choose:
        return 'Choose a 4-digit PIN to lock the app';
      case _LockStage.confirm:
        return 'Re-enter the PIN to confirm it';
      case _LockStage.verify:
        return 'Enter your 4-digit PIN to unlock';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 12),
              // Live Clock Header
              Text(
                _currentTime,
                style: TextStyles.displayMedium(context, color: Colors.white).copyWith(
                  fontSize: 48,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _currentDate,
                style: TextStyles.caption(context).copyWith(
                  color: AppColors.darkTextSecondary,
                  fontSize: 14,
                ),
              ),
              const Spacer(),
              // Lock Icon Badge
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  gradient: AppGradients.primaryButton,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primaryIndigo.withValues(alpha: 0.4),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Icon(
                  _needsSetup ? Icons.enhanced_encryption_rounded : Icons.lock_rounded,
                  color: Colors.white,
                  size: 30,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'SpendSmart Protected',
                style: TextStyles.h2(context, color: Colors.white),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                _busy ? 'Checking your PIN…' : _hint,
                style: TextStyles.caption(context).copyWith(color: AppColors.darkTextSecondary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              // PIN Indicator Dots
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(4, (index) {
                  final filled = index < _enteredPin.length;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: filled
                          ? AppColors.primaryIndigo
                          : AppColors.darkSurfaceElevated,
                      border: Border.all(
                        color: _error ? AppColors.danger : AppColors.darkBorder,
                        width: 1.5,
                      ),
                    ),
                  );
                }),
              ),
              if (_error) ...[
                const SizedBox(height: 10),
                Text(
                  _stage == _LockStage.choose
                      ? 'PINs did not match — start over'
                      : 'Incorrect PIN — try again',
                  style: TextStyles.caption(context).copyWith(
                    color: AppColors.danger,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const Spacer(),
              // Number Pad
              for (var row in [
                ['1', '2', '3'],
                ['4', '5', '6'],
                ['7', '8', '9'],
                ['', '0', 'DEL']
              ]) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: row.map((val) {
                    if (val.isEmpty) {
                      return const SizedBox(width: 68, height: 68);
                    }
                    return Container(
                      margin: const EdgeInsets.all(8),
                      width: 68,
                      height: 68,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.darkSurface,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: const CircleBorder(
                            side: BorderSide(color: AppColors.darkBorder, width: 1),
                          ),
                        ),
                        onPressed: () {
                          if (val == 'DEL') {
                            _onDelete();
                          } else {
                            _onDigit(val);
                          }
                        },
                        child: val == 'DEL'
                            ? const Icon(Icons.backspace_outlined, size: 20, color: AppColors.darkTextSecondary)
                            : Text(
                                val,
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                      ),
                    );
                  }).toList(),
                ),
              ],
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}
