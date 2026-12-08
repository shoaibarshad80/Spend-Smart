import 'package:flutter/services.dart';
import 'csv_export_common.dart';

/// Mobile / desktop implementation — copies the CSV to the clipboard.
///
/// A real file save would need a path_provider / file_picker dependency
/// that the app deliberately avoids; the clipboard keeps the export
/// dependency-free and works everywhere Flutter's services run.
Future<CsvExportResult> exportCsvFile(String filename, String csv) async {
  await Clipboard.setData(ClipboardData(text: csv));
  return CsvExportResult(
    downloaded: false,
    message: 'CSV copied to clipboard ($filename)',
  );
}
