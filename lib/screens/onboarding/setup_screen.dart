import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/motion/app_logo.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_gradients.dart';
import '../../core/theme/text_styles.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/primary_button.dart';
import '../../providers/auth_provider.dart';
import '../../providers/budget_provider.dart';
import '../../providers/income_provider.dart';
import '../../providers/savings_provider.dart';
import '../dashboard/main_shell.dart';

/// First-run setup — shown right after registering (or on the first
/// login when it was skipped before).
///
/// Two fields: monthly income and monthly budget. The budget starts
/// pre-filled as income − an optional savings share and can be edited
/// freely; saving it turns the auto-budget off so the typed value
/// stands. There is no skip: the setup runs once per account and is
/// synced to the cloud, so no other device asks again.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _incomeCtrl = TextEditingController();
  final _budgetCtrl = TextEditingController();
  bool _budgetTouched = false;
  double _savingsAmount = 0;
  bool _saving = false;

  static const _savingsPercents = [0, 10, 20, 30];

  double get _income => double.tryParse(_incomeCtrl.text.trim()) ?? 0;
  double get _budget => double.tryParse(_budgetCtrl.text.trim()) ?? 0;

  @override
  void initState() {
    super.initState();
    _incomeCtrl.addListener(_syncBudgetPreview);
  }

  @override
  void dispose() {
    _incomeCtrl.dispose();
    _budgetCtrl.dispose();
    super.dispose();
  }

  /// Keeps the budget field following income − savings until the user
  /// edits it; after that their typed value stands.
  void _syncBudgetPreview() {
    if (_budgetTouched) return;
    final target = (_income - _savingsAmount).clamp(0.0, double.infinity);
    final text = target == target.roundToDouble()
        ? target.toStringAsFixed(0)
        : target.toStringAsFixed(2);
    if (_budgetCtrl.text != text) _budgetCtrl.text = text;
  }

  void _pickSavings(int pct) {
    HapticFeedback.selectionClick();
    setState(() {
      _savingsAmount = _income * pct / 100;
    });
    _syncBudgetPreview();
  }

  bool _matchesPercent(int pct) =>
      _budgetTouched == false && (_income * pct / 100) == _savingsAmount;

  Future<void> _save() async {
    setState(() => _saving = true);
    final income = context.read<IncomeProvider>();
    final savings = context.read<SavingsProvider>();
    final budget = context.read<BudgetProvider>();
    final auth = context.read<AuthProvider>();
    if (_income > 0) income.setJobIncome(_income);
    await savings.setPlan(enabled: _savingsAmount > 0, amount: _savingsAmount);
    if (_budget > 0) {
      // The user confirmed this limit — it must not be recomputed away
      // by the next income change.
      if (budget.autoBudgetEnabled) {
        await budget.setAutoBudgetEnabled(false);
      }
      budget.updateBudget(_budget);
    } else if (_income > 0) {
      // No budget typed: fall back to the automatic income − savings.
      budget.autoAdjust(_income, _savingsAmount);
    }
    await auth.markSetupDone();
    if (!mounted) return;
    setState(() => _saving = false);
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const MainShell()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    // No back arrow on purpose: this screen sits on top of an emptied
    // navigation stack (register/login were removed).
    return Scaffold(
      appBar: AppBar(
        title: const Text('Setup'),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              const Center(
                child: AppLogo(size: 64, variant: AppLogoVariant.markOnly),
              ),
              const SizedBox(height: 16),
              Text(
                'Set up your plan',
                style: TextStyles.h1(context).copyWith(fontSize: 26),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Your monthly income and budget — synced to your '
                'account, so you only do this once.',
                style: TextStyles.body(context,
                    color: AppColorsOf.secondaryText(context)),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              // ═══ MONTHLY INCOME ═══
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 6),
                child: Text('Monthly income', style: TextStyles.label(context)),
              ),
              _moneyField(
                controller: _incomeCtrl,
                hint: '0',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 20),
              // ═══ SAVINGS CHIPS (optional) ═══
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 6),
                child: Text('Monthly savings (optional)',
                    style: TextStyles.label(context)),
              ),
              Row(
                children: [
                  for (final pct in _savingsPercents) ...[
                    Expanded(
                      child: GestureDetector(
                        onTap: () => _pickSavings(pct),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _matchesPercent(pct)
                                ? AppColors.mint
                                : AppColorsOf.card(context),
                            border: Border.all(
                              color: _matchesPercent(pct)
                                  ? AppColors.mint
                                  : AppColorsOf.border(context),
                            ),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            pct == 0 ? 'None' : '$pct%',
                            style: TextStyles.caption(context,
                                    weight: FontWeight.w700)
                                .copyWith(
                              color: _matchesPercent(pct)
                                  ? Colors.white
                                  : AppColorsOf.secondaryText(context),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (pct != _savingsPercents.last)
                      const SizedBox(width: 8),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Text(
                _savingsAmount > 0
                    ? 'Saving ${Formatters.money(_savingsAmount)} every month'
                    : 'Pick a share of your income to set aside',
                style: TextStyles.caption(context)
                    .copyWith(color: AppColorsOf.tertiaryText(context)),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              // ═══ MONTHLY BUDGET (editable, pre-filled) ═══
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 6),
                child: Text('Monthly budget', style: TextStyles.label(context)),
              ),
              _moneyField(
                controller: _budgetCtrl,
                hint: '0',
                onChanged: (_) => setState(() => _budgetTouched = true),
              ),
              const SizedBox(height: 6),
              Text(
                _budgetTouched
                    ? 'Your budget stays as typed'
                    : 'Pre-filled as income − savings — edit freely',
                style: TextStyles.caption(context)
                    .copyWith(color: AppColorsOf.tertiaryText(context)),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              // ═══ LIVE PREVIEW ═══
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: AppGradients.heroCard(context),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Your monthly budget',
                      style: TextStyles.label(context)
                          .copyWith(color: Colors.white.withValues(alpha: 0.8)),
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        Formatters.money(_previewBudget),
                        style: TextStyles.moneyHero(context, color: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _budget > 0
                          ? 'Stays fixed until you edit it'
                          : _income > 0
                              ? 'Income − savings · grows with your income'
                              : 'Enter your income to see your budget',
                      style: TextStyles.caption(context).copyWith(
                          color: Colors.white.withValues(alpha: 0.75)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              PrimaryButton(
                label: 'Continue',
                icon: Icons.arrow_forward_rounded,
                loading: _saving,
                onPressed: _save,
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  double get _previewBudget {
    if (_budget > 0) return _budget;
    final target = _income - _savingsAmount;
    return target < 0 ? 0 : target;
  }

  Widget _moneyField({
    required TextEditingController controller,
    required String hint,
    required ValueChanged<String> onChanged,
  }) {
    return TextFormField(
      controller: controller,
      onChanged: onChanged,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
      ],
      style: TextStyles.money(context, size: 22),
      decoration: InputDecoration(
        prefixText: '${Formatters.currencySymbol} ',
        prefixStyle: TextStyles.money(context,
            size: 22, color: AppColorsOf.secondaryText(context)),
        hintText: hint,
      ),
    );
  }
}
