/// App Routes Configuration
/// 
/// Defines all named routes and navigation logic for the app.
/// Separates Host and Listener screens for different user roles.

import 'package:flutter/material.dart';

import '../screens/splash_screen.dart';
import '../screens/auth/login_screen.dart';
import '../screens/auth/signup_screen.dart';
import '../screens/home_screen.dart';
import '../screens/host/host_screen.dart';
import '../screens/listener/listener_screen.dart';
import '../screens/profile/profile_screen.dart';
import '../screens/friends/friends_screen.dart';
import '../screens/incoming/incoming_music_screen.dart';

/// Route names used throughout the app
class AppRoutes {
  static const String splash = '/';
  static const String login = '/login';
  static const String signup = '/signup';
  static const String home = '/home';
  static const String host = '/host';
  static const String listener = '/listener';
  static const String profile = '/profile';
  static const String friends = '/friends';
  static const String incoming = '/incoming';

  /// Generate routes based on route settings
  /// This allows passing arguments to routes when needed
  static Route<dynamic> generateRoute(RouteSettings settings) {
    debugPrint('AppRoutes: Generating route for ${settings.name}');
    
    // Handle incoming music route with query parameters
    if (settings.name?.startsWith('/incoming') ?? false) {
      final uri = Uri.parse(settings.name!);
      final params = uri.queryParameters;
      
      // Decode URL-encoded parameters
      final senderName = Uri.decodeComponent(params['sender'] ?? 'Friend');
      final songName = Uri.decodeComponent(params['song'] ?? 'Unknown Song');
      final fileUrl = Uri.decodeComponent(params['url'] ?? '');
      final requestId = Uri.decodeComponent(params['id'] ?? '');
      
      debugPrint('AppRoutes: Incoming music - sender: $senderName, song: $songName, url: ${fileUrl.length > 50 ? fileUrl.substring(0, 50) : fileUrl}...');
      
      return MaterialPageRoute(
        builder: (_) => IncomingMusicScreen(
          senderName: senderName,
          fileName: songName,
          fileUrl: fileUrl,
          requestId: requestId,
        ),
        settings: settings,
        fullscreenDialog: true,
      );
    }
    
    switch (settings.name) {
      case splash:
        return MaterialPageRoute(builder: (_) => const SplashScreen());
      
      case login:
        return MaterialPageRoute(builder: (_) => const LoginScreen());
      
      case signup:
        return MaterialPageRoute(builder: (_) => const SignupScreen());
      
      case home:
        return MaterialPageRoute(builder: (_) => const HomeScreen());
      
      case host:
        return MaterialPageRoute(builder: (_) => const HostScreen());
      
      case listener:
        return MaterialPageRoute(builder: (_) => const ListenerScreen());
      
      case profile:
        return MaterialPageRoute(builder: (_) => const ProfileScreen());
      
      case friends:
        return MaterialPageRoute(builder: (_) => const FriendsScreen());
      
      default:
        return MaterialPageRoute(
          builder: (_) => Scaffold(
            body: Center(
              child: Text('No route defined for ${settings.name}'),
            ),
          ),
        );
    }
  }
}
