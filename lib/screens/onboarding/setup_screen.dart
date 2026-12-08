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
/// login when it was skipped before). Asks for the monthly income and
/// an optional savings amount; the budget then builds itself as
/// income − savings and keeps following income automatically. A fixed
/// budget can be chosen instead via the link at the bottom.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _incomeCtrl = TextEditingController();
  final _budgetCtrl = TextEditingController();
  bool _useFixedBudget = false;
  double _savingsAmount = 0;
  bool _saving = false;

  static const _savingsPercents = [0, 10, 20, 30];

  double get _income => double.tryParse(_incomeCtrl.text.trim()) ?? 0;

  @override
  void dispose() {
    _incomeCtrl.dispose();
    _budgetCtrl.dispose();
    super.dispose();
  }

  Future<void> _save({required bool skip}) async {
    setState(() => _saving = true);
    if (!skip) {
      final income = context.read<IncomeProvider>();
      final savings = context.read<SavingsProvider>();
      final budget = context.read<BudgetProvider>();
      if (_useFixedBudget) {
        // Fixed mode: auto-budget off, the typed limit stands until the
        // user edits it again in Budget Settings.
        final fixed = double.tryParse(_budgetCtrl.text.trim()) ?? 0;
        await budget.setAutoBudgetEnabled(false);
        if (fixed > 0) budget.updateBudget(fixed);
      } else {
        if (_income > 0) income.setJobIncome(_income);
        await savings.setPlan(
            enabled: _savingsAmount > 0, amount: _savingsAmount);
        // The budget adjusts itself through the provider binder in
        // main.dart (income − savings) — nothing else to do here.
      }
    }
    await context.read<AuthProvider>().markSetupDone();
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
    // navigation stack (register/login were removed), so there is no
    // page behind it. "Skip for now" is the deliberate way forward.
    return Scaffold(
      appBar: AppBar(
        title: const Text('Setup'),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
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
                'Tell us your monthly income and how much you want to '
                'save — your budget builds itself and grows with you.',
                style: TextStyles.body(context,
                    color: AppColorsOf.secondaryText(context)),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              if (!_useFixedBudget) ...[
                // ═══ MONTHLY INCOME ═══
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 6),
                  child:
                      Text('Monthly income', style: TextStyles.label(context)),
                ),
                _moneyField(
                  controller: _incomeCtrl,
                  hint: '0',
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 20),
                // ═══ SAVINGS CHIPS ═══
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
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _savingsAmount = _income * pct / 100;
                            });
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding:
                                const EdgeInsets.symmetric(vertical: 10),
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
              ] else ...[
                // ═══ FIXED BUDGET ═══
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 6),
                  child: Text('Fixed monthly budget',
                      style: TextStyles.label(context)),
                ),
                _moneyField(
                  controller: _budgetCtrl,
                  hint: '25000',
                  onChanged: (_) => setState(() {}),
                ),
              ],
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
                      _useFixedBudget ? 'Your budget' : 'Your monthly budget',
                      style: TextStyles.label(context)
                          .copyWith(color: Colors.white.withOpacity(0.8)),
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _previewBudget > 0
                            ? Formatters.money(_previewBudget)
                            : Formatters.money(0),
                        style: TextStyles.moneyHero(context,
                            color: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _useFixedBudget
                          ? 'Stays fixed until you edit it'
                          : _income > 0
                              ? 'Income − savings · grows with your income'
                              : 'Enter your income to see your budget',
                      style: TextStyles.caption(context).copyWith(
                          color: Colors.white.withOpacity(0.75)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              // Switch between the automatic plan and a fixed budget.
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _useFixedBudget = !_useFixedBudget);
                },
                child: Text(
                  _useFixedBudget
                      ? 'Use automatic budget from income instead'
                      : 'Prefer a fixed budget instead?',
                  style: TextStyles.caption(context, weight: FontWeight.w700)
                      .copyWith(color: AppColors.primaryIndigo),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 20),
              PrimaryButton(
                label: 'Continue',
                icon: Icons.arrow_forward_rounded,
                loading: _saving,
                onPressed: () => _save(skip: false),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _saving ? null : () => _save(skip: true),
                child: Text(
                  'Skip for now',
                  style: TextStyles.caption(context)
                      .copyWith(color: AppColorsOf.tertiaryText(context)),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  double get _previewBudget {
    if (_useFixedBudget) {
      return double.tryParse(_budgetCtrl.text.trim()) ?? 0;
    }
    final target = _income - _savingsAmount;
    return target < 0 ? 0 : target;
  }

  bool _matchesPercent(int pct) => (_income * pct / 100) == _savingsAmount;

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
        prefixStyle: TextStyles.money(context, size: 22,
            color: AppColorsOf.secondaryText(context)),
        hintText: hint,
      ),
    );
  }
}
