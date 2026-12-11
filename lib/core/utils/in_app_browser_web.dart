import 'dart:html' as html;

/// Heuristic in-app-browser detection for the Google OAuth guard.
///
/// Google rejects OAuth launches from embedded webviews (Instagram,
/// WhatsApp, Facebook, TikTok, QR scanners, ...) with a cryptic generic
/// "400 — request malformed" page. Detecting them here lets the app show
/// a clear instruction instead: open the site in Chrome/Safari first.
///
/// Markers are UA tokens those shells inject; real Chrome on Android has
/// no '; wv)' token, so it is not flagged.
bool looksLikeInAppBrowser() {
  final ua = html.window.navigator.userAgent.toLowerCase();
  const markers = [
    '; wv)', // Android WebView
    'fbav',
    'fban',
    'fb_iab',
    'fbios',
    'instagram',
    'tiktok',
    'musical_ly',
    'whatsapp',
    'snapchat',
    'line/',
    'duckduckgo',
    'webview',
    'pwa/',
    'miniapp',
  ];
  return markers.any(ua.contains);
}
