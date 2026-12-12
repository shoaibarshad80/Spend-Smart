/// Platform-safe switch for the in-app-browser check.
/// See [looksLikeInAppBrowser] — web implementation detects Instagram,
/// WhatsApp, Facebook, TikTok, ... webviews; on non-web platforms it
/// always answers false.
library;
export 'in_app_browser_stub.dart'
    if (dart.library.html) 'in_app_browser_web.dart';
