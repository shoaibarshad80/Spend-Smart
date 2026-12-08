import 'dart:convert';
import 'dart:html' as html;

import 'csv_export_common.dart';

/// Web implementation — turns the CSV into a Blob and clicks a hidden
/// anchor so the browser saves it as a real file download.
Future<CsvExportResult> exportCsvFile(String filename, String csv) async {
  final bytes = utf8.encode(csv);
  final blob = html.Blob([bytes], 'text/csv;charset=utf-8');
  final url = html.Url.createObjectUrlFromBlob(blob);
  // `download` attribute makes the browser save the file instead of
  // navigating to it. The anchor is never attached to the DOM.
  final anchor = html.AnchorElement(href: url)
    ..setAttribute('download', filename)
    ..click();
  html.Url.revokeObjectUrl(url);
  return CsvExportResult(
    downloaded: true,
    message: 'Downloaded $filename',
  );
}
