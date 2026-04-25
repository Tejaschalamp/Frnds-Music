/// Spotify Service
/// 
/// Handles all Spotify interactions including:
/// - Authentication with Spotify
/// - Track search using Spotify Web API
/// - Playback control using Spotify App Remote SDK
/// 
/// REQUIREMENTS:
/// - Spotify app must be installed on the device
/// - User must be logged into Spotify
/// - Premium account required for playback control
///
/// NOTE: Spotify SDK is temporarily disabled until Spotify Developer access is available.
/// This is a mock implementation for testing Firebase features.

import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
// import 'package:spotify_sdk/spotify_sdk.dart'; // Temporarily disabled
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config/spotify_config.dart';
import '../models/track_model.dart';

/// Spotify service for search and playback
class SpotifyService extends ChangeNotifier {
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  
  // Spotify connection state
  bool _isConnected = false;
  bool get isConnected => _isConnected;

  // Access token for Web API
  String? _accessToken;
  String? get accessToken => _accessToken;

  // Current playback state
  bool _isPlaying = false;
  bool get isPlaying => _isPlaying;

  // Loading state
  bool _isLoading = false;
  bool get isLoading => _isLoading;

  // Error message
  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  // Search results
  List<SpotifyTrack> _searchResults = [];
  List<SpotifyTrack> get searchResults => _searchResults;

  // Currently playing track
  SpotifyTrack? _currentTrack;
  SpotifyTrack? get currentTrack => _currentTrack;

  /// Initialize Spotify connection
  /// Attempts to connect to Spotify App Remote
  Future<bool> connectToSpotify() async {
    try {
      _isLoading = true;
      _errorMessage = null;
      notifyListeners();

      // TODO: Re-enable when Spotify SDK is available
      // Connect to Spotify App Remote (MOCK)
      // final result = await SpotifySdk.connectToSpotifyRemote(
      //   clientId: SpotifyConfig.clientId,
      //   redirectUrl: SpotifyConfig.redirectUri,
      // );
      
      // Mock: Spotify SDK not available
      _errorMessage = 'Spotify integration is not yet configured. Waiting for Spotify Developer access.';
      _isConnected = false;

      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = _getSpotifyErrorMessage(e);
      _isConnected = false;
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Disconnect from Spotify
  Future<void> disconnect() async {
    try {
      // await SpotifySdk.disconnect(); // Temporarily disabled
      _isConnected = false;
      _accessToken = null;
      await _storage.delete(key: 'spotify_token');
      notifyListeners();
    } catch (e) {
      debugPrint('Error disconnecting from Spotify: $e');
    }
  }

  /// Search tracks using Spotify Web API
  /// Returns a list of tracks matching the query
  Future<List<SpotifyTrack>> searchTracks(String query) async {
    if (query.isEmpty) {
      _searchResults = [];
      notifyListeners();
      return [];
    }

    // Ensure we have an access token
    if (_accessToken == null) {
      final connected = await connectToSpotify();
      if (!connected) return [];
    }

    try {
      _isLoading = true;
      notifyListeners();

      // Make API request to Spotify Web API
      final encodedQuery = Uri.encodeComponent(query);
      final url = Uri.parse(
        '${SpotifyConfig.apiBaseUrl}/search?q=$encodedQuery&type=track&limit=20',
      );

      final response = await http.get(
        url,
        headers: {
          'Authorization': 'Bearer $_accessToken',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final tracks = data['tracks']['items'] as List<dynamic>;
        
        _searchResults = tracks
            .map((track) => SpotifyTrack.fromSpotifyJson(track))
            .toList();
      } else if (response.statusCode == 401) {
        // Token expired, reconnect
        await connectToSpotify();
        return searchTracks(query);
      } else {
        _errorMessage = 'Failed to search tracks. Please try again.';
        _searchResults = [];
      }

      _isLoading = false;
      notifyListeners();
      return _searchResults;
    } catch (e) {
      _errorMessage = 'Error searching tracks: ${e.toString()}';
      _searchResults = [];
      _isLoading = false;
      notifyListeners();
      return [];
    }
  }

  /// Clear search results
  void clearSearch() {
    _searchResults = [];
    notifyListeners();
  }

  /// Play a track using Spotify App Remote
  /// This plays the track on the device running this app
  Future<bool> playTrack(String trackUri) async {
    try {
      // Ensure connected to Spotify
      if (!_isConnected) {
        final connected = await connectToSpotify();
        if (!connected) {
          _errorMessage = 'Spotify integration is not yet configured.';
          notifyListeners();
          return false;
        }
      }

      // Play the track (MOCK - disabled until SDK available)
      // await SpotifySdk.play(spotifyUri: trackUri);
      _errorMessage = 'Spotify playback not available. SDK integration pending.';
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = _getSpotifyErrorMessage(e);
      notifyListeners();
      return false;
    }
  }

  /// Play a track with track info (used by listener)
  Future<bool> playTrackWithInfo(String trackUri, SpotifyTrack? trackInfo) async {
    try {
      if (!_isConnected) {
        final connected = await connectToSpotify();
        if (!connected) {
          _errorMessage = 'Spotify integration is not yet configured.';
          notifyListeners();
          return false;
        }
      }

      // await SpotifySdk.play(spotifyUri: trackUri); // Temporarily disabled
      _errorMessage = 'Spotify playback not available. SDK integration pending.';
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = _getSpotifyErrorMessage(e);
      notifyListeners();
      return false;
    }
  }

  /// Pause playback
  Future<bool> pause() async {
    try {
      // await SpotifySdk.pause(); // Temporarily disabled
      _isPlaying = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = _getSpotifyErrorMessage(e);
      notifyListeners();
      return false;
    }
  }

  /// Resume playback
  Future<bool> resume() async {
    try {
      // await SpotifySdk.resume(); // Temporarily disabled
      _isPlaying = true;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = _getSpotifyErrorMessage(e);
      notifyListeners();
      return false;
    }
  }

  /// Skip to next track
  Future<bool> skipNext() async {
    try {
      // await SpotifySdk.skipNext(); // Temporarily disabled
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = _getSpotifyErrorMessage(e);
      notifyListeners();
      return false;
    }
  }

  /// Skip to previous track
  Future<bool> skipPrevious() async {
    try {
      // await SpotifySdk.skipPrevious(); // Temporarily disabled
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = _getSpotifyErrorMessage(e);
      notifyListeners();
      return false;
    }
  }

  /// Get current player state
  Future<void> updatePlayerState() async {
    try {
      // final state = await SpotifySdk.getPlayerState(); // Temporarily disabled
      // Mock player state
      notifyListeners();
    } catch (e) {
      debugPrint('Error getting player state: $e');
    }
  }

  /// Subscribe to player state changes
  Stream<dynamic> get playerStateStream {
    // return SpotifySdk.subscribePlayerState(); // Temporarily disabled
    return const Stream.empty();
  }

  /// Clear error message
  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  /// Get user-friendly error message
  String _getSpotifyErrorMessage(dynamic error) {
    final errorStr = error.toString().toLowerCase();
    
    if (errorStr.contains('not installed') || errorStr.contains('couldnotfindspotifyapp')) {
      return 'Spotify app is not installed. Please install Spotify from the app store.';
    } else if (errorStr.contains('not logged in') || errorStr.contains('authentication')) {
      return 'Please log in to Spotify app first.';
    } else if (errorStr.contains('premium')) {
      return 'Spotify Premium is required for playback control.';
    } else if (errorStr.contains('offline')) {
      return 'Cannot connect to Spotify. Check your internet connection.';
    }
    
    return 'Spotify error: ${error.toString()}';
  }
}
