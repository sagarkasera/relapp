import 'package:flutter/material.dart';

import '../services/supabase_service.dart';
import 'auth/login_screen.dart';
import 'home/home_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  static const routeName = '/';

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _routeNext();
  }

  Future<void> _routeNext() async {
    await Future<void>.delayed(const Duration(seconds: 2));
    if (!mounted) return;

    final client = SupabaseService.client;
    final session = client.auth.currentSession;
    if (session != null && client.auth.currentUser != null) {
      Navigator.pushReplacementNamed(context, HomeScreen.routeName);
      return;
    }

    Navigator.pushReplacementNamed(context, LoginScreen.routeName);
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.play_circle_fill_rounded, size: 72, color: Color(0xff25d0f0)),
            SizedBox(height: 16),
            Text('ReelFlow', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
          ],
        ),
      ),
    );
  }
}
