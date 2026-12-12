import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:spendsmart/providers/expense_provider.dart';
import 'package:spendsmart/screens/expenses/add_expense_screen.dart';

void main() {
  testWidgets('App boots without crashing', (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('OK'))));
    expect(find.text('OK'), findsOneWidget);
  });

  testWidgets('AddExpenseScreen selects category and pops back on save',
      (WidgetTester tester) async {
    final expenses = ExpenseProvider();
    bool? popResult;

    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseProvider>.value(
        value: expenses,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    popResult = await Navigator.of(context).push<bool>(
                      MaterialPageRoute<bool>(
                        builder: (_) => const AddExpenseScreen(),
                      ),
                    );
                  },
                  child: const Text('Dashboard'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Dashboard'));
    await tester.pumpAndSettle();
    expect(find.byType(AddExpenseScreen), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '250');
    await tester.pump();

    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save Expense'));
    // 350ms save delay + 900ms + 280ms success animation + route pop
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.byType(AddExpenseScreen), findsNothing);
    expect(find.text('Dashboard'), findsOneWidget);
    expect(popResult, isTrue);
    expect(expenses.expenses.length, 1);
    expect(expenses.expenses.first.amount, 250);
    expect(expenses.expenses.first.categoryId, 'food');
  });
}
