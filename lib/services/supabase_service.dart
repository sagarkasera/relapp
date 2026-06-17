import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseConfig {
  static const url = String.fromEnvironment('SUPABASE_URL');
  static const publishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  static const anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static String get effectiveUrl => url;

  static String get effectiveKey {
    if (publishableKey.isNotEmpty) return publishableKey;
    if (anonKey.isNotEmpty) return anonKey;
    return '';
  }

  static bool get isConfigured => effectiveUrl.isNotEmpty && effectiveKey.isNotEmpty;
}

class SupabaseService {
  static SupabaseClient get client => Supabase.instance.client;
}
