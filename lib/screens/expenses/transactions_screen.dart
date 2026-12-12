import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_strings.dart';
import '../../core/motion/haptics.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/text_styles.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_back_button.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/staggered_entrance.dart';
import '../../data/sample_data.dart';
import '../../models/category.dart';
import '../../models/expense.dart';
import '../../providers/expense_provider.dart';
import 'edit_expense_screen.dart';
import 'expense_details_screen.dart';

class TransactionsScreen extends StatefulWidget {
  final String? initialFilter;

  const TransactionsScreen({super.key, this.initialFilter});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  final _searchCtrl = TextEditingController();
  String _search = '';
  late String _filter;
  int _monthFilter = 0; // 0=All time, 1=This month, 2=Last month

  static const _monthFilters = ['All time', 'This month', 'Last month'];

  static const _filters = [
    AppStrings.all,
    AppStrings.food,
    AppStrings.transport,
    AppStrings.groceries,
    AppStrings.bills,
    'Entertainment',
    'Internet',
    'Shopping',
    // NEW: contributions to savings goals are recorded as 'savings'
    // expenses — they get their own filter chip.
    'Savings',
    AppStrings.others,
  ];

  static const _catIdToLabel = {
    'food': AppStrings.food,
    'transport': AppStrings.transport,
    'groceries': AppStrings.groceries,
    'bills': AppStrings.bills,
    'entertainment': 'Entertainment',
    'internet': 'Internet',
    'shopping': 'Shopping',
    'savings': 'Savings',
    'others': AppStrings.others,
  };

  static const _filterCatIds = {
    AppStrings.all: null,
    AppStrings.food: 'food',
    AppStrings.transport: 'transport',
    AppStrings.bills: 'bills',
    AppStrings.groceries: 'groceries',
    'Entertainment': 'entertainment',
    'Internet': 'internet',
    'Shopping': 'shopping',
    'Savings': 'savings',
    AppStrings.others: 'others',
  };

