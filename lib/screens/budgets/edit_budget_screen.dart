import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_strings.dart';
import '../../core/motion/haptics.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/text_styles.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/primary_button.dart';
import '../../providers/budget_provider.dart';

class EditBudgetScreen extends StatefulWidget {
  const EditBudgetScreen({super.key});

  @override
  State<EditBudgetScreen> createState() => _EditBudgetScreenState();
}

class _EditBudgetScreenState extends State<EditBudgetScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountCtrl;
  late final BudgetProvider _budgetRef;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final current = context.read<BudgetProvider>().monthlyLimit;
    _amountCtrl = TextEditingController(
        text: current == current.roundToDouble()
            ? current.toStringAsFixed(0)
            : current.toStringAsFixed(2));
    // Keep the field in sync while auto-budget recomputes the limit
    // (e.g. income or savings change on another screen/device).
    _budgetRef = context.read<BudgetProvider>();
    _budgetRef.addListener(_syncFieldFromBudget);
  }

  void _syncFieldFromBudget() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final limit = context.read<BudgetProvider>().monthlyLimit;
      final parsed = double.tryParse(_amountCtrl.text) ?? -1;
      if ((parsed - limit).abs() > 0.01) {
        setState(() {
          _amountCtrl.text = limit == limit.roundToDouble()
              ? limit.toStringAsFixed(0)
              : limit.toStringAsFixed(2);
        });
      }
    });
  }

  @override
  void dispose() {
    _budgetRef.removeListener(_syncFieldFromBudget);
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    await Future.delayed(const Duration(milliseconds: 350));
    if (!mounted) return;
    final v = double.parse(_amountCtrl.text.trim());
    final budget = context.read<BudgetProvider>();
    // A manual save turns auto-budget off, otherwise the next income
    // change would immediately overwrite the value just typed.
    if (budget.autoBudgetEnabled) {
      await budget.setAutoBudgetEnabled(false);
    }
    budget.updateBudget(v);
    setState(() => _saving = false);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text(AppStrings.budgetUpdated)),
    );
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final auto = context.watch<BudgetProvider>().autoBudgetEnabled;
    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.editBudget),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                // ═══ AUTO-BUDGET SWITCH (added per user request) ═══
                // ON: the budget recalculates itself as income − savings
                // whenever income or the savings plan change. OFF: the
                // typed limit stays fixed until edited again.
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: auto
                        ? AppColors.mint.withValues(alpha: 0.08)
                        : AppColorsOf.card(context).withValues(alpha: 0.5),
                    border: Border.all(
                      color: auto
                          ? AppColors.mint.withValues(alpha: 0.4)
                          : AppColorsOf.border(context),
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.auto_graph_rounded,
                        color: auto
                            ? AppColors.mint
                            : AppColorsOf.tertiaryText(context),
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Auto budget',
                                style: TextStyles.body(context,
                                    weight: FontWeight.w600)),
                            const SizedBox(height: 2),
                            Text(
                              auto
                                  ? 'Follows your income: income − savings'
                                  : 'Fixed amount you set manually',
                              style: TextStyles.caption(context).copyWith(
                                  color:
                                      AppColorsOf.tertiaryText(context)),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: auto,
                        activeThumbColor: AppColors.mint,
                        onChanged: (v) {
                          Haptics.selection();
                          context
                              .read<BudgetProvider>()
                              .setAutoBudgetEnabled(v);
                        },
                      ),
                    ],
                  ),
                ),
                _AmountField(controller: _amountCtrl),
                const SizedBox(height: 16),
                // Period display (read-only)
                _readRow(context, AppStrings.budgetPeriod, AppStrings.budgetMonthly,
                    Icons.calendar_month_rounded),
                const SizedBox(height: 24),
                PrimaryButton(
                  label: AppStrings.save,
                  icon: Icons.check_rounded,
                  loading: _saving,
                  onPressed: _save,
                ),
                const SizedBox(height: 16),
                Text(
                  'Current budget: ${Formatters.money(context.read<BudgetProvider>().monthlyLimit)}',
                  style: TextStyles.caption(context),
                  textAlign: TextAlign.center,
                ),
                // Auto-budget note so the manual value's lifetime is clear.
                if (auto)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Auto budget is on — this changes with your income',
                      style: TextStyles.caption(context).copyWith(
                          color: AppColorsOf.tertiaryText(context),
                          fontSize: 10),
                      textAlign: TextAlign.center,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _readRow(BuildContext context, String label, String value, IconData icon) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(label, style: TextStyles.label(context)),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: AppColorsOf.card(context).withValues(alpha: 0.5),
            border: Border.all(color: AppColorsOf.border(context)),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Icon(icon, color: AppColors.blue, size: 20),
              const SizedBox(width: 12),
              Text(value, style: TextStyles.body(context, weight: FontWeight.w600)),
            ],
          ),
        ),
      ],
    );
  }
}

class _AmountField extends StatelessWidget {
  final TextEditingController controller;
  const _AmountField({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(AppStrings.monthlyLimit, style: TextStyles.label(context)),
        ),
        TextFormField(
          controller: controller,
          validator: Validators.amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
          ],
          style: TextStyles.money(context, size: 22),
          decoration: InputDecoration(
            prefixText: '${Formatters.currencySymbol} ',
            prefixStyle: TextStyles.money(context, size: 22,
                color: AppColorsOf.secondaryText(context)),
            hintText: '25000',
          ),
        ),
      ],
    );
  }
}
