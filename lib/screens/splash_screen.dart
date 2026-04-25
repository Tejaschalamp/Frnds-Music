/// Splash Screen
/// 
/// Initial screen shown when app launches.
/// Checks authentication state, requests permissions, and routes to appropriate screen.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/routes.dart';
import '../config/app_theme.dart';
import '../services/auth_service.dart';
import '../services/permission_service.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();

    // Setup animations
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeIn),
    );

    _scaleAnimation = Tween<double>(begin: 0.5, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.elasticOut),
    );

    _controller.forward();

    // Check permissions and auth state after animation
    Future.delayed(const Duration(milliseconds: 2000), _checkPermissionsAndAuth);
  }

  /// Check permissions, then authentication state and navigate accordingly
  Future<void> _checkPermissionsAndAuth() async {
    // Check and log permission status
    final permissions = await PermissionService.checkAllPermissions();
    debugPrint('Permissions status: $permissions');
    
    // Check if we've already asked for permissions this session
    final prefs = await SharedPreferences.getInstance();
    final hasAskedPermissions = prefs.getBool('has_asked_permissions') ?? false;
    
    // If critical permissions are missing and we haven't asked yet, show dialog
    final needsOverlay = !(permissions['canDrawOverlays'] ?? true);
    final needsBattery = !(permissions['isIgnoringBatteryOptimizations'] ?? true);
    
    if ((needsOverlay || needsBattery) && !hasAskedPermissions) {
      if (mounted) {
        await _showPermissionDialog();
        // Mark that we've asked for permissions
        await prefs.setBool('has_asked_permissions', true);
      }
    }
    
    // Continue with auth check
    _checkAuthAndNavigate();
  }
  
  /// Show dialog to request critical permissions
  Future<void> _showPermissionDialog() async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Row(
          children: const [
            Icon(Icons.security, color: AppTheme.primaryColor),
            SizedBox(width: 8),
            Flexible(
              child: Text(
                'Permissions Required',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Text(
                'For incoming music to show as a full-screen popup (like a phone call), please grant these permissions:',
                style: TextStyle(fontSize: 14),
              ),
              SizedBox(height: 16),
              Row(
                children: [
                  Icon(Icons.layers, size: 20, color: Colors.orange),
                  SizedBox(width: 8),
                  Flexible(child: Text('Display over other apps')),
                ],
              ),
              SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.battery_saver, size: 20, color: Colors.green),
                  SizedBox(width: 8),
                  Flexible(child: Text('Ignore battery optimizations')),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Later'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await PermissionService.requestAllMissingPermissions();
            },
            child: const Text('Grant Permissions'),
          ),
        ],
      ),
    );
  }

  /// Check authentication state and navigate accordingly
  void _checkAuthAndNavigate() {
    final authService = Provider.of<AuthService>(context, listen: false);

    if (authService.isAuthenticated) {
      Navigator.pushReplacementNamed(context, AppRoutes.home);
    } else {
      Navigator.pushReplacementNamed(context, AppRoutes.login);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppTheme.primaryColor,
              Color(0xFF4A47A3),
            ],
          ),
        ),
        child: Center(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              return FadeTransition(
                opacity: _fadeAnimation,
                child: ScaleTransition(
                  scale: _scaleAnimation,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // App icon
                      Container(
                        width: 120,
                        height: 120,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(30),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.3),
                              blurRadius: 20,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.music_note_rounded,
                          size: 60,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                      const SizedBox(height: 24),
                      // App name
                      const Text(
                        'Remote Music Host',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 8),
                      // Tagline
                      Text(
                        'Share music with friends',
                        style: TextStyle(
                          fontSize: 16,
                          color: Colors.white.withOpacity(0.8),
                        ),
                      ),
                      const SizedBox(height: 48),
                      // Loading indicator
                      const CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
