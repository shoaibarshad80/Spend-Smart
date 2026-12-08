import '../../../data/sample_data.dart';
import '../../../models/expense.dart';
import '../../../models/income_entry.dart';

/// Result of a CSV export attempt, shown to the user in a snackbar.
class CsvExportResult {
  /// True when a file was actually downloaded (web); false when the
  /// content was only copied to the clipboard (mobile fallback).
  final bool downloaded;
  final String message;
  const CsvExportResult({required this.downloaded, required this.message});
}

/// Builds a spreadsheet-friendly CSV with every expense and income entry.
///
/// Columns: Type, Date, Title, Category, Amount (raw number with a dot
/// decimal so Excel / Sheets parse it cleanly, no currency symbols).
String buildTransactionsCsv({
  required List<Expense> expenses,
  required List<IncomeEntry> incomes,
}) {
  final buffer = StringBuffer();
  buffer.writeln('Type,Date,Title,Category,Amount');
  // Oldest first so the file reads chronologically when opened.
  final sortedExpenses = List<Expense>.of(expenses)
    ..sort((a, b) => a.date.compareTo(b.date));
  for (final e in sortedExpenses) {
    final category = SampleData.categoryById(e.categoryId).name;
    buffer.writeln([
      'Expense',
      _isoDate(e.date),
      _escape(e.title),
      _escape(category),
      e.amount.toStringAsFixed(2),
    ].join(','));
  }
  final sortedIncomes = List<IncomeEntry>.of(incomes)
    ..sort((a, b) => a.date.compareTo(b.date));
  for (final i in sortedIncomes) {
    buffer.writeln([
      'Income',
      _isoDate(i.date),
      _escape(i.source),
      'Income',
      i.amount.toStringAsFixed(2),
    ].join(','));
  }
  return buffer.toString();
}

String _isoDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Quotes a CSV cell and escapes embedded quotes/commas so titles like
/// `Lunch, coffee` stay in one column.
String _escape(String s) => '"${s.replaceAll('"', '""')}"';
