# Remote Music Host

A Flutter mobile app that allows users to remotely control Spotify playback on their friends' devices.

## Features

### User Roles
- **Host**: Search Spotify songs, select a friend, and trigger playback on their device
- **Listener**: Receive playback commands and play songs on their Spotify app

### Core Functionality
- 🔐 Firebase Authentication for login/signup
- 🔍 Spotify Web API for track search
- 🎵 Spotify App Remote SDK for playback control
- 📱 Real-time Firestore listeners for play commands
- 🔒 5-second host lock overlay when receiving commands
- 🔄 Background playback support

## Screenshots

(Add screenshots here)

## Project Structure

```
lib/
├── config/
│   ├── app_theme.dart          # App theming
│   ├── firebase_options.dart   # Firebase configuration
│   ├── routes.dart             # Navigation routes
│   └── spotify_config.dart     # Spotify API configuration
├── models/
│   ├── models.dart             # Barrel file
│   ├── play_request_model.dart # Play request model
│   ├── track_model.dart        # Spotify track model
│   └── user_model.dart         # App user model
├── services/
│   ├── services.dart           # Barrel file
│   ├── auth_service.dart       # Firebase Auth service
│   ├── background_service.dart # Background execution
│   ├── firestore_service.dart  # Firestore operations
│   ├── playback_service.dart   # Playback state management
│   └── spotify_service.dart    # Spotify API & SDK
├── screens/
│   ├── auth/
│   │   ├── login_screen.dart   # Login screen
│   │   └── signup_screen.dart  # Signup screen
│   ├── friends/
│   │   └── friends_screen.dart # Friends management
│   ├── host/
│   │   └── host_screen.dart    # Host mode screen
│   ├── listener/
│   │   └── listener_screen.dart# Listener mode screen
│   ├── profile/
│   │   └── profile_screen.dart # User profile
│   ├── home_screen.dart        # Mode selection
│   └── splash_screen.dart      # App splash screen
├── widgets/
│   ├── widgets.dart            # Barrel file
│   └── host_lock_overlay.dart  # 5-second lock overlay
└── main.dart                   # App entry point
```

## Setup Instructions

### Prerequisites
- Flutter SDK (3.0+)
- Android Studio / VS Code
- Firebase account
- Spotify Developer account
- Spotify Premium account (for playback control)

### 1. Firebase Setup

1. Go to [Firebase Console](https://console.firebase.google.com)
2. Create a new project
3. Add Android and iOS apps to your project
4. Download configuration files:
   - `google-services.json` → `android/app/`
   - `GoogleService-Info.plist` → `ios/Runner/`
5. Update `lib/config/firebase_options.dart` with your Firebase configuration
6. Enable Authentication with Email/Password provider
7. Create Firestore database with the following rules:

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    // Users collection
    match /users/{userId} {
      allow read: if request.auth != null;
      allow write: if request.auth != null && request.auth.uid == userId;
    }
    
    // Play requests collection
    match /play_requests/{listenerId} {
      // Any authenticated user can read their own requests
      allow read: if request.auth != null && request.auth.uid == listenerId;
      // Friends can write play requests (simplified - enhance for production)
      allow write: if request.auth != null;
    }
  }
}
```

### 2. Spotify Setup

1. Go to [Spotify Developer Dashboard](https://developer.spotify.com/dashboard)
2. Create a new app
3. Note your **Client ID** and **Client Secret**
4. Add redirect URI: `remotemusichost://callback`
5. Update `lib/config/spotify_config.dart`:

```dart
static const String clientId = 'YOUR_SPOTIFY_CLIENT_ID';
static const String clientSecret = 'YOUR_SPOTIFY_CLIENT_SECRET';
```

#### Android Configuration

Add your Spotify fingerprint to the Spotify Dashboard:
1. Get your app's SHA-1 fingerprint:
```bash
cd android
./gradlew signingReport
```
2. Add the SHA-1 to your Spotify app settings under "Android Packages"
3. Add your package name: `com.example.remote_music_host`

#### iOS Configuration

1. Add URL scheme to `ios/Runner/Info.plist`:
```xml
<key>CFBundleURLTypes</key>
<array>
    <dict>
        <key>CFBundleURLSchemes</key>
        <array>
            <string>remotemusichost</string>
        </array>
    </dict>
</array>
```

2. Add to `ios/Runner/Info.plist` for Spotify app detection:
```xml
<key>LSApplicationQueriesSchemes</key>
<array>
    <string>spotify</string>
</array>
```

### 3. Install Dependencies

```bash
flutter pub get
```

### 4. Run the App

```bash
flutter run
```

## Firestore Data Structure

### `/users/{userId}`
```json
{
  "email": "user@example.com",
  "displayName": "John Doe",
  "photoUrl": null,
  "isSpotifyConnected": true,
  "spotifyUserId": "spotify123",
  "friendIds": ["friend1Id", "friend2Id"],
  "createdAt": "2024-01-01T00:00:00Z",
  "lastActive": "2024-01-15T12:00:00Z"
}
```

### `/play_requests/{listenerId}`
```json
{
  "trackUri": "spotify:track:abc123",
  "senderId": "hostUserId",
  "senderName": "Host Name",
  "timestamp": "2024-01-15T12:00:00Z",
  "trackInfo": {
    "id": "abc123",
    "uri": "spotify:track:abc123",
    "name": "Song Name",
    "artistName": "Artist",
    "albumName": "Album",
    "albumArtUrl": "https://...",
    "durationMs": 180000
  },
  "isProcessed": false
}
```

## Key Features Explained

### Host Lock Overlay (5-Second Countdown)
When a listener receives a play command:
1. The song immediately starts playing via Spotify App Remote
2. A full-screen overlay appears showing "Host Mode Active 🔒"
3. Playback controls are disabled for 5 seconds
4. A countdown animation shows remaining lock time
5. After 5 seconds, the overlay disappears and controls become available

### Background Execution
- Uses `flutter_background_service` for Android foreground service
- Maintains persistent connection to Firestore
- Shows notification indicating listener mode is active
- Works even when phone screen is locked

### Spotify Integration
- **Spotify Web API**: Used for track search (requires access token)
- **Spotify App Remote SDK**: Used for playback control (requires Spotify app installed)
- **Authentication**: OAuth 2.0 PKCE flow for secure token retrieval

## Permissions Required

### Android
- `INTERNET` - API calls
- `FOREGROUND_SERVICE` - Background playback
- `FOREGROUND_SERVICE_MEDIA_PLAYBACK` - Media playback service type
- `WAKE_LOCK` - Keep device awake
- `RECEIVE_BOOT_COMPLETED` - Restart service after reboot
- `POST_NOTIFICATIONS` - Show notifications (Android 13+)

### iOS
- Background modes: Audio, Background fetch
- Music library access (if needed)

## Error Handling

The app handles various error scenarios:
- Spotify app not installed
- User not logged into Spotify
- No Spotify Premium account
- Network connectivity issues
- Firebase authentication errors

## Contributing

1. Fork the repository
2. Create a feature branch
3. Commit your changes
4. Push to the branch
5. Create a Pull Request

## License

MIT License - see LICENSE file for details

## Support

For issues and feature requests, please use the GitHub issue tracker.

---

Built with ❤️ using Flutter, Firebase, and Spotify
