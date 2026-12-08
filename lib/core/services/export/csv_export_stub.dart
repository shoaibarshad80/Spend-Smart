import 'package:flutter/services.dart';
import 'csv_export_common.dart';

/// Fallback for platforms that expose neither dart:io nor dart:html.
/// Behaves like the io implementation: copy the CSV to the clipboard.
Future<CsvExportResult> exportCsvFile(String filename, String csv) async {
  await Clipboard.setData(ClipboardData(text: csv));
  return CsvExportResult(
    downloaded: false,
    message: 'CSV copied to clipboard ($filename)',
  );
}