  @override
  void initState() {
    super.initState();
    _filter = (widget.initialFilter != null &&
            _catIdToLabel.containsKey(widget.initialFilter))
        ? _catIdToLabel[widget.initialFilter!]!
        : AppStrings.all;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<Expense> _applyFilters(List<Expense> all) {
    var out = List<Expense>.of(all);
    final catId = _filterCatIds[_filter];
    if (catId != null) {
      out = out.where((e) => e.categoryId == catId).toList();
    }
    if (_monthFilter != 0) {
      final now = DateTime.now();
      final m = _monthFilter == 1 ? now : DateTime(now.year, now.month - 1);
      out = out
          .where((e) => e.date.year == m.year && e.date.month == m.month)
          .toList();
    }
    if (_search.trim().isNotEmpty) {
      final q = _search.trim().toLowerCase();
      out = out
          .where((e) =>
              e.title.toLowerCase().contains(q) ||
              (e.note?.toLowerCase().contains(q) ?? false))
          .toList();
    }
    out.sort((a, b) => b.date.compareTo(a.date));
    return out;
  }

  List<MapEntry<String, List<Expense>>> _groupByDate(List<Expense> expenses) {
    final groups = <String, List<Expense>>{};
    for (final e in expenses) {
      final key = '${e.date.year}-${e.date.month}-${e.date.day}';
      groups.putIfAbsent(key, () => []).add(e);
    }
    return groups.entries.toList()
      ..sort((a, b) {
        final pa = a.key.split('-');
        final pb = b.key.split('-');
        final da = DateTime(int.parse(pa[0]), int.parse(pa[1]), int.parse(pa[2]));
        final db = DateTime(int.parse(pb[0]), int.parse(pb[1]), int.parse(pb[2]));
        return db.compareTo(da);
      });
  }

  String _dateLabel(String key) {
    final parts = key.split('-');
    final date =
        DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final d = DateTime(date.year, date.month, date.day);
    if (d == today) return 'Today';
    if (d == yesterday) return 'Yesterday';
    return Formatters.dateShort(date);
  }

  double _dayTotal(List<Expense> expenses) =>
      expenses.fold(0.0, (s, e) => s + e.amount);

  /// Rounded action backdrop revealed behind a row while it is swiped.
  /// [alignment] start = edit (icon on the left), end = delete (icon on
  /// the right). Rounded corners keep the backdrop inside the card.
  Widget _swipeBackground(
    BuildContext context, {
    required Color color,
    required IconData icon,
    required String label,
    required MainAxisAlignment alignment,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        color: color.withValues(alpha: 0.12),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          mainAxisAlignment: alignment,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyles.caption(context, weight: FontWeight.w700)
                  .copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }

  void _deleteExpense(Expense expense) {
    final prov = context.read<ExpenseProvider>();
    final deleted = expense;
    Haptics.heavy();
    prov.deleteExpense(expense.id);

    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    // Undo popup lives at the BOTTOM of the screen (floating snackbar)
    // and auto-dismisses after exactly 5 seconds — tap UNDO to restore.
    messenger.showSnackBar(SnackBar(
      content: Text('Deleted ${Formatters.money(expense.amount)} expense'),
      duration: const Duration(seconds: 5),
      behavior: SnackBarBehavior.floating,
      action: SnackBarAction(
        label: 'UNDO',
        textColor: AppColors.primaryIndigo,
        onPressed: () {
          prov.addExpense(deleted);
          Haptics.selection();
        },
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final expenses = context.watch<ExpenseProvider>();
    final all = expenses.expenses;
    final filtered = _applyFilters(all);
    final grouped = _groupByDate(filtered);
    final monthTotal = expenses.totalSpent;
    final filteredTotal =
        filtered.fold<double>(0.0, (s, e) => s + e.amount);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Transactions'),
        // Transactions is a bottom-nav tab — no back arrow (it was a dead
        // affordance that did nothing when tapped as a tab).
        // UPDATED for design consistency: the same AppBackButton used on
        // Analytics now sits here too — as a tab it restarts on Home
        // instead of doing nothing.
        leading: const AppBackButton(),
        // Trailing: compact item count badge
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primaryIndigo.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${filtered.length}',
                  style: TextStyles.caption(context, weight: FontWeight.w700)
                      .copyWith(color: AppColors.primaryIndigo),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // ═══ COMPACT SUMMARY STRIP ═══
            // Merged item count + month total + day count into ONE row.
            // Was previously 2 separate rows (~80px). Now ~40px — saves 40px.
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.primaryIndigo.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: AppColors.primaryIndigo.withValues(alpha: 0.10)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.trending_down_rounded,
                        size: 14, color: AppColors.danger),
                    const SizedBox(width: 6),
                    // Flexible — large text scales used to overflow the strip.
                    Flexible(
                      child: Text(
                          '${Formatters.money(monthTotal)} this month',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyles.caption(context,
                              weight: FontWeight.w700)),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${grouped.length} ${grouped.length == 1 ? 'day' : 'days'}',
                      style: TextStyles.caption(context).copyWith(
                          color: AppColorsOf.tertiaryText(context), fontSize: 10),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            // ═══ MONTH FILTER + total of the visible list ═══
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Row(
                children: [
                  for (int i = 0; i < _monthFilters.length; i++) ...[
                    GestureDetector(
                      onTap: () {
                        Haptics.selection();
                        setState(() => _monthFilter = i);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: _monthFilter == i
                              ? AppColors.primaryIndigo.withValues(alpha: 0.14)
                              : Colors.transparent,
                          border: Border.all(
                            color: _monthFilter == i
                                ? AppColors.primaryIndigo
                                : AppColorsOf.border(context),
                          ),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          _monthFilters[i],
                          style:
                              TextStyles.caption(context, weight: FontWeight.w700)
                                  .copyWith(
                            color: _monthFilter == i
                                ? AppColors.primaryIndigo
                                : AppColorsOf.secondaryText(context),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  const Spacer(),
                  Text(
                    '${filtered.isEmpty ? '' : '· '}${Formatters.money(filteredTotal)}',
                    style: TextStyles.caption(context, weight: FontWeight.w700)
                        .copyWith(color: AppColorsOf.secondaryText(context)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            // ═══ SEARCH BAR (compact) ═══
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: SizedBox(
                height: 44,
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _search = v),
                  style: TextStyles.body(context).copyWith(fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'Search transactions',
                    hintStyle: TextStyles.caption(context).copyWith(fontSize: 13),
                    prefixIcon:
                        const Icon(Icons.search_rounded, size: 18),
                    prefixIconConstraints:
                        const BoxConstraints(minWidth: 36),
                    isDense: true,
                    contentPadding:
                        const EdgeInsets.symmetric(vertical: 8),
                    suffixIcon: _search.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 16),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _search = '');
                            },
                          )
                        : null,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            // ═══ FILTER CHIPS ═══
            SizedBox(
              // 44px keeps the chips tappable (36px was too small).
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: _filters.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (_, i) {
                  final f = _filters[i];
                  final sel = _filter == f;
                  return GestureDetector(
                    onTap: () {
                      Haptics.selection();
                      setState(() => _filter = f);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: sel
                            ? AppColors.primaryIndigo
                            : AppColorsOf.card(context),
                        border: Border.all(
                          color: sel
                              ? AppColors.primaryIndigo
                              : AppColorsOf.border(context),
                        ),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        f,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyles.caption(context, weight: FontWeight.w600)
                            .copyWith(
                          color: sel
                              ? Colors.white
                              : AppColorsOf.secondaryText(context),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 6),
            // ═══ SWIPE HINT ═══
            // Discoverability aid for the swipe gestures on each row:
            // swipe left deletes (with a 5s undo snackbar), swipe right
            // opens the edit screen. Tap still expands the inline buttons.
            //
            // UPDATED: swiping the row (EITHER direction) now opens one
            // action sheet with three options — Delete / Edit / Cancel —
            // and a plain tap opens the details page. No more tap-menu.
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 2),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.swipe_left_rounded,
                      size: 14, color: AppColorsOf.tertiaryText(context)),
                  const SizedBox(width: 4),
                  Text(
                    'Swipe for actions · tap for details',
                    style: TextStyles.caption(context).copyWith(
                        fontSize: 10,
                        color: AppColorsOf.tertiaryText(context)),
                  ),
                ],
              ),
            ),
            // ═══ TRANSACTION LIST ═══
            // Each tile is now TAP-TO-EXPAND — tap to reveal Delete + Edit
            // buttons inline. Much more discoverable than swipe.
            //
            // On top of that every row is also swipeable (added later):
            // swipe right to edit, swipe left to delete — kept behind a
            // confirm dialog + undo snackbar so a stray swipe never
            // loses data.
            //
            // UPDATED: tap-to-expand is retired. Swiping the row (either
            // direction) opens the 3-option action sheet (Delete / Edit /
            // Cancel) and a plain tap opens the details screen. Deleting
            // from the sheet still fires the 5-second undo snackbar so a
            // stray swipe never loses data.
            Expanded(
              child: filtered.isEmpty
                  ? EmptyState(
                      icon: all.isEmpty
                          ? Icons.receipt_long_rounded
                          : Icons.search_off_rounded,
                      title: all.isEmpty
                          ? 'No expenses yet'
                          : 'No transactions found',
                      subtitle: all.isEmpty
                          ? 'Tap the + button to record your first expense.'
                          : 'Try a different search or filter.',
                    )
                  : RefreshIndicator(
                      color: AppColors.primaryIndigo,
                      backgroundColor: AppColorsOf.card(context),
                      onRefresh: () async {
                        Haptics.selection();
                        await Future.delayed(
                            const Duration(milliseconds: 600));
                        setState(() {});
                      },
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 120),
                        itemCount: grouped.length,
                        itemBuilder: (_, gi) {
                          final group = grouped[gi];
                          final label = _dateLabel(group.key);
                          final total = _dayTotal(group.value);
                          return Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.stretch,
                            children: [
                              // Date header + daily total
                              Padding(
                                padding: const EdgeInsets.only(
                                    top: 10, bottom: 6),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(label,
                                        style: TextStyles.caption(context,
                                                weight: FontWeight.w700)
                                            .copyWith(
                                                color: AppColorsOf
                                                    .secondaryText(context))),
                                    Text(
                                        '-${Formatters.money(total)}',
                                        style: TextStyles.caption(context,
                                                weight: FontWeight.w700)
                                            .copyWith(
                                              color: AppColors.danger,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures()
                                              ],
                                            )),
                                  ],
                                ),
                              ),
                              // Day group card with tap-to-expand tiles
                              GlassCard(
                                padding: EdgeInsets.zero,
                                child: Column(
                                  children: [
                                    for (int i = 0;
                                        i < group.value.length;
                                        i++) ...[
                                      StaggeredEntrance(
                                        index: i,
                                        child: Dismissible(
                                          // Stable per-expense key so the
                                          // swipe state survives rebuilds.
                                          key: ValueKey(
                                              'tx-${group.value[i].id}'),
                                          direction:
                                              DismissDirection.horizontal,
                                          // UPDATED: both swipe directions
                                          // open the SAME action sheet —
                                          // three options: Delete / Edit /
                                          // Cancel. The row only leaves the
                                          // list when Delete is picked
                                          // (which still fires the 5s undo
                                          // snackbar); Edit pushes the edit
                                          // screen and Cancel snaps back.
                                          background: _swipeBackground(
                                            context,
                                            color: AppColors.primaryIndigo,
                                            icon: Icons.more_horiz_rounded,
                                            label: 'Options',
                                            alignment: MainAxisAlignment.start,
                                          ),
                                          secondaryBackground: _swipeBackground(
                                            context,
                                            color: AppColors.primaryIndigo,
                                            icon: Icons.more_horiz_rounded,
                                            label: 'Options',
                                            alignment: MainAxisAlignment.end,
                                          ),
                                          confirmDismiss: (direction) async {
                                            Haptics.selection();
                                            // null = sheet dismissed by
                                            // tapping outside — treated
                                            // exactly like Cancel.
                                            final action =
                                                await _showRowActionSheet(
                                                    context,
                                                    group.value[i]) ??
                                                _RowAction.cancel;
                                            if (!context.mounted) return false;
                                            switch (action) {
                                              case _RowAction.delete:
                                                Haptics.heavy();
                                                _deleteExpense(group.value[i]);
                                                return true;
                                              case _RowAction.edit:
                                                Navigator.of(context).push(
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        EditExpenseScreen(
                                                            expenseId: group
                                                                .value[i].id),
                                                  ),
                                                );
                                                return false; // keep the row
                                              case _RowAction.cancel:
                                                return false; // keep the row
                                            }
                                          },
                                          child: _TransactionTile(
                                            expense: group.value[i],
                                            category: SampleData.categoryById(
                                                group.value[i].categoryId),
                                          ),
                                        ),
                                      ),
                                      if (i !=
                                          group.value.length - 1)
                                        Divider(
                                          height: 1,
                                          indent: 12,
                                          endIndent: 12,
                                          color: AppColorsOf.divider(context),
                                        ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// _ExpandableTransactionTile — TAP TO REVEAL Delete + Edit buttons.
//
// Default state: shows icon + title + date + amount (same as before).
// Expanded state (after tap): shows a divider + Edit + Delete buttons
// below the tile content. Tap again to collapse.
//
// This replaces the SwipeToRevealActions pattern which was not
// discoverable — the user didn't know they could swipe. Tapping is
// the natural interaction.
//
// UPDATED (Tabussam): the tap-to-expand menu is retired. Actions now
// live behind the SWIPE gesture — either direction opens the 3-option
// sheet (Delete / Edit / Cancel, see _showRowActionSheet) — and a
// plain tap opens the expense details screen. The widget is renamed
// _TransactionTile and simplified back to a stateless row.
// ═══════════════════════════════════════════════════════════════════

// ═══════════════════════════════════════════════════════════════════
// _RowAction + _showRowActionSheet — the three swipe options.
//
// Swiping a row in ANY direction opens this sheet. Delete removes the
// expense (the 5-second UNDO snackbar is the safety net), Edit pushes
// the edit screen, Cancel snaps the row back untouched. Nothing is
// ever lost by an accidental swipe.
// ═══════════════════════════════════════════════════════════════════
enum _RowAction { delete, edit, cancel }

Future<_RowAction?> _showRowActionSheet(
    BuildContext context, Expense expense) {
  return showModalBottomSheet<_RowAction>(
    context: context,
    backgroundColor: AppColorsOf.card(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: AppColorsOf.tertiaryText(sheetContext)
                      .withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            // Expense summary header
            Text(
              '${expense.title} · -${Formatters.money(expense.amount)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style:
                  TextStyles.body(sheetContext, weight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            // ── Option 1: Edit ──
            _sheetAction(
              sheetContext,
              icon: Icons.edit_outlined,
              label: 'Edit',
              color: AppColors.primaryIndigo,
              onTap: () => Navigator.pop(sheetContext, _RowAction.edit),
            ),
            const SizedBox(height: 8),
            // ── Option 2: Delete ──
            _sheetAction(
              sheetContext,
              icon: Icons.delete_outline_rounded,
              label: 'Delete',
              color: AppColors.danger,
              onTap: () => Navigator.pop(sheetContext, _RowAction.delete),
            ),
            const SizedBox(height: 8),
            // ── Option 3: Cancel ──
            _sheetAction(
              sheetContext,
              icon: Icons.close_rounded,
              label: 'Cancel',
              color: AppColorsOf.secondaryText(sheetContext),
              onTap: () => Navigator.pop(sheetContext, _RowAction.cancel),
            ),
          ],
        ),
      ),
    ),
  );
}

/// One rounded row inside the swipe action sheet.
Widget _sheetAction(
  BuildContext context, {
  required IconData icon,
  required String label,
  required Color color,
  required VoidCallback onTap,
}) {
  return Material(
    color: Colors.transparent,
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () {
        Haptics.selection();
        onTap();
      },
      child: Container(
        // 48px+ rows keep the three options near the 44px tap minimum.
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          border: Border.all(color: color.withValues(alpha: 0.20), width: 1),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 12),
            Text(
              label,
              style: TextStyles.body(context, weight: FontWeight.w700)
                  .copyWith(color: color),
            ),
          ],
        ),
      ),
    ),
  );
}

class _TransactionTile extends StatelessWidget {
  final Expense expense;
  final Category category;

  const _TransactionTile({
    required this.expense,
    required this.category,
  });

  void _openDetails(BuildContext context) {
    Haptics.selection();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ExpenseDetailsScreen(expenseId: expense.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _openDetails(context),
        // ─── Tile content (always visible) ───
        child: Padding(
          padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              // Category icon
              Hero(
                tag: 'expense-icon-${expense.id}',
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: category.color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: Icon(category.icon,
                      color: category.color, size: 20),
                ),
              ),
              const SizedBox(width: 10),
              // Title + date
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      expense.title,
                      style: TextStyles.body(context,
                          weight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      Formatters.relativeDateTime(expense.date),
                      style: TextStyles.caption(context)
                          .copyWith(fontSize: 10),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Amount (red with - prefix)
              Flexible(
                child: Text(
                  '-${Formatters.money(expense.amount)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyles.body(context, weight: FontWeight.w700)
                      .copyWith(
                    color: AppColors.danger,
                    fontFeatures: const [
                      FontFeature.tabularFigures()
                    ],
                  ),
                ),
              ),
              // Chevron — tap opens the details screen
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: AppColorsOf.tertiaryText(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

