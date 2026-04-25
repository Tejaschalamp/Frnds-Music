/// Spotify Configuration
/// 
/// Contains Spotify API credentials and configuration.
/// 
/// SETUP INSTRUCTIONS:
/// 1. Go to Spotify Developer Dashboard (https://developer.spotify.com/dashboard)
/// 2. Create a new app
/// 3. Note your Client ID and Client Secret
/// 4. Add redirect URI: remotemusichost://callback
/// 5. Configure the app for Android/iOS in the Spotify Dashboard
/// 
/// REQUIRED SCOPES:
/// - user-read-playback-state
/// - user-modify-playback-state
/// - user-read-currently-playing
/// - app-remote-control
/// - streaming

class SpotifyConfig {
  /// Your Spotify Client ID from the Developer Dashboard
  /// Replace with your actual Client ID
  static const String clientId = 'YOUR_SPOTIFY_CLIENT_ID';

  /// Your Spotify Client Secret (only used for server-side auth)
  /// For mobile apps, use PKCE flow instead
  static const String clientSecret = 'YOUR_SPOTIFY_CLIENT_SECRET';

  /// Redirect URI registered in your Spotify app settings
  /// Must match exactly what's in the Spotify Dashboard
  static const String redirectUri = 'remotemusichost://callback';

  /// Spotify API Base URL
  static const String apiBaseUrl = 'https://api.spotify.com/v1';

  /// Spotify Accounts URL for authentication
  static const String accountsUrl = 'https://accounts.spotify.com';

  /// Required OAuth scopes for the app functionality
  static const List<String> scopes = [
    'user-read-playback-state',
    'user-modify-playback-state',
    'user-read-currently-playing',
    'app-remote-control',
    'streaming',
    'user-read-email',
    'user-read-private',
  ];

  /// Get scopes as a space-separated string for OAuth
  static String get scopesString => scopes.join(' ');
}
