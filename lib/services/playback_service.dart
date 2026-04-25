/// Playback Service
/// 
/// Manages playback state and host lock functionality.
/// Coordinates between Spotify playback and the 5-second host lock overlay.

import 'dart:async';
import 'package:flutter/foundation.dart';

import '../models/models.dart';

/// Playback service for managing playback state and host lock
class PlaybackService extends ChangeNotifier {
  // Current play request from host
  PlayRequest? _currentRequest;
  PlayRequest? get currentRequest => _currentRequest;

  // Current track being played
  SpotifyTrack? _currentTrack;
  SpotifyTrack? get currentTrack => _currentTrack;

  // Host lock state (5-second overlay)
  bool _isHostLocked = false;
  bool get isHostLocked => _isHostLocked;

  // Countdown timer for host lock
  int _lockCountdown = 0;
  int get lockCountdown => _lockCountdown;

  // Timer reference
  Timer? _countdownTimer;

  // Host name who selected the song
  String? _hostName;
  String? get hostName => _hostName;

  /// Start host lock with 5-second countdown
  /// Called when a play request is received and playback starts
  void startHostLock(PlayRequest request) {
    _currentRequest = request;
    _currentTrack = request.trackInfo;
    _hostName = request.senderName;
    _isHostLocked = true;
    _lockCountdown = 5;
    notifyListeners();

    // Start countdown timer
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      _lockCountdown--;
      notifyListeners();

      if (_lockCountdown <= 0) {
        _endHostLock();
        timer.cancel();
      }
    });
  }

  /// End host lock (after 5 seconds)
  void _endHostLock() {
    _isHostLocked = false;
    _countdownTimer?.cancel();
    notifyListeners();
  }

  /// Force end host lock (emergency override)
  void forceEndHostLock() {
    _endHostLock();
  }

  /// Update current track
  void updateCurrentTrack(SpotifyTrack track) {
    _currentTrack = track;
    notifyListeners();
  }

  /// Clear current request
  void clearCurrentRequest() {
    _currentRequest = null;
    _hostName = null;
    notifyListeners();
  }

  /// Clear all playback state
  void clearAll() {
    _currentRequest = null;
    _currentTrack = null;
    _isHostLocked = false;
    _lockCountdown = 0;
    _hostName = null;
    _countdownTimer?.cancel();
    notifyListeners();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }
}
