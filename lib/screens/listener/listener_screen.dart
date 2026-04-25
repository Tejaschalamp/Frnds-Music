/// Listener Screen
/// 
/// Main screen for Listener mode functionality:
/// - Listen for incoming play requests from Firestore
/// - Play received tracks on Spotify OR local audio files
/// - Show host lock overlay for 5 seconds
/// - Display now playing information
/// - Standard playback controls after host lock expires
/// 
/// The Listener receives music commands from their friends (Hosts).

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:just_audio/just_audio.dart';

import '../../config/app_theme.dart';
import '../../services/auth_service.dart';
import '../../services/firestore_service.dart';
import '../../services/spotify_service.dart';
import '../../services/playback_service.dart';
import '../../services/background_service.dart';
import '../../services/local_audio_service.dart';
import '../../models/models.dart';
import '../../widgets/host_lock_overlay.dart';

class ListenerScreen extends StatefulWidget {
  const ListenerScreen({super.key});

  @override
  State<ListenerScreen> createState() => _ListenerScreenState();
}

class _ListenerScreenState extends State<ListenerScreen>
    with WidgetsBindingObserver {
  StreamSubscription<PlayRequest?>? _playRequestSubscription;
  DateTime? _lastProcessedTimestamp;
  
  // Local audio playback support
  final LocalAudioService _localAudioService = LocalAudioService();
  bool _isPlayingLocalAudio = false;
  String? _currentLocalFileName;
  bool _isLocalAudioPaused = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startListening();
    _startBackgroundService();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _playRequestSubscription?.cancel();
    _localAudioService.stop();
    _localAudioService.dispose();
    _stopBackgroundService();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Handle app lifecycle changes
    // Background service keeps running even when app is paused
    if (state == AppLifecycleState.resumed) {
      // Refresh state when app comes back to foreground
      _checkForPendingRequests();
    }
  }

  /// Start background service for continuous listening
  Future<void> _startBackgroundService() async {
    await BackgroundService.startService();
    BackgroundService.updateNotification(
      'Listener Mode Active',
      'Waiting for play commands...',
    );
  }

  /// Stop background service when leaving listener mode
  Future<void> _stopBackgroundService() async {
    await BackgroundService.stopService();
  }

  /// Start listening for play requests from Firestore
  void _startListening() {
    final authService = Provider.of<AuthService>(context, listen: false);
    final firestoreService =
        Provider.of<FirestoreService>(context, listen: false);

    if (authService.currentUser == null) return;

    // Subscribe to play requests for this user
    _playRequestSubscription = firestoreService
        .listenToPlayRequests(authService.currentUser!.id)
        .listen(_handlePlayRequest);
  }

  /// Check for any pending requests when app resumes
  Future<void> _checkForPendingRequests() async {
    final authService = Provider.of<AuthService>(context, listen: false);
    final firestoreService =
        Provider.of<FirestoreService>(context, listen: false);

    if (authService.currentUser == null) return;

    final request =
        await firestoreService.getLatestPlayRequest(authService.currentUser!.id);
    if (request != null) {
      _handlePlayRequest(request);
    }
  }

  /// Handle incoming play request
  /// Plays the track and shows host lock overlay
  Future<void> _handlePlayRequest(PlayRequest? request) async {
    if (request == null || request.isProcessed) return;

    // Prevent processing the same request multiple times
    if (_lastProcessedTimestamp != null &&
        request.timestamp.isAtSameMomentAs(_lastProcessedTimestamp!)) {
      return;
    }
    _lastProcessedTimestamp = request.timestamp;

    final playbackService =
        Provider.of<PlaybackService>(context, listen: false);
    final firestoreService =
        Provider.of<FirestoreService>(context, listen: false);
    final authService = Provider.of<AuthService>(context, listen: false);

    bool success = false;

    // Check if this is a local audio request
    if (request.isLocalAudio) {
      success = await _handleLocalAudioRequest(request);
    } else {
      success = await _handleSpotifyRequest(request);
    }

    if (success) {
      // Start host lock overlay (5-second countdown)
      playbackService.startHostLock(request);

      // Mark request as processed
      if (authService.currentUser != null) {
        await firestoreService.markRequestProcessed(authService.currentUser!.id);
      }

      // Update background notification
      final trackName = request.isLocalAudio 
          ? request.localFileName ?? 'Local Audio'
          : request.trackInfo?.name ?? 'Unknown';
      BackgroundService.updateNotification(
        'Now Playing',
        '$trackName - ${request.senderName}',
      );
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to play track'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  /// Handle Spotify play request
  Future<bool> _handleSpotifyRequest(PlayRequest request) async {
    final spotifyService = Provider.of<SpotifyService>(context, listen: false);
    
    // Stop any local audio that might be playing
    if (_isPlayingLocalAudio) {
      await _localAudioService.stop();
      setState(() {
        _isPlayingLocalAudio = false;
        _currentLocalFileName = null;
      });
    }

    return await spotifyService.playTrackWithInfo(
      request.trackUri,
      request.trackInfo,
    );
  }

  /// Handle local audio play request
  Future<bool> _handleLocalAudioRequest(PlayRequest request) async {
    if (request.localFileUrl == null) return false;

    try {
      // Stop Spotify if playing
      final spotifyService = Provider.of<SpotifyService>(context, listen: false);
      await spotifyService.pause();
      
      // Play from the URL (free file hosting service)
      final success = await _localAudioService.playFromUrl(
        request.localFileUrl!,
        fileName: request.localFileName,
      );
      
      if (success) {
        setState(() {
          _isPlayingLocalAudio = true;
          _currentLocalFileName = request.localFileName;
          _isLocalAudioPaused = false;
        });

        // Listen for playback completion
        _localAudioService.player.playerStateStream.listen((state) {
          if (state.processingState == ProcessingState.completed) {
            if (mounted) {
              setState(() {
                _isPlayingLocalAudio = false;
                _currentLocalFileName = null;
              });
            }
          }
        });
      }
      
      return success;
    } catch (e) {
      debugPrint('Error playing local audio: $e');
      return false;
    }
  }

  /// Toggle local audio play/pause
  Future<void> _toggleLocalAudioPlayback() async {
    if (_isLocalAudioPaused) {
      await _localAudioService.player.play();
      setState(() => _isLocalAudioPaused = false);
    } else {
      await _localAudioService.player.pause();
      setState(() => _isLocalAudioPaused = true);
    }
  }

  /// Stop local audio playback
  Future<void> _stopLocalAudio() async {
    await _localAudioService.stop();
    setState(() {
      _isPlayingLocalAudio = false;
      _currentLocalFileName = null;
      _isLocalAudioPaused = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final spotifyService = Provider.of<SpotifyService>(context);
    final playbackService = Provider.of<PlaybackService>(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Listener Mode'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          // Connection status indicator
          Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.green.withOpacity(0.2),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Colors.green,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  'Listening',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.green,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          // Main content
          _buildMainContent(spotifyService, playbackService),

          // Host lock overlay (shown during 5-second countdown)
          if (playbackService.isHostLocked)
            HostLockOverlay(
              hostName: playbackService.hostName ?? 'A friend',
              trackName: playbackService.currentTrack?.name ?? 'Unknown',
              artistName: playbackService.currentTrack?.artistName ?? 'Unknown',
              albumArtUrl: playbackService.currentTrack?.albumArtUrl,
              countdown: playbackService.lockCountdown,
            ),
        ],
      ),
    );
  }

  /// Build main listener content
  Widget _buildMainContent(
    SpotifyService spotifyService,
    PlaybackService playbackService,
  ) {
    return SafeArea(
      child: Column(
        children: [
          // Now playing section
          Expanded(
            child: _buildNowPlayingSection(spotifyService, playbackService),
          ),

          // Playback controls (disabled during host lock)
          _buildPlaybackControls(spotifyService, playbackService),
        ],
      ),
    );
  }

  /// Build now playing display
  Widget _buildNowPlayingSection(
    SpotifyService spotifyService,
    PlaybackService playbackService,
  ) {
    // Check if playing local audio
    if (_isPlayingLocalAudio && _currentLocalFileName != null) {
      return _buildLocalAudioNowPlaying(playbackService);
    }

    final track = playbackService.currentTrack ?? spotifyService.currentTrack;

    if (track == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: Colors.grey[200],
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(
                Icons.headphones,
                size: 60,
                color: Colors.grey[400],
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Waiting for music...',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Your friends can send you songs\nto play on your device',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.grey[500],
              ),
            ),
            if (playbackService.hostName != null) ...[
              const SizedBox(height: 16),
              Text(
                'Last host: ${playbackService.hostName}',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey[400],
                ),
              ),
            ],
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Album art
          Container(
            width: 280,
            height: 280,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.primaryColor.withOpacity(0.3),
                  blurRadius: 30,
                  offset: const Offset(0, 15),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: track.albumArtUrl != null
                  ? CachedNetworkImage(
                      imageUrl: track.albumArtUrl!,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => Container(
                        color: Colors.grey[300],
                        child: const Icon(Icons.music_note, size: 80),
                      ),
                      errorWidget: (_, __, ___) => Container(
                        color: Colors.grey[300],
                        child: const Icon(Icons.music_note, size: 80),
                      ),
                    )
                  : Container(
                      color: Colors.grey[300],
                      child: const Icon(Icons.music_note, size: 80),
                    ),
            ),
          ),
          const SizedBox(height: 32),

          // Track info
          Text(
            track.name,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          Text(
            track.artistName,
            style: TextStyle(
              fontSize: 18,
              color: Colors.grey[600],
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            track.albumName,
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey[500],
            ),
            textAlign: TextAlign.center,
          ),

          // Host name
          if (playbackService.hostName != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.primaryColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.person,
                    size: 16,
                    color: AppTheme.primaryColor,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Selected by ${playbackService.hostName}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.primaryColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Build playback controls
  Widget _buildPlaybackControls(
    SpotifyService spotifyService,
    PlaybackService playbackService,
  ) {
    // Disable controls during host lock
    final isDisabled = playbackService.isHostLocked;

    // If playing local audio, show local audio controls
    if (_isPlayingLocalAudio) {
      return _buildLocalAudioControls(playbackService);
    }

    return Container(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          // Host lock message
          if (isDisabled)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                '🔒 Controls locked for ${playbackService.lockCountdown}s',
                style: TextStyle(
                  color: Colors.orange[700],
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

          // Control buttons
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Previous button
              IconButton(
                onPressed: isDisabled ? null : spotifyService.skipPrevious,
                icon: const Icon(Icons.skip_previous),
                iconSize: 40,
                color: isDisabled ? Colors.grey[400] : null,
              ),
              const SizedBox(width: 16),

              // Play/Pause button
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: isDisabled
                      ? Colors.grey[300]
                      : AppTheme.primaryColor,
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  onPressed: isDisabled
                      ? null
                      : () {
                          if (spotifyService.isPlaying) {
                            spotifyService.pause();
                          } else {
                            spotifyService.resume();
                          }
                        },
                  icon: Icon(
                    spotifyService.isPlaying ? Icons.pause : Icons.play_arrow,
                  ),
                  iconSize: 40,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 16),

              // Next button
              IconButton(
                onPressed: isDisabled ? null : spotifyService.skipNext,
                icon: const Icon(Icons.skip_next),
                iconSize: 40,
                color: isDisabled ? Colors.grey[400] : null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Build local audio now playing UI
  Widget _buildLocalAudioNowPlaying(PlaybackService playbackService) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Audio file icon
          Container(
            width: 280,
            height: 280,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              color: AppTheme.primaryColor.withOpacity(0.1),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.primaryColor.withOpacity(0.2),
                  blurRadius: 30,
                  offset: const Offset(0, 15),
                ),
              ],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.music_note,
                  size: 100,
                  color: AppTheme.primaryColor,
                ),
                const SizedBox(height: 16),
                const Text(
                  '🎵 Now Playing',
                  style: TextStyle(
                    fontSize: 16,
                    color: AppTheme.primaryColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),

          // File name
          Text(
            _currentLocalFileName ?? 'Unknown File',
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          Text(
            'Shared by friend',
            style: TextStyle(
              fontSize: 16,
              color: Colors.grey[600],
            ),
            textAlign: TextAlign.center,
          ),

          const SizedBox(height: 24),
          
          // Progress bar
          StreamBuilder<Duration>(
            stream: _localAudioService.player.positionStream,
            builder: (context, snapshot) {
              final position = snapshot.data ?? Duration.zero;
              final duration = _localAudioService.duration;
              
              return Column(
                children: [
                  // Progress slider
                  SliderTheme(
                    data: SliderThemeData(
                      trackHeight: 4,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                      overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                      activeTrackColor: AppTheme.primaryColor,
                      inactiveTrackColor: Colors.grey[300],
                      thumbColor: AppTheme.primaryColor,
                    ),
                    child: Slider(
                      value: position.inMilliseconds.toDouble(),
                      max: duration.inMilliseconds > 0 
                          ? duration.inMilliseconds.toDouble() 
                          : 1.0,
                      onChanged: (value) {
                        _localAudioService.seek(Duration(milliseconds: value.toInt()));
                      },
                    ),
                  ),
                  // Time labels
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _formatDuration(position),
                          style: TextStyle(color: Colors.grey[600], fontSize: 12),
                        ),
                        Text(
                          _formatDuration(duration),
                          style: TextStyle(color: Colors.grey[600], fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),

          // Host name
          if (playbackService.hostName != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.primaryColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.person,
                    size: 16,
                    color: AppTheme.primaryColor,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Shared by ${playbackService.hostName}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.primaryColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Build local audio playback controls
  Widget _buildLocalAudioControls(PlaybackService playbackService) {
    final isDisabled = playbackService.isHostLocked;

    return Container(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          // Host lock message
          if (isDisabled)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                '🔒 Controls locked for ${playbackService.lockCountdown}s',
                style: TextStyle(
                  color: Colors.orange[700],
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

          // Control buttons
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Stop button
              IconButton(
                onPressed: isDisabled ? null : _stopLocalAudio,
                icon: const Icon(Icons.stop),
                iconSize: 40,
                color: isDisabled ? Colors.grey[400] : Colors.red,
              ),
              const SizedBox(width: 16),

              // Play/Pause button
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: isDisabled
                      ? Colors.grey[300]
                      : AppTheme.primaryColor,
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  onPressed: isDisabled ? null : _toggleLocalAudioPlayback,
                  icon: Icon(
                    _isLocalAudioPaused ? Icons.play_arrow : Icons.pause,
                  ),
                  iconSize: 40,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 16),

              // Placeholder for symmetry
              const SizedBox(width: 56),
            ],
          ),
        ],
      ),
    );
  }

  /// Format duration for display
  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}
