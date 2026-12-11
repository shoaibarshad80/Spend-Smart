/// Supabase connection settings for SpendSmart.
///
/// The real values are NEVER committed to the repository. Two ways to
/// provide them:
/// 1. At build time (recommended):
///    flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
///    Locally the URL is https://uskiinirktgnwpjwsxnd.supabase.co and
///    the key is the project's PUBLISHABLE key (the new sb_publishable_
///    format, or the classic anon JWT — both work in this slot).
/// 2. GitHub Actions: the Pages build reads SUPABASE_URL and
///    SUPABASE_ANON_KEY from repo secrets (see .github/workflows/deploy.yml).
///
/// Security note: the publishable/anon key is the public client key by
/// design — access to actual data is governed by Row Level Security
/// policies in supabase/schema.sql (per-user, auth.uid() based).
class SupabaseConfig {
  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'YOUR_SUPABASE_URL',
  );

  static const String anonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'YOUR_SUPABASE_ANON_KEY',
  );

  /// True only when both values are real. While the placeholders above
  /// are untouched the app keeps running in local sample-data mode.
  static bool get isConfigured =>
      url.isNotEmpty &&
      anonKey.isNotEmpty &&
      !url.startsWith('YOUR_') &&
      !anonKey.startsWith('YOUR_');
}
