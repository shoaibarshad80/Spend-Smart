import '../../models/expense.dart';
import '../../models/goal.dart';
import '../../providers/expense_provider.dart';
import '../../providers/goal_provider.dart';

/// Bridges the savings-goals flow with the spending ledger.
///
/// When the user adds money to a savings goal, that cash leaves the
/// spendable budget — so a matching "Savings" expense is recorded.
/// Effects of recording:
///   • the contribution shows up in the Activity / Transactions history
///   • "spent this month" grows, so the remaining budget shrinks by the
///     same amount (the deduction the user asked for)
///   • analytics treat Savings as its own category with its own filter
///
/// [undoGoalContribution] reverses BOTH sides if the user taps UNDO
/// inside the 5-second snackbar window: the ledger entry is deleted and
/// the goal's savedAmount is restored to its pre-contribution value.
///
/// Pure functions on top of the two providers — no BuildContext needed,
/// so undo closures stay valid even after the originating screen (or
/// bottom sheet) has been popped.

/// Records a goal contribution in the ledger and returns the created
/// expense (pass it to [undoGoalContribution] to reverse).
Expense recordGoalContribution({
  required ExpenseProvider expenseProvider,
  required Goal goal,
  required double amount,
}) {
  final expense = Expense(
    // Same id scheme the Add Expense screen uses.
    id: 'e${DateTime.now().millisecondsSinceEpoch}',
    title: 'Savings · ${goal.name}',
    amount: amount,
    categoryId: 'savings',
    date: DateTime.now(),
    note: 'Added to the "${goal.name}" savings goal',
  );
  expenseProvider.addExpense(expense);
  return expense;
}

/// Reverses a contribution: removes the ledger entry and restores the
/// goal to the exact state it had before the money was added.
void undoGoalContribution({
  required ExpenseProvider expenseProvider,
  required GoalProvider goalProvider,
  required Expense expense,
  required Goal goalBefore,
}) {
  expenseProvider.deleteExpense(expense.id);
  goalProvider.updateGoal(goalBefore);
}
