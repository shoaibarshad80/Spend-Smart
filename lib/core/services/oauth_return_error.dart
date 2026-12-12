import 'oauth_url.dart' show cleanUrl;

/// OAuth error returns from Google / Supabase.
///
/// When the server-side token exchange fails (typically a wrong Google
/// Client Secret in the Supabase dashboard, Authentication → Providers →
/// Google), the browser is sent back to the app at
/// `.../?error=server_error&error_description=...`. With those parameters
/// still in the URL the Supabase client's URL listener throws an uncaught
/// error during start-up — `main()` never reaches `runApp` and the user
/// sees a blank page.
///
/// [capture] must run BEFORE `SupabaseService.init()`: it strips the
/// error parameters from the address bar (so the client boots cleanly)
/// and keeps a user-facing message for the splash screen to surface on
/// the login screen.
class OAuthReturnError {
  OAuthReturnError._();

  /// Friendly message for the last failed OAuth return, or null.
  static String? message;

  /// Inspects [uri] (the page URL at boot). Returns the captured message
  /// — null when the URL carries no OAuth error.
  static String? capture(Uri uri) {
    final fragParams = uri.fragment.isNotEmpty
        ? Uri.splitQueryString(uri.fragment)
        : const <String, String>{};
    final error = uri.queryParameters['error'] ?? fragParams['error'];
    if (error == null) return null;
    final description = uri.queryParameters['error_description'] ??
        fragParams['error_description'] ??
        '';
    message = _friendly(error, description);
    cleanUrl(uri, const ['error', 'error_code', 'error_description']);
    return message;
  }

  static String _friendly(String error, String description) {
    final d = description.toLowerCase();
    if (error == 'access_denied' || d.contains('user denied')) {
      return 'Google sign-in was cancelled — try again any time.';
    }
    if (error == 'server_error' || d.contains('exchange')) {
      return 'Google sign-in failed on the server. Re-paste the Google '
          'Client Secret in Supabase → Authentication → Providers → '
          'Google, then try again.';
    }
    final clean = description.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.isEmpty) return 'Google sign-in failed — please try again.';
    return clean.length > 120
        ? 'Google sign-in failed: ${clean.substring(0, 120)}…'
        : 'Google sign-in failed: $clean';
  }
}
