import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'app.dart';
import 'core/services/supabase_service.dart';
import 'core/theme/app_colors.dart';
import 'providers/auth_provider.dart';
import 'providers/budget_provider.dart';
import 'providers/currency_provider.dart';
import 'providers/expense_provider.dart';
import 'providers/goal_provider.dart';
import 'providers/income_provider.dart';
import 'providers/language_provider.dart';
import 'providers/lend_borrow_provider.dart';
import 'providers/notif_prefs_provider.dart';
import 'providers/notification_provider.dart';
import 'providers/savings_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/user_provider.dart';

/// App entry point.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Connect to Supabase before the providers construct so they can load
  // cloud data right away. No-op while SupabaseConfig still holds the
  // placeholders — the app then runs fully on local sample data.
  await SupabaseService.instance.init();
  runApp(const _Providers());
}

class _Providers extends StatelessWidget {
  const _Providers();

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => CurrencyProvider()),
        ChangeNotifierProvider(create: (_) => ExpenseProvider()),
        ChangeNotifierProvider(create: (_) => BudgetProvider()),
        ChangeNotifierProvider(create: (_) => GoalProvider()),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ChangeNotifierProvider(create: (_) => SavingsProvider()),
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => NotifPrefsProvider()),
        ChangeNotifierProvider(create: (_) => UserProvider()),
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider(create: (_) => IncomeProvider()),
        ChangeNotifierProvider(create: (_) => LendBorrowProvider()),
      ],
      // NOT const: the Builder closure below is a runtime expression and
      // a const context would reject it (dart2js: "Not a constant
      // expression" — caught by CI in run 48058890077).
      child: _ProviderLinks(
        // Builder body keeps its original indentation on purpose — the
        // placeholder comment lines below must stay byte-identical.
        child: Builder(builder: (context) {
          final theme = context.watch<ThemeProvider>();
          // While prefs are loading, render a plain splash-less placeholder
          // so we don't flash the wrong theme.
          if (!theme.isLoaded) {
            return MaterialApp(
              debugShowCheckedModeBanner: false,
              home: Material(
                color: AppColors.lightBackground,
                child: const Center(child: CircularProgressIndicator()),
              ),
            );
          }
          return const SpendSmartApp();
        }),
      ),
    );
  }
}

/// Wires the cross-provider reaction behind "budget grows as income
/// grows": whenever income or the monthly savings plan change, the
/// budget is recomputed as income − savings (only while auto-budget is
/// enabled — see BudgetProvider.autoAdjust).
///
/// Listeners are registered once here, at the top of the widget tree,
/// so EVERY income/savings change anywhere in the app (Income screen,
/// setup screen, another device via Supabase sync) updates the budget
/// without each screen having to remember to do it.
class _ProviderLinks extends StatefulWidget {
  const _ProviderLinks({required this.child});

  final Widget child;

  @override
  State<_ProviderLinks> createState() => _ProviderLinksState();
}

class _ProviderLinksState extends State<_ProviderLinks> {
  @override
  void initState() {
    super.initState();
    final income = context.read<IncomeProvider>();
    final savings = context.read<SavingsProvider>();
    final budget = context.read<BudgetProvider>();
    void recalc() => budget.autoAdjust(income.totalIn(), savings.monthlyAmount);
    income.addListener(recalc);
    savings.addListener(recalc);
    // Sync once at startup so a stored income immediately produces the
    // matching budget even if nothing changes during this session.
    recalc();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
