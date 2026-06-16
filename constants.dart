// lib/utils/constants.dart

class AppConstants {
  // ─── Supabase ───────────────────────────────────────────────────────────────
  // 1. Go to https://supabase.com → New project
  // 2. Project Settings → API → copy Project URL and anon public key
  static const supabaseUrl = 'https://YOUR_PROJECT.supabase.co';
  static const supabaseAnonKey = 'YOUR_ANON_PUBLIC_KEY';

  // ─── Google Drive OAuth ─────────────────────────────────────────────────────
  // 1. https://console.cloud.google.com → APIs & Services → Credentials
  // 2. Create OAuth 2.0 Client ID → Android + iOS + Web
  // 3. Enable "Google Drive API"
  static const googleClientIdAndroid = 'YOUR_ANDROID_CLIENT_ID.apps.googleusercontent.com';
  static const googleClientIdIos = 'YOUR_IOS_CLIENT_ID.apps.googleusercontent.com';
  static const googleClientIdWeb = 'YOUR_WEB_CLIENT_ID.apps.googleusercontent.com';

  // ─── MEGA ───────────────────────────────────────────────────────────────────
  // MEGA credentials are entered by users in-app (email + password).
  // They are stored encrypted in Supabase via the Edge Function.
  // Deploy the Edge Function at: supabase/functions/mega-proxy/index.ts
  static const megaProxyFunctionUrl = '/functions/v1/mega-proxy';

  // ─── App ────────────────────────────────────────────────────────────────────
  static const appName = 'CloudNest';
  static const appDeepLinkScheme = 'cloudnest';
  static const trashRetentionDays = 30;
  static const storageWarnThresholdPct = 85;
  static const chunkSizeBytes = 5 * 1024 * 1024; // 5MB chunks for large uploads
}
