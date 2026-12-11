import 'dart:html' as html;

/// Rewrites the address bar with every key in [removeKeys] stripped from
/// the query string (web implementation of the stub in
/// [oauth_url_none.dart]).
///
/// Used to remove OAuth error parameters (error / error_code /
/// error_description) BEFORE the Supabase client boots — with them still
/// in the URL, gotrue's URL listener throws an uncaught error during
/// start-up and the app never renders.
void cleanUrl(Uri uri, List<String> removeKeys) {
  final params = Map<String, String>.from(uri.queryParameters);
  for (final key in removeKeys) {
    params.remove(key);
  }
  final cleaned = uri.replace(
    queryParameters: params.isEmpty ? null : params,
  ).toString();
  html.window.history.replaceState(null, '', cleaned);
}
