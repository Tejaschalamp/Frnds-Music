/// Play Request Model
/// 
/// Represents a playback command sent from Host to Listener.
/// Stored in Firestore at /play_requests/{listenerId}
/// 
/// Supports both Spotify tracks and local audio files

import 'package:cloud_firestore/cloud_firestore.dart';
import 'track_model.dart';

/// Type of media being shared
enum MediaType {
  spotify,
  localAudio,
}

class PlayRequest {
  final String id;
  final String trackUri;
  final String senderId;
  final String senderName;
  final DateTime timestamp;
  final SpotifyTrack? trackInfo;
  final bool isProcessed;
  
  // Local audio fields
  final MediaType mediaType;
  final String? localFileUrl;      // Firebase Storage URL
  final String? localFileName;     // Original file name
  final int? localFileDurationMs;  // Duration in milliseconds

  PlayRequest({
    required this.id,
    required this.trackUri,
    required this.senderId,
    required this.senderName,
    required this.timestamp,
    this.trackInfo,
    this.isProcessed = false,
    this.mediaType = MediaType.spotify,
    this.localFileUrl,
    this.localFileName,
    this.localFileDurationMs,
  });

  /// Create from Firestore document
  factory PlayRequest.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return PlayRequest(
      id: doc.id,
      trackUri: data['trackUri'] ?? '',
      senderId: data['senderId'] ?? '',
      senderName: data['senderName'] ?? 'Unknown Host',
      timestamp: (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
      trackInfo: data['trackInfo'] != null
          ? SpotifyTrack.fromMap(data['trackInfo'])
          : null,
      isProcessed: data['isProcessed'] ?? false,
      mediaType: data['mediaType'] == 'localAudio' 
          ? MediaType.localAudio 
          : MediaType.spotify,
      localFileUrl: data['localFileUrl'],
      localFileName: data['localFileName'],
      localFileDurationMs: data['localFileDurationMs'],
    );
  }

  /// Create from Map with document ID
  factory PlayRequest.fromMap(Map<String, dynamic> data, String id) {
    return PlayRequest(
      id: id,
      trackUri: data['trackUri'] ?? '',
      senderId: data['senderId'] ?? '',
      senderName: data['senderName'] ?? 'Unknown Host',
      timestamp: (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
      trackInfo: data['trackInfo'] != null
          ? SpotifyTrack.fromMap(data['trackInfo'])
          : null,
      isProcessed: data['isProcessed'] ?? false,
      mediaType: data['mediaType'] == 'localAudio' 
          ? MediaType.localAudio 
          : MediaType.spotify,
      localFileUrl: data['localFileUrl'],
      localFileName: data['localFileName'],
      localFileDurationMs: data['localFileDurationMs'],
    );
  }

  /// Convert to Firestore document
  Map<String, dynamic> toFirestore() {
    return {
      'trackUri': trackUri,
      'senderId': senderId,
      'senderName': senderName,
      'timestamp': Timestamp.fromDate(timestamp),
      'trackInfo': trackInfo?.toMap(),
      'isProcessed': isProcessed,
      'mediaType': mediaType == MediaType.localAudio ? 'localAudio' : 'spotify',
      'localFileUrl': localFileUrl,
      'localFileName': localFileName,
      'localFileDurationMs': localFileDurationMs,
    };
  }

  /// Create a local audio play request
  factory PlayRequest.localAudio({
    required String id,
    required String senderId,
    required String senderName,
    required String fileUrl,
    required String fileName,
    int? durationMs,
  }) {
    return PlayRequest(
      id: id,
      trackUri: fileUrl, // Use fileUrl as trackUri for consistency
      senderId: senderId,
      senderName: senderName,
      timestamp: DateTime.now(),
      mediaType: MediaType.localAudio,
      localFileUrl: fileUrl,
      localFileName: fileName,
      localFileDurationMs: durationMs,
    );
  }

  /// Check if this is a local audio request
  bool get isLocalAudio => mediaType == MediaType.localAudio;

  /// Create a copy with isProcessed set to true
  PlayRequest markAsProcessed() {
    return PlayRequest(
      id: id,
      trackUri: trackUri,
      senderId: senderId,
      senderName: senderName,
      timestamp: timestamp,
      trackInfo: trackInfo,
      isProcessed: true,
      mediaType: mediaType,
      localFileUrl: localFileUrl,
      localFileName: localFileName,
      localFileDurationMs: localFileDurationMs,
    );
  }

  @override
  String toString() {
    if (isLocalAudio) {
      return 'PlayRequest(localFile: $localFileName, senderName: $senderName, timestamp: $timestamp)';
    }
    return 'PlayRequest(trackUri: $trackUri, senderName: $senderName, timestamp: $timestamp)';
  }
}
