/// Incoming Music Screen
/// 
/// Full-screen alarm-style popup that appears when a friend sends music.
/// - Shows over lock screen
/// - Music is played by the ListenerService (not this screen)
/// - Pause is LOCKED for first 5 seconds
/// - Short vibration when music starts
/// - Sends playback confirmation to host

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:vibration/vibration.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../config/app_theme.dart';
import '../../services/alarm_notification_service.dart';

class IncomingMusicScreen extends StatefulWidget {
  final String senderName;
  final String fileName;
  final String fileUrl;
  final String requestId;

  const IncomingMusicScreen({
    super.key,
    required this.senderName,
    required this.fileName,
    required this.fileUrl,
    this.requestId = '',
  });

  @override
  State<IncomingMusicScreen> createState() => _IncomingMusicScreenState();
}

class _IncomingMusicScreenState extends State<IncomingMusicScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  
  // Countdown for pause lock (5 seconds)
  int _lockCountdown = 5;
  Timer? _lockTimer;
  bool _isPauseLocked = true;
  
  // Playback states (from service)
  bool _isPlaying = true;  // Assume playing since service starts it
  bool _isLoading = true;
  bool _hasError = false;
  String _errorMessage = '';
  
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  
  // Method channel for controlling native activity and music
  // Use different channels depending on whether we're in IncomingMusicActivity or MainActivity
  static const MethodChannel _incomingChannel = MethodChannel('com.frndsmusic/incoming');
  static const MethodChannel _musicControlChannel = MethodChannel('com.frndsmusic/music_control');
  
  // Timer to poll service state
  Timer? _statePollingTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    
    debugPrint('IncomingMusicScreen: Initialized with song: ${widget.fileName}');
    debugPrint('IncomingMusicScreen: Music should already be playing from service');
    
    // Setup pulse animation
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    )..repeat(reverse: true);
    
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.1).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    
    // Start the lock countdown (pause locked for 5 seconds)
    _startLockCountdown();
    
    // Poll service for playback state
    _startStatePolling();
    
    // Keep screen on
    _keepScreenOn();
    
    // Set full screen
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    
    // Send playback confirmation to host
    _sendPlaybackConfirmation();
  }
  
  Future<void> _sendPlaybackConfirmation() async {
    try {
      final userId = FirebaseAuth.instance.currentUser?.uid;
      if (userId != null) {
        await AlarmNotificationService.confirmPlaybackStarted(userId);
        debugPrint('IncomingMusicScreen: Playback confirmation sent');
      }
    } catch (e) {
      debugPrint('IncomingMusicScreen: Error sending confirmation: $e');
    }
  }
  
  Future<void> _keepScreenOn() async {
    try {
      await _invokeMethod('keepScreenOn');
    } catch (e) {
      debugPrint('Could not keep screen on: $e');
    }
  }
  
  /// Try to invoke method on available channel (IncomingMusicActivity or MainActivity)
  Future<dynamic> _invokeMethod(String method, [dynamic arguments]) async {
    // First try the incoming channel (IncomingMusicActivity)
    try {
      return await _incomingChannel.invokeMethod(method, arguments);
    } catch (e) {
      debugPrint('IncomingMusicScreen: $method failed on incoming channel: $e');
    }
    
    // Fall back to music control channel (MainActivity)
    try {
      return await _musicControlChannel.invokeMethod(method, arguments);
    } catch (e) {
      debugPrint('IncomingMusicScreen: $method failed on music control channel: $e');
    }
    
    return null;
  }
  
  void _startLockCountdown() {
    _lockTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_lockCountdown > 1) {
        setState(() => _lockCountdown--);
      } else {
        timer.cancel();
        setState(() {
          _lockCountdown = 0;
          _isPauseLocked = false;
        });
        debugPrint('IncomingMusicScreen: Pause unlocked');
      }
    });
  }
  
  void _startStatePolling() {
    // Poll service state every 500ms
    _statePollingTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      _updateStateFromService();
    });
    
    // Initial state update
    _updateStateFromService();
  }
  
  Future<void> _updateStateFromService() async {
    try {
      final result = await _invokeMethod('getCurrentSongInfo');
      if (result != null && mounted) {
        setState(() {
          _isPlaying = result['isPlaying'] as bool? ?? false;
          _isPauseLocked = result['isPauseLocked'] as bool? ?? false;
          _isLoading = false;
          
          // Update lock countdown from service
          final remainingLock = result['remainingLockTime'] as int? ?? 0;
          if (remainingLock > 0) {
            _lockCountdown = remainingLock;
          }
        });
      } else {
        if (mounted) {
          setState(() {
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      // Method channel not available
      debugPrint('IncomingMusicScreen: Could not get service state: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _dismiss() async {
    // Stop music when dismissing
    await _stopMusic();
    
    // Restore system UI
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    Vibration.cancel();
    
    // Try to close native activity
    try {
      await _invokeMethod('dismiss');
    } catch (e) {
      debugPrint('Native dismiss failed: $e');
    }
    
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _stopMusic() async {
    try {
      await _invokeMethod('stopMusic');
      setState(() {
        _isPlaying = false;
      });
    } catch (e) {
      debugPrint('IncomingMusicScreen: Error stopping music: $e');
    }
  }

  Future<void> _togglePlayPause() async {
    // Check if pause is locked
    if (_isPauseLocked && _isPlaying) {
      // Show message that pause is locked
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('⏳ Wait $_lockCountdown seconds to pause'),
          duration: const Duration(seconds: 1),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    
    try {
      if (_isPlaying) {
        final success = await _invokeMethod('pauseMusic');
        if (success == true) {
          setState(() => _isPlaying = false);
          debugPrint('IncomingMusicScreen: Paused');
        } else {
          // Pause was blocked (still locked)
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('⏳ Wait $_lockCountdown seconds to pause'),
              duration: const Duration(seconds: 1),
              backgroundColor: Colors.orange,
            ),
          );
        }
      } else {
        final success = await _invokeMethod('resumeMusic');
        if (success == true) {
          setState(() => _isPlaying = true);
          debugPrint('IncomingMusicScreen: Playing');
        }
      }
    } catch (e) {
      debugPrint('IncomingMusicScreen: Error toggling play/pause: $e');
    }
  }
  
  Future<void> _replayMusic() async {
    try {
      // Stop and start again
      await _invokeMethod('stopMusic');
      // Note: This won't actually replay - would need to resend from host
      // Just showing that replay was requested
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Replay not available - ask your friend to send again'),
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      debugPrint('IncomingMusicScreen: Error replaying: $e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    debugPrint('IncomingMusicScreen: Lifecycle state: $state');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _lockTimer?.cancel();
    _statePollingTimer?.cancel();
    _pulseController.dispose();
    Vibration.cancel();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final isSmallScreen = screenHeight < 700;
    
    return PopScope(
      canPop: !_isPauseLocked,  // Can't dismiss while pause is locked
      child: Scaffold(
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                AppTheme.primaryColor,
                AppTheme.primaryColor.withOpacity(0.8),
                Colors.black,
              ],
            ),
          ),
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: IntrinsicHeight(
                      child: Column(
                        children: [
                          SizedBox(height: isSmallScreen ? 16 : 40),
                          
                          // Header with sender info
                          _buildHeader(),
                          
                          SizedBox(height: isSmallScreen ? 20 : 40),
                          
                          // Animated music icon
                          _buildMusicIcon(isSmallScreen),
                          
                          SizedBox(height: isSmallScreen ? 16 : 32),
                          
                          // Song info
                          _buildSongInfo(),
                          
                          const Spacer(),
                          
                          // Error message if any
                          if (_hasError) _buildErrorMessage(),
                          
                          // Lock indicator or controls
                          if (_isPauseLocked)
                            _buildLockIndicator(isSmallScreen)
                          else
                            _buildControls(isSmallScreen),
                          
                          SizedBox(height: isSmallScreen ? 24 : 60),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
  
  Widget _buildErrorMessage() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.red.withOpacity(0.3),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          _errorMessage,
          style: const TextStyle(color: Colors.white),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Column(
      children: [
        const Icon(
          Icons.music_note,
          color: Colors.white,
          size: 32,
        ),
        const SizedBox(height: 8),
        Text(
          '🎵 INCOMING MUSIC',
          style: TextStyle(
            color: Colors.white.withOpacity(0.9),
            fontSize: 14,
            fontWeight: FontWeight.bold,
            letterSpacing: 2,
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.2),
            borderRadius: BorderRadius.circular(30),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircleAvatar(
                radius: 16,
                backgroundColor: Colors.white,
                child: Icon(Icons.person, color: AppTheme.primaryColor, size: 20),
              ),
              const SizedBox(width: 10),
              Text(
                widget.senderName,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMusicIcon([bool isSmallScreen = false]) {
    final outerSize = isSmallScreen ? 140.0 : 200.0;
    final innerSize = isSmallScreen ? 100.0 : 150.0;
    final iconSize = isSmallScreen ? 56.0 : 80.0;
    
    return AnimatedBuilder(
      animation: _pulseAnimation,
      builder: (context, child) {
        return Transform.scale(
          scale: _isPlaying ? _pulseAnimation.value : 1.0,
          child: Container(
            width: outerSize,
            height: outerSize,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withOpacity(0.15),
              boxShadow: [
                BoxShadow(
                  color: Colors.white.withOpacity(0.3),
                  blurRadius: isSmallScreen ? 20 : 40,
                  spreadRadius: isSmallScreen ? 5 : 10,
                ),
              ],
            ),
            child: Center(
              child: Container(
                width: innerSize,
                height: innerSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withOpacity(0.2),
                ),
                child: _isLoading 
                  ? const Center(child: CircularProgressIndicator(color: Colors.white))
                  : Icon(
                      _isPlaying ? Icons.music_note : Icons.music_off,
                      size: iconSize,
                      color: Colors.white,
                    ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSongInfo() {
    String statusText;
    if (_isLoading) {
      statusText = 'Loading...';
    } else if (_hasError) {
      statusText = 'Error';
    } else if (_isPlaying) {
      statusText = '♪ Now Playing ♪';
    } else {
      statusText = 'Paused';
    }
    
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        children: [
          Text(
            widget.fileName,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          Text(
            statusText,
            style: TextStyle(
              color: Colors.white.withOpacity(0.7),
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLockIndicator([bool isSmallScreen = false]) {
    final circleSize = isSmallScreen ? 70.0 : 100.0;
    final fontSize = isSmallScreen ? 32.0 : 48.0;
    
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Lock icon with countdown
        Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: circleSize,
              height: circleSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.orange, width: 3),
              ),
              child: Center(
                child: Text(
                  '$_lockCountdown',
                  style: TextStyle(
                    color: Colors.orange,
                    fontSize: fontSize,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: isSmallScreen ? 8 : 16),
        
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock, color: Colors.orange, size: 18),
            const SizedBox(width: 8),
            Text(
              'Pause locked for $_lockCountdown seconds',
              style: TextStyle(
                color: Colors.orange,
                fontSize: isSmallScreen ? 14 : 16,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        
        SizedBox(height: isSmallScreen ? 8 : 16),
        
        Text(
          'Listen to your friend\'s music!',
          style: TextStyle(
            color: Colors.white.withOpacity(0.7),
            fontSize: isSmallScreen ? 12 : 14,
          ),
        ),
      ],
    );
  }

  Widget _buildControls([bool isSmallScreen = false]) {
    final smallBtnSize = isSmallScreen ? 48.0 : 60.0;
    final largeBtnSize = isSmallScreen ? 64.0 : 80.0;
    final smallIconSize = isSmallScreen ? 24.0 : 32.0;
    final largeIconSize = isSmallScreen ? 36.0 : 48.0;
    final spacing = isSmallScreen ? 16.0 : 24.0;
    
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Playback controls
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Stop button - prominent red button
            Container(
              width: smallBtnSize,
              height: smallBtnSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.red.withOpacity(0.9),
              ),
              child: IconButton(
                onPressed: _stopMusic,
                icon: const Icon(Icons.stop),
                iconSize: smallIconSize,
                color: Colors.white,
                tooltip: 'Stop',
                padding: EdgeInsets.zero,
              ),
            ),
            SizedBox(width: spacing),
            
            // Play/Pause button
            Container(
              width: largeBtnSize,
              height: largeBtnSize,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
              ),
              child: _isLoading 
                ? const Center(
                    child: SizedBox(
                      width: 30,
                      height: 30,
                      child: CircularProgressIndicator(strokeWidth: 3),
                    ),
                  )
                : IconButton(
                    onPressed: _togglePlayPause,
                    icon: Icon(
                      _isPlaying ? Icons.pause : Icons.play_arrow,
                      color: AppTheme.primaryColor,
                    ),
                    iconSize: largeIconSize,
                    tooltip: _isPlaying ? 'Pause' : 'Play',
                    padding: EdgeInsets.zero,
                  ),
            ),
            SizedBox(width: spacing),
            
            // Placeholder for symmetry
            Container(
              width: smallBtnSize,
              height: smallBtnSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withOpacity(0.2),
              ),
              child: IconButton(
                onPressed: null,
                icon: const Icon(Icons.favorite),
                iconSize: smallIconSize,
                color: Colors.white.withOpacity(0.5),
                tooltip: 'Like',
                padding: EdgeInsets.zero,
              ),
            ),
          ],
        ),
        
        SizedBox(height: isSmallScreen ? 12 : 24),
        
        // Status text
        Text(
          _isLoading ? 'Loading...' : (_isPlaying ? '♪ Playing ♪' : 'Paused'),
          style: TextStyle(
            color: Colors.white.withOpacity(0.7),
            fontSize: isSmallScreen ? 12 : 14,
          ),
        ),
        
        SizedBox(height: isSmallScreen ? 12 : 24),
        
        // Dismiss button
        TextButton(
          onPressed: _dismiss,
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: isSmallScreen ? 24 : 32,
              vertical: isSmallScreen ? 8 : 12,
            ),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white),
              borderRadius: BorderRadius.circular(30),
            ),
            child: Text(
              'CLOSE',
              style: TextStyle(
                color: Colors.white,
                fontSize: isSmallScreen ? 14 : 16,
                fontWeight: FontWeight.bold,
                letterSpacing: 2,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
