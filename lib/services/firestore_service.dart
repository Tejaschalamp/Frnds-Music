/// Firestore Service
/// 
/// Handles all Firestore database operations including:
/// - User management
/// - Friends system
/// - Play requests (commands from Host to Listener)
/// 
/// Database Structure:
/// /users/{userId} - User profiles
/// /play_requests/{listenerId} - Playback commands for listeners

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/models.dart';

class FirestoreService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Collection references
  CollectionReference<Map<String, dynamic>> get _usersCollection =>
      _firestore.collection('users');

  CollectionReference<Map<String, dynamic>> get _playRequestsCollection =>
      _firestore.collection('play_requests');

  // ==================== USER OPERATIONS ====================

  /// Get a user by ID
  Future<AppUser?> getUser(String userId) async {
    try {
      final doc = await _usersCollection.doc(userId).get();
      if (doc.exists) {
        return AppUser.fromFirestore(doc);
      }
      return null;
    } catch (e) {
      print('Error getting user: $e');
      return null;
    }
  }

  /// Get multiple users by IDs
  Future<List<AppUser>> getUsers(List<String> userIds) async {
    if (userIds.isEmpty) return [];

    try {
      // Firestore 'whereIn' has a limit of 10 items
      final List<AppUser> users = [];
      
      for (int i = 0; i < userIds.length; i += 10) {
        final batch = userIds.skip(i).take(10).toList();
        final snapshot = await _usersCollection
            .where(FieldPath.documentId, whereIn: batch)
            .get();
        
        users.addAll(snapshot.docs.map((doc) => AppUser.fromFirestore(doc)));
      }
      
      return users;
    } catch (e) {
      print('Error getting users: $e');
      return [];
    }
  }

  /// Search users by display name or email
  /// Used for finding friends to add
  Future<List<AppUser>> searchUsers(String query, String currentUserId) async {
    if (query.isEmpty) return [];

    try {
      final List<AppUser> results = [];
      
      // Search by display name (prefix search)
      final nameSnapshot = await _usersCollection
          .where('displayName', isGreaterThanOrEqualTo: query)
          .where('displayName', isLessThanOrEqualTo: query + '\uf8ff')
          .limit(20)
          .get();
      
      results.addAll(nameSnapshot.docs.map((doc) => AppUser.fromFirestore(doc)));
      
      // Also search by exact email match
      final emailSnapshot = await _usersCollection
          .where('email', isEqualTo: query.toLowerCase())
          .limit(5)
          .get();
      
      for (final doc in emailSnapshot.docs) {
        final user = AppUser.fromFirestore(doc);
        if (!results.any((u) => u.id == user.id)) {
          results.add(user);
        }
      }

      // Filter out current user
      return results.where((user) => user.id != currentUserId).toList();
    } catch (e) {
      print('Error searching users: $e');
      return [];
    }
  }

  // ==================== FRIENDS OPERATIONS ====================

  /// Get all friends for a user
  Future<List<AppUser>> getFriends(String userId) async {
    try {
      final userDoc = await _usersCollection.doc(userId).get();
      if (!userDoc.exists) return [];

      final user = AppUser.fromFirestore(userDoc);
      if (user.friendIds.isEmpty) return [];

      return getUsers(user.friendIds);
    } catch (e) {
      print('Error getting friends: $e');
      return [];
    }
  }

  /// Add a friend (bidirectional)
  Future<bool> addFriend(String userId, String friendId) async {
    try {
      final batch = _firestore.batch();

      // Add friend to current user's list
      batch.update(_usersCollection.doc(userId), {
        'friendIds': FieldValue.arrayUnion([friendId]),
      });

      // Add current user to friend's list (bidirectional)
      batch.update(_usersCollection.doc(friendId), {
        'friendIds': FieldValue.arrayUnion([userId]),
      });

      await batch.commit();
      return true;
    } catch (e) {
      print('Error adding friend: $e');
      return false;
    }
  }

  /// Remove a friend (bidirectional)
  Future<bool> removeFriend(String userId, String friendId) async {
    try {
      final batch = _firestore.batch();

      // Remove from current user's list
      batch.update(_usersCollection.doc(userId), {
        'friendIds': FieldValue.arrayRemove([friendId]),
      });

      // Remove from friend's list
      batch.update(_usersCollection.doc(friendId), {
        'friendIds': FieldValue.arrayRemove([userId]),
      });

      await batch.commit();
      return true;
    } catch (e) {
      print('Error removing friend: $e');
      return false;
    }
  }

  // ==================== PLAY REQUEST OPERATIONS ====================

  /// Send a play request to a listener
  /// Called by Host when selecting "Play on Friend"
  Future<bool> sendPlayRequest({
    required String listenerId,
    required String trackUri,
    required String senderId,
    required String senderName,
    SpotifyTrack? trackInfo,
  }) async {
    try {
      final request = PlayRequest(
        id: '', // Will be set by Firestore
        trackUri: trackUri,
        senderId: senderId,
        senderName: senderName,
        timestamp: DateTime.now(),
        trackInfo: trackInfo,
      );

      // Use set with merge to create/update the document
      // This ensures only one active request per listener
      await _playRequestsCollection
          .doc(listenerId)
          .set(request.toFirestore());

      return true;
    } catch (e) {
      print('Error sending play request: $e');
      return false;
    }
  }

  /// Listen to play requests for a specific listener
  /// Returns a stream of PlayRequest updates
  Stream<PlayRequest?> listenToPlayRequests(String listenerId) {
    return _playRequestsCollection
        .doc(listenerId)
        .snapshots()
        .map((snapshot) {
      if (snapshot.exists) {
        return PlayRequest.fromFirestore(snapshot);
      }
      return null;
    });
  }

  /// Mark a play request as processed
  Future<void> markRequestProcessed(String listenerId) async {
    try {
      await _playRequestsCollection.doc(listenerId).update({
        'isProcessed': true,
      });
    } catch (e) {
      print('Error marking request processed: $e');
    }
  }

  /// Delete a play request (cleanup)
  Future<void> deletePlayRequest(String listenerId) async {
    try {
      await _playRequestsCollection.doc(listenerId).delete();
    } catch (e) {
      print('Error deleting play request: $e');
    }
  }

  /// Get the latest unprocessed play request for a listener
  Future<PlayRequest?> getLatestPlayRequest(String listenerId) async {
    try {
      final doc = await _playRequestsCollection.doc(listenerId).get();
      if (doc.exists) {
        final request = PlayRequest.fromFirestore(doc);
        if (!request.isProcessed) {
          return request;
        }
      }
      return null;
    } catch (e) {
      print('Error getting play request: $e');
      return null;
    }
  }

  // ==================== LOCAL AUDIO OPERATIONS ====================

  /// Send a local audio play request to a listener
  /// Called by Host when sharing a local audio file
  Future<bool> sendLocalAudioRequest({
    required String listenerId,
    required String fileUrl,
    required String fileName,
    required String senderId,
    required String senderName,
    int? durationMs,
  }) async {
    try {
      final request = PlayRequest.localAudio(
        id: '',
        senderId: senderId,
        senderName: senderName,
        fileUrl: fileUrl,
        fileName: fileName,
        durationMs: durationMs,
      );

      // Use set with merge to create/update the document
      await _playRequestsCollection
          .doc(listenerId)
          .set(request.toFirestore());

      return true;
    } catch (e) {
      print('Error sending local audio request: $e');
      return false;
    }
  }
}
