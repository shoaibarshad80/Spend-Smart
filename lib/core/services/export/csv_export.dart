/// Platform-adaptive CSV export facade.
///
/// - Web (GitHub Pages build): triggers a real browser download of the
///   CSV file via an anchor element.
/// - Mobile / desktop (dart:io): copies the CSV to the clipboard — the
///   app has no path_provider dependency, and a clipboard copy is the
///   most portable way to get the data out on mobile without adding one.
///
/// The conditional export keeps `dart:html` code out of native bundles
/// and `dart:io` code out of the web bundle, exactly like the OCR
/// engine facade in `../ocr/ocr_engine.dart`.
library;
export 'csv_export_common.dart';
export 'csv_export_stub.dart'
    if (dart.library.html) 'csv_export_web.dart'
    if (dart.library.io) 'csv_export_io.dart';
