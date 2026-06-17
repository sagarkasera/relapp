import 'package:flutter/material.dart';
import 'controllers/app_controller.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/signup_screen.dart';
import 'screens/home/home_screen.dart';
import 'screens/profile/profile_screen.dart';
import 'screens/search/search_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/upload/upload_screen.dart';
import 'services/supabase_service.dart';
import 'utils/route_observer.dart';
import 'widgets/app_scope.dart';

class ReelApp extends StatelessWidget {
  const ReelApp({super.key});

  @override
  Widget build(BuildContext context) {
    if (!SupabaseConfig.isConfigured) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: const _ConfigMissingScreen(),
      );
    }

    return AppScope(
      controller: AppController(),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'ReelFlow',
        theme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xff25d0f0),
            brightness: Brightness.dark,
          ),
          scaffoldBackgroundColor: const Color(0xff050816),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xff050816),
            foregroundColor: Colors.white,
            centerTitle: false,
            elevation: 0,
          ),
          navigationBarTheme: NavigationBarThemeData(
            backgroundColor: const Color(0xff070b14),
            indicatorColor: const Color(0xff25d0f0).withValues(alpha: .18),
            labelTextStyle: MaterialStateProperty.resolveWith(
              (states) => TextStyle(
                fontWeight: states.contains(MaterialState.selected) ? FontWeight.w800 : FontWeight.w600,
                color: Colors.white.withValues(alpha: .9),
              ),
            ),
          ),
          chipTheme: ChipThemeData(
            backgroundColor: Colors.white.withValues(alpha: .06),
            side: BorderSide(color: Colors.white.withValues(alpha: .08)),
            labelStyle: const TextStyle(color: Colors.white),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
          ),
          cardTheme: CardThemeData(
            color: const Color(0xff0c1222),
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          ),
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
          outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              side: BorderSide(color: Colors.white.withValues(alpha: .12)),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: const Color(0xff0d1426),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: Colors.white.withValues(alpha: .05)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(color: Color(0xff25d0f0), width: 1.2),
            ),
          ),
        ),
        navigatorObservers: [appRouteObserver],
        initialRoute: SplashScreen.routeName,
        routes: {
          SplashScreen.routeName: (_) => const SplashScreen(),
          LoginScreen.routeName: (_) => const LoginScreen(),
          SignupScreen.routeName: (_) => const SignupScreen(),
          HomeScreen.routeName: (_) => const HomeScreen(),
          UploadScreen.routeName: (_) => const UploadScreen(),
          ProfileScreen.routeName: (_) => const ProfileScreen(),
          SearchScreen.routeName: (_) => const SearchScreen(),
        },
      ),
    );
  }
}

class _ConfigMissingScreen extends StatelessWidget {
  const _ConfigMissingScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Supabase config missing.\nUse --dart-define=SUPABASE_URL=... and --dart-define=SUPABASE_ANON_KEY=...',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
      ),
    );
  }
}
