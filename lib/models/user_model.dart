/// User Model
/// 
/// Represents a user in the app with their profile information
/// and Spotify connection status.

import 'package:cloud_firestore/cloud_firestore.dart';

class AppUser {
  final String id;
  final String email;
  final String displayName;
  final String? photoUrl;
  final bool isSpotifyConnected;
  final String? spotifyUserId;
  final List<String> friendIds;
  final DateTime createdAt;
  final DateTime lastActive;

  AppUser({
    required this.id,
    required this.email,
    required this.displayName,
    this.photoUrl,
    this.isSpotifyConnected = false,
    this.spotifyUserId,
    this.friendIds = const [],
    required this.createdAt,
    required this.lastActive,
  });

  /// Create user from Firestore document
  factory AppUser.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return AppUser(
      id: doc.id,
      email: data['email'] ?? '',
      displayName: data['displayName'] ?? 'Unknown User',
      photoUrl: data['photoUrl'],
      isSpotifyConnected: data['isSpotifyConnected'] ?? false,
      spotifyUserId: data['spotifyUserId'],
      friendIds: List<String>.from(data['friendIds'] ?? []),
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      lastActive: (data['lastActive'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  /// Convert user to Firestore document
  Map<String, dynamic> toFirestore() {
    return {
      'email': email,
      'displayName': displayName,
      'photoUrl': photoUrl,
      'isSpotifyConnected': isSpotifyConnected,
      'spotifyUserId': spotifyUserId,
      'friendIds': friendIds,
      'createdAt': Timestamp.fromDate(createdAt),
      'lastActive': Timestamp.fromDate(lastActive),
    };
  }

  /// Create a copy with updated fields
  AppUser copyWith({
    String? displayName,
    String? photoUrl,
    bool? isSpotifyConnected,
    String? spotifyUserId,
    List<String>? friendIds,
    DateTime? lastActive,
  }) {
    return AppUser(
      id: id,
      email: email,
      displayName: displayName ?? this.displayName,
      photoUrl: photoUrl ?? this.photoUrl,
      isSpotifyConnected: isSpotifyConnected ?? this.isSpotifyConnected,
      spotifyUserId: spotifyUserId ?? this.spotifyUserId,
      friendIds: friendIds ?? this.friendIds,
      createdAt: createdAt,
      lastActive: lastActive ?? this.lastActive,
    );
  }

  @override
  String toString() {
    return 'AppUser(id: $id, displayName: $displayName, isSpotifyConnected: $isSpotifyConnected)';
  }
}
