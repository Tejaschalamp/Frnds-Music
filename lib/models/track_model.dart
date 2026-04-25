/// Track Model
/// 
/// Represents a Spotify track with all relevant information
/// for display and playback.

class SpotifyTrack {
  final String id;
  final String uri;
  final String name;
  final String artistName;
  final String albumName;
  final String? albumArtUrl;
  final int durationMs;
  final bool isPlayable;

  SpotifyTrack({
    required this.id,
    required this.uri,
    required this.name,
    required this.artistName,
    required this.albumName,
    this.albumArtUrl,
    required this.durationMs,
    this.isPlayable = true,
  });

  /// Create track from Spotify API response
  factory SpotifyTrack.fromSpotifyJson(Map<String, dynamic> json) {
    // Extract artist names
    final artists = json['artists'] as List<dynamic>? ?? [];
    final artistName = artists.isNotEmpty
        ? artists.map((a) => a['name']).join(', ')
        : 'Unknown Artist';

    // Extract album info
    final album = json['album'] as Map<String, dynamic>? ?? {};
    final albumName = album['name'] ?? 'Unknown Album';
    
    // Extract album art (prefer medium size 300x300)
    final images = album['images'] as List<dynamic>? ?? [];
    String? albumArtUrl;
    if (images.isNotEmpty) {
      // Try to get medium size image (index 1), fallback to first
      albumArtUrl = images.length > 1
          ? images[1]['url']
          : images[0]['url'];
    }

    return SpotifyTrack(
      id: json['id'] ?? '',
      uri: json['uri'] ?? '',
      name: json['name'] ?? 'Unknown Track',
      artistName: artistName,
      albumName: albumName,
      albumArtUrl: albumArtUrl,
      durationMs: json['duration_ms'] ?? 0,
      isPlayable: json['is_playable'] ?? true,
    );
  }

  /// Convert to map for Firestore storage
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'uri': uri,
      'name': name,
      'artistName': artistName,
      'albumName': albumName,
      'albumArtUrl': albumArtUrl,
      'durationMs': durationMs,
    };
  }

  /// Create from map (Firestore)
  factory SpotifyTrack.fromMap(Map<String, dynamic> map) {
    return SpotifyTrack(
      id: map['id'] ?? '',
      uri: map['uri'] ?? '',
      name: map['name'] ?? 'Unknown Track',
      artistName: map['artistName'] ?? 'Unknown Artist',
      albumName: map['albumName'] ?? 'Unknown Album',
      albumArtUrl: map['albumArtUrl'],
      durationMs: map['durationMs'] ?? 0,
    );
  }

  /// Get formatted duration string (mm:ss)
  String get formattedDuration {
    final minutes = (durationMs / 60000).floor();
    final seconds = ((durationMs % 60000) / 1000).floor();
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  String toString() {
    return 'SpotifyTrack(name: $name, artist: $artistName, uri: $uri)';
  }
}
