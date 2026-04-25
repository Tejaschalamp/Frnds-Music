/// App Constants
/// 
/// Centralized constants used throughout the application.

class AppConstants {
  // Firestore collections
  static const String usersCollection = 'users';
  static const String playRequestsCollection = 'play_requests';

  // Host lock duration (seconds)
  static const int hostLockDuration = 5;

  // Search debounce delay (milliseconds)
  static const int searchDebounceMs = 500;

  // Spotify search result limit
  static const int searchResultLimit = 20;

  // Cache durations
  static const Duration tokenCacheDuration = Duration(hours: 1);
  static const Duration userCacheDuration = Duration(minutes: 5);

  // Error messages
  static const String spotifyNotInstalledError =
      'Spotify app is not installed. Please install Spotify from the app store.';
  static const String spotifyNotLoggedInError =
      'Please log in to Spotify app first.';
  static const String spotifyPremiumRequiredError =
      'Spotify Premium is required for playback control.';
  static const String networkError =
      'Network error. Please check your internet connection.';
  static const String genericError = 'Something went wrong. Please try again.';

  // UI constants
  static const double cardBorderRadius = 16.0;
  static const double buttonBorderRadius = 12.0;
  static const double defaultPadding = 16.0;

  // Animation durations
  static const Duration shortAnimation = Duration(milliseconds: 200);
  static const Duration mediumAnimation = Duration(milliseconds: 300);
  static const Duration longAnimation = Duration(milliseconds: 500);
}
