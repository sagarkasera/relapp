import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/supabase_service.dart';

class AuthController extends ChangeNotifier {
  final SupabaseClient _client = SupabaseService.client;

  User? get user => _client.auth.currentUser;
  Session? get session => _client.auth.currentSession;
  Stream<AuthState> get authStateChanges => _client.auth.onAuthStateChange;

  Future<String?> signIn({required String email, required String password}) async {
    try {
      final response = await _client.auth.signInWithPassword(email: email, password: password);
      notifyListeners();
      if (response.session == null || response.user == null) {
        return 'Login failed. Please check your email and password.';
      }
      return null;
    } catch (error) {
      return _readableAuthError(error);
    }
  }

  Future<String?> signUp({required String email, required String password, String? name}) async {
    try {
      final response = await _client.auth.signUp(
        email: email,
        password: password,
        data: name == null ? null : {'name': name, 'full_name': name, 'handle': '@${email.split('@').first}'},
      );
      notifyListeners();
      if (response.session == null) {
        return 'Signup successful. Please check your email to verify your account, then login.';
      }
      if (response.user == null && _client.auth.currentUser == null) {
        return 'Signup failed to create a session. Please try again.';
      }
      return null;
    } catch (error) {
      return _readableAuthError(error);
    }
  }

  Future<void> signInWithGoogle() async {
    await _client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: kIsWeb ? null : 'io.supabase.reelapp://login-callback/',
    );
  }

  Future<void> signOut() async {
    await _client.auth.signOut();
    notifyListeners();
  }

  String _readableAuthError(Object error) {
    final msg = error.toString().toLowerCase();
    if (msg.contains('failed host lookup') || msg.contains('socketexception') || msg.contains('no address associated with hostname')) {
      return 'Supabase server is not reachable. Check the project URL and your internet connection.';
    }
    if (msg.contains('invalid api key') || msg.contains('jwt')) {
      return 'Supabase key is invalid or not authorized for this project.';
    }
    if (msg.contains('already registered')) return 'This email is already registered.';
    if (msg.contains('invalid login credentials')) return 'Incorrect email or password.';
    if (msg.contains('email not confirmed')) return 'Please verify your email before login.';
    if (msg.contains('password should be at least')) return 'Password is too short.';
    if (error is AuthException) {
      return error.message;
    }
    return 'Login/signup failed. Please try again.';
  }
}
