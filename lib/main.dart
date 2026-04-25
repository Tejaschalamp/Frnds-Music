/// Remote Music Host - Main Entry Point
/// 
/// This is the main entry point for the Remote Music Host Flutter app.
/// The app allows users to remotely control Spotify playback on friends' devices.
/// 
/// Features:
/// - Firebase Authentication for user management
/// - Spotify Web API for track search
/// - Spotify App Remote SDK for playback control
/// - Real-time Firestore listeners for play commands
/// - ALARM-STYLE notifications for incoming music
/// - 5-second mandatory popup when receiving music

import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';

import 'config/firebase_options.dart';
import 'config/app_theme.dart';
import 'config/routes.dart';
import 'services/auth_service.dart';
import 'services/firestore_service.dart';
import 'services/spotify_service.dart';
import 'services/playback_service.dart';
import 'services/background_service.dart';
import 'services/alarm_notification_service.dart';
import 'screens/incoming/incoming_music_screen.dart';
import 'models/play_request_model.dart';

// Global navigator key for showing screens from anywhere
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  // Ensure Flutter bindings are initialized
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Initialize background service for listener mode
  await BackgroundService.initialize();
  
  // Initialize alarm notification service
  final alarmService = AlarmNotificationService();
  await alarmService.initialize();
  AlarmNotificationService.navigatorKey = navigatorKey;
  
  // Set callback for incoming music
  alarmService.onIncomingMusic = (PlayRequest request) {
    _showIncomingMusicScreen(request);
  };
  
  // Start listening if user is already logged in
  alarmService.checkAndStartListening();
  
  // Listen for auth state changes to start/stop listening
  FirebaseAuth.instance.authStateChanges().listen((user) async {
    if (user != null) {
      alarmService.startListening(user.uid);
      // Start background service to keep listening even when app is minimized
      await BackgroundService.startService();
    } else {
      alarmService.stopListening();
      await BackgroundService.stopService();
    }
  });

  runApp(const RemoteMusicHostApp());
}

/// Show the incoming music screen as a full-screen popup
void _showIncomingMusicScreen(PlayRequest request) {
  final context = navigatorKey.currentContext;
  if (context != null) {
    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        pageBuilder: (context, animation, secondaryAnimation) {
          return IncomingMusicScreen(
            senderName: request.senderName,
            fileName: request.localFileName ?? request.trackInfo?.name ?? 'Unknown',
            fileUrl: request.localFileUrl ?? '',
          );
        },
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(
            opacity: animation,
            child: child,
          );
        },
      ),
    );
  }
}

/// Main application widget
/// 
/// Uses Provider for dependency injection and state management.
/// Provides authentication, Firestore, Spotify, and playback services
/// to all child widgets.
class RemoteMusicHostApp extends StatefulWidget {
  const RemoteMusicHostApp({super.key});

  @override
  State<RemoteMusicHostApp> createState() => _RemoteMusicHostAppState();
}

class _RemoteMusicHostAppState extends State<RemoteMusicHostApp> with WidgetsBindingObserver {
  String _initialRoute = AppRoutes.splash;
  
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    
    // Check if we're launched from IncomingMusicActivity with a custom route
    _checkInitialRoute();
  }
  
  void _checkInitialRoute() {
    // Get the platform's initial route (set by IncomingMusicActivity)
    final platformInitialRoute = WidgetsBinding.instance.platformDispatcher.defaultRouteName;
    debugPrint('Platform initial route: $platformInitialRoute');
    
    // If it's an incoming music route, use it instead of splash
    if (platformInitialRoute.startsWith('/incoming')) {
      setState(() {
        _initialRoute = platformInitialRoute;
      });
      debugPrint('Using incoming music route as initial: $_initialRoute');
    }
  }
  
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        // Authentication service provider
        ChangeNotifierProvider(create: (_) => AuthService()),
        
        // Firestore service for database operations
        Provider(create: (_) => FirestoreService()),
        
        // Spotify service for API and playback
        ChangeNotifierProvider(create: (_) => SpotifyService()),
        
        // Playback service for managing current track state
        ChangeNotifierProvider(create: (_) => PlaybackService()),
      ],
      child: Consumer<AuthService>(
        builder: (context, authService, _) {
          return MaterialApp(
            title: 'Remote Music Host',
            navigatorKey: navigatorKey,  // Use global navigator key
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.system,
            
            // Use the determined initial route (may be /incoming or /splash)
            initialRoute: _initialRoute,
            onGenerateRoute: AppRoutes.generateRoute,
          );
        },
      ),
    );
  }
}
