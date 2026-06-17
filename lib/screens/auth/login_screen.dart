import 'package:flutter/material.dart';

import '../../controllers/auth_controller.dart';
import '../home/home_screen.dart';
import 'signup_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  static const routeName = '/login';

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  late final AuthController _auth;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _auth = AuthController();
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xff050816), Color(0xff0b1020), Color(0xff10213a)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: .24),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: Colors.white.withValues(alpha: .08)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 8),
                      Container(
                        alignment: Alignment.centerLeft,
                        child: const CircleAvatar(
                          radius: 34,
                          backgroundColor: Color(0xff11182a),
                          child: Icon(Icons.play_circle_fill_rounded, size: 54, color: Color(0xff25d0f0)),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'ReelFlow',
                        style: Theme.of(context).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Fast creator login for your reel feed, uploads, comments, and profile.',
                        style: TextStyle(color: Colors.white.withValues(alpha: .72)),
                      ),
                      const SizedBox(height: 24),
                      TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email',
                          prefixIcon: Icon(Icons.mail_outline),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _password,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Password',
                          prefixIcon: Icon(Icons.lock_outline),
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _loading
                            ? null
                            : () async {
                                setState(() => _loading = true);
                                final navigator = Navigator.of(context);
                                final messenger = ScaffoldMessenger.of(context);
                                final error = await _auth.signIn(email: _email.text.trim(), password: _password.text.trim());
                                if (!mounted) return;
                                setState(() => _loading = false);
                                if (error != null) {
                                  messenger.showSnackBar(SnackBar(content: Text(error)));
                                  return;
                                }
                                navigator.pushReplacementNamed(HomeScreen.routeName);
                              },
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          child: _loading
                              ? const SizedBox(
                                  key: ValueKey('loading'),
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Text(
                                  key: ValueKey('login'),
                                  'Login',
                                ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: () => Navigator.pushNamed(context, SignupScreen.routeName),
                        child: const Text('Create new account'),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await _auth.signInWithGoogle();
                        },
                        icon: const Icon(Icons.g_mobiledata),
                        label: const Text('Continue with Google'),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Use your Supabase auth credentials.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white.withValues(alpha: .56), fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
