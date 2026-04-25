/// Host Screen
/// 
/// Main screen for Host mode functionality:
/// - Search Spotify tracks by keyword
/// - View search results with album art, title, artist
/// - Select a friend from the friends list
/// - Send "Play on Friend" command to selected friend
/// - Pick and share local audio files with friends
/// 
/// The Host can control what plays on their friends' devices.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../config/app_theme.dart';
import '../../services/auth_service.dart';
import '../../services/firestore_service.dart';
import '../../services/spotify_service.dart';
import '../../services/local_audio_service.dart';
import '../../models/models.dart';

class HostScreen extends StatefulWidget {
  const HostScreen({super.key});

  @override
  State<HostScreen> createState() => _HostScreenState();
}

class _HostScreenState extends State<HostScreen> {
  final _searchController = TextEditingController();
  List<AppUser> _friends = [];
  AppUser? _selectedFriend;
  SpotifyTrack? _selectedTrack;
  bool _isLoadingFriends = false;
  bool _isSendingCommand = false;
  
  // Local audio support
  final LocalAudioService _localAudioService = LocalAudioService();
  PlatformFile? _selectedLocalFile;
  String? _selectedLocalFileName;
  bool _isUploadingFile = false;
  double _uploadProgress = 0.0;
  bool _showLocalAudioMode = true; // Default to local audio since Spotify is blocked
  
  // Upload status tracking
  String _uploadStatus = '';
  bool _showSuccessOverlay = false;
  String _successMessage = '';

  @override
  void initState() {
    super.initState();
    _loadFriends();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Load friends list from Firestore
  Future<void> _loadFriends() async {
    final authService = Provider.of<AuthService>(context, listen: false);
    final firestoreService = Provider.of<FirestoreService>(context, listen: false);

    if (authService.currentUser == null) return;

    setState(() => _isLoadingFriends = true);

    try {
      final friends = await firestoreService.getFriends(authService.currentUser!.id);
      setState(() {
        _friends = friends;
        _isLoadingFriends = false;
      });
    } catch (e) {
      setState(() => _isLoadingFriends = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading friends: $e')),
        );
      }
    }
  }

  /// Search for tracks
  Future<void> _searchTracks(String query) async {
    if (query.isEmpty) return;

    final spotifyService = Provider.of<SpotifyService>(context, listen: false);
    await spotifyService.searchTracks(query);
  }

  /// Send play command to selected friend
  Future<void> _sendPlayCommand() async {
    if (_selectedFriend == null || _selectedTrack == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a friend and a track')),
      );
      return;
    }

    final authService = Provider.of<AuthService>(context, listen: false);
    final firestoreService = Provider.of<FirestoreService>(context, listen: false);

    if (authService.currentUser == null) return;

    setState(() => _isSendingCommand = true);

    try {
      final success = await firestoreService.sendPlayRequest(
        listenerId: _selectedFriend!.id,
        trackUri: _selectedTrack!.uri,
        senderId: authService.currentUser!.id,
        senderName: authService.currentUser!.displayName,
        trackInfo: _selectedTrack,
      );

      if (success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '🎵 Sent "${_selectedTrack!.name}" to ${_selectedFriend!.displayName}',
            ),
            backgroundColor: AppTheme.secondaryColor,
          ),
        );
        // Clear selection
        setState(() {
          _selectedTrack = null;
        });
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to send play command'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      setState(() => _isSendingCommand = false);
    }
  }

  /// Pick local audio file
  Future<void> _pickLocalFile() async {
    final file = await _localAudioService.pickAudioFile();
    if (file != null) {
      setState(() {
        _selectedLocalFile = file;
        _selectedLocalFileName = file.name;
      });
    }
  }

  /// Show success dialog after sending music
  void _showSuccessDialog(String friendName, String fileName) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Success icon with animation
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle,
                  color: Colors.green,
                  size: 48,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Music Sent!',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '"$fileName"',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.arrow_forward, size: 16, color: Colors.grey),
                  const SizedBox(width: 8),
                  Text(
                    friendName,
                    style: TextStyle(
                      fontSize: 16,
                      color: Colors.grey[600],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // Explanation text
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.blue.withOpacity(0.3)),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(Icons.info_outline, color: Colors.blue[700], size: 20),
                        const SizedBox(width: 8),
                        const Text(
                          'What happens now?',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      "Your friend's phone will receive an alarm-style notification that wakes their screen and plays the music - even if their phone is locked!",
                      style: TextStyle(
                        color: Colors.grey[700],
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('OK'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Build upload steps indicator
  Widget _buildUploadSteps() {
    final steps = [
      {'label': 'Prepare', 'done': _uploadProgress >= 0},
      {'label': 'Upload', 'done': _uploadProgress >= 0.99},
      {'label': 'Send', 'done': _uploadStatus.contains('Sending')},
    ];
    
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: steps.asMap().entries.map((entry) {
        final index = entry.key;
        final step = entry.value;
        final isDone = step['done'] as bool;
        final isCurrent = (index == 0 && _uploadProgress < 0.99 && !_uploadStatus.contains('Sending')) ||
                         (index == 1 && _uploadProgress > 0 && _uploadProgress < 0.99) ||
                         (index == 2 && _uploadStatus.contains('Sending'));
        
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Column(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isDone 
                        ? Colors.green 
                        : (isCurrent ? AppTheme.primaryColor : Colors.grey[300]),
                  ),
                  child: Center(
                    child: isDone
                        ? const Icon(Icons.check, size: 14, color: Colors.white)
                        : Text(
                            '${index + 1}',
                            style: TextStyle(
                              fontSize: 12,
                              color: isCurrent ? Colors.white : Colors.grey[600],
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  step['label'] as String,
                  style: TextStyle(
                    fontSize: 11,
                    color: isDone || isCurrent ? Colors.black : Colors.grey,
                    fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ],
            ),
            if (index < steps.length - 1)
              Container(
                width: 40,
                height: 2,
                margin: const EdgeInsets.only(bottom: 16),
                color: isDone ? Colors.green : Colors.grey[300],
              ),
          ],
        );
      }).toList(),
    );
  }

  /// Show error dialog
  void _showErrorDialog(String title, String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.red),
            const SizedBox(width: 8),
            Text(title),
          ],
        ),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  /// Listen for playback confirmation from client
  void _listenForPlaybackConfirmation(String friendId, String fileName) {
    // Listen to Firestore for playback status updates
    FirebaseFirestore.instance
        .collection('play_requests')
        .doc(friendId)
        .snapshots()
        .take(1)  // Only listen for one confirmation
        .listen((snapshot) {
          if (snapshot.exists) {
            final data = snapshot.data()!;
            final playbackStarted = data['playbackStarted'] ?? false;
            
            if (playbackStarted && mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('🎵 ${_selectedFriend?.displayName ?? 'Friend'} is now playing "$fileName"!'),
                  backgroundColor: Colors.green,
                  duration: const Duration(seconds: 3),
                ),
              );
            }
          }
        });
  }

  /// Send local audio to friend
  Future<void> _sendLocalAudio() async {
    if (_selectedFriend == null || _selectedLocalFile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a friend and an audio file')),
      );
      return;
    }

    final authService = Provider.of<AuthService>(context, listen: false);
    final firestoreService = Provider.of<FirestoreService>(context, listen: false);

    if (authService.currentUser == null) return;
    
    // Store filename before any async operations
    final fileName = _selectedLocalFileName!;

    setState(() {
      _isUploadingFile = true;
      _uploadProgress = 0.0;
      _uploadStatus = 'Preparing file...';
    });

    try {
      String? downloadUrl;
      
      // Try Firebase Storage first (faster and more reliable)
      setState(() => _uploadStatus = 'Uploading to Firebase...');
      
      downloadUrl = await _localAudioService.uploadFile(
        _selectedLocalFile!,
        authService.currentUser!.id,
        onProgress: (progress) {
          setState(() {
            _uploadProgress = progress;
            _uploadStatus = 'Uploading... ${(progress * 100).toStringAsFixed(0)}%';
          });
        },
      );
      
      // If Firebase fails, fallback to free host
      if (downloadUrl == null) {
        setState(() => _uploadStatus = 'Firebase failed, trying backup...');
        
        downloadUrl = await _localAudioService.uploadToFreeHost(
          _selectedLocalFile!,
          onProgress: (progress) {
            setState(() {
              _uploadProgress = progress;
              _uploadStatus = 'Uploading... ${(progress * 100).toStringAsFixed(0)}%';
            });
          },
        );
      }

      if (downloadUrl == null) {
        if (mounted) {
          _showErrorDialog('Upload Failed', 'Could not upload file. Please check your internet connection and try a smaller file (max 100MB).');
        }
        return;
      }

      setState(() => _uploadStatus = 'Sending to ${_selectedFriend!.displayName}...');

      // Send play request with the download URL
      final success = await firestoreService.sendLocalAudioRequest(
        listenerId: _selectedFriend!.id,
        fileUrl: downloadUrl,
        fileName: fileName,
        senderId: authService.currentUser!.id,
        senderName: authService.currentUser!.displayName,
      );

      if (success && mounted) {
        final friendName = _selectedFriend!.displayName;
        
        // Clear the selected file
        setState(() {
          _selectedLocalFile = null;
          _selectedLocalFileName = null;
          _isUploadingFile = false;
          _uploadProgress = 0.0;
          _uploadStatus = '';
        });
        
        // Show success overlay
        _showSuccessDialog(friendName, fileName);
        
        // Listen for playback confirmation from client
        _listenForPlaybackConfirmation(_selectedFriend!.id, fileName);
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to send to friend'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      setState(() {
        _isUploadingFile = false;
        _uploadProgress = 0.0;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final spotifyService = Provider.of<SpotifyService>(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Host Mode'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Column(
        children: [
          // Mode toggle - Local Audio vs Spotify
          _buildModeToggle(),

          // Show different content based on mode
          if (_showLocalAudioMode) ...[
            // Local audio picker section
            _buildLocalAudioSection(),
          ] else ...[
            // Spotify search bar
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Search for songs...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchController.clear();
                            spotifyService.clearSearch();
                          },
                        )
                      : null,
                ),
                onSubmitted: _searchTracks,
                onChanged: (value) {
                  setState(() {}); // Update clear button visibility
                },
              ),
            ),
          ],

          // Friends selection
          _buildFriendsSection(),

          // Selected track indicator (Spotify mode)
          if (!_showLocalAudioMode && _selectedTrack != null)
            _buildSelectedTrackBanner(),

          // Content area
          if (_showLocalAudioMode)
            Expanded(
              child: _buildLocalAudioContent(),
            )
          else
            Expanded(
              child: _buildSearchResults(spotifyService),
            ),
        ],
      ),

      // Bottom action button
      bottomNavigationBar: _buildBottomActionButton(),
    );
  }

  /// Build mode toggle between Local Audio and Spotify
  Widget _buildModeToggle() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.grey[200],
        borderRadius: BorderRadius.circular(25),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _showLocalAudioMode = true),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: _showLocalAudioMode ? AppTheme.primaryColor : Colors.transparent,
                  borderRadius: BorderRadius.circular(25),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.folder_open,
                      size: 18,
                      color: _showLocalAudioMode ? Colors.white : Colors.grey[600],
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Local Files',
                      style: TextStyle(
                        color: _showLocalAudioMode ? Colors.white : Colors.grey[600],
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _showLocalAudioMode = false),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: !_showLocalAudioMode ? AppTheme.primaryColor : Colors.transparent,
                  borderRadius: BorderRadius.circular(25),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.music_note,
                      size: 18,
                      color: !_showLocalAudioMode ? Colors.white : Colors.grey[600],
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Spotify',
                      style: TextStyle(
                        color: !_showLocalAudioMode ? Colors.white : Colors.grey[600],
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Build local audio file picker section
  Widget _buildLocalAudioSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ElevatedButton.icon(
        onPressed: _isUploadingFile ? null : _pickLocalFile,
        icon: const Icon(Icons.audio_file),
        label: const Text('Pick Audio/Video File'),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.primaryColor,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 14),
          minimumSize: const Size(double.infinity, 50),
        ),
      ),
    );
  }

  /// Build local audio content area
  Widget _buildLocalAudioContent() {
    if (_isUploadingFile) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Upload progress indicator
              Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 120,
                    height: 120,
                    child: CircularProgressIndicator(
                      value: _uploadProgress > 0 ? _uploadProgress : null,
                      strokeWidth: 8,
                      backgroundColor: Colors.grey[200],
                      valueColor: AlwaysStoppedAnimation<Color>(AppTheme.primaryColor),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _uploadProgress > 0
                            ? '${(_uploadProgress * 100).toStringAsFixed(0)}%'
                            : '...',
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 24),
              
              // Status text
              Text(
                _uploadStatus.isNotEmpty ? _uploadStatus : 'Preparing...',
                style: TextStyle(
                  color: Colors.grey[700],
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 12),
              
              // File name
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.audio_file, size: 18, color: Colors.grey),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _selectedLocalFileName ?? 'Unknown',
                        style: const TextStyle(fontWeight: FontWeight.w500),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              
              const SizedBox(height: 32),
              
              // Steps indicator
              _buildUploadSteps(),
            ],
          ),
        ),
      );
    }

    if (_selectedLocalFile != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AppTheme.primaryColor.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.audio_file,
                size: 64,
                color: AppTheme.primaryColor,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Selected File:',
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                _selectedLocalFileName ?? 'Unknown',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 24),
            TextButton.icon(
              onPressed: _pickLocalFile,
              icon: const Icon(Icons.swap_horiz),
              label: const Text('Change File'),
            ),
            TextButton.icon(
              onPressed: () => setState(() {
                _selectedLocalFile = null;
                _selectedLocalFileName = null;
              }),
              icon: const Icon(Icons.close),
              label: const Text('Clear Selection'),
              style: TextButton.styleFrom(foregroundColor: Colors.red),
            ),
          ],
        ),
      );
    }

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.audio_file, size: 64, color: Colors.grey[300]),
          const SizedBox(height: 16),
          Text(
            'Pick an audio or video file\nto share with your friends',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey[600]),
          ),
          const SizedBox(height: 8),
          Text(
            'Supported: MP3, MP4, WAV, M4A, AAC',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey[400], fontSize: 12),
          ),
        ],
      ),
    );
  }

  /// Build bottom action button based on mode
  Widget? _buildBottomActionButton() {
    if (_showLocalAudioMode) {
      // Local audio mode
      if (_selectedLocalFile != null && _selectedFriend != null) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: ElevatedButton(
              onPressed: _isUploadingFile ? null : _sendLocalAudio,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.secondaryColor,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: _isUploadingFile
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'Uploading ${(_uploadProgress * 100).toStringAsFixed(0)}%',
                          style: const TextStyle(color: Colors.white),
                        ),
                      ],
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.send, color: Colors.white),
                        const SizedBox(width: 8),
                        Text(
                          'Send to ${_selectedFriend!.displayName}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        );
      }
    } else {
      // Spotify mode
      if (_selectedTrack != null && _selectedFriend != null) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: ElevatedButton(
              onPressed: _isSendingCommand ? null : _sendPlayCommand,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.secondaryColor,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: _isSendingCommand
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.play_arrow, color: Colors.white),
                        const SizedBox(width: 8),
                        Text(
                          'Play on ${_selectedFriend!.displayName}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        );
      }
    }
    return null;
  }

  /// Build friends selection section
  Widget _buildFriendsSection() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Send to:',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (_isLoadingFriends)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (_friends.isEmpty && !_isLoadingFriends)
            Text(
              'No friends yet. Add friends to send music!',
              style: TextStyle(color: Colors.grey[600], fontSize: 12),
            )
          else
            SizedBox(
              height: 48,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _friends.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final friend = _friends[index];
                  final isSelected = _selectedFriend?.id == friend.id;

                  return ChoiceChip(
                    label: Text(friend.displayName),
                    selected: isSelected,
                    onSelected: (_) {
                      setState(() {
                        _selectedFriend = isSelected ? null : friend;
                      });
                    },
                    selectedColor: AppTheme.primaryColor.withOpacity(0.2),
                    avatar: isSelected
                        ? const Icon(Icons.check, size: 18)
                        : const Icon(Icons.person, size: 18),
                  );
                },
              ),
            ),
          const Divider(height: 24),
        ],
      ),
    );
  }

  /// Build selected track banner
  Widget _buildSelectedTrackBanner() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.primaryColor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.primaryColor.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          // Album art
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: _selectedTrack!.albumArtUrl != null
                ? CachedNetworkImage(
                    imageUrl: _selectedTrack!.albumArtUrl!,
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                    placeholder: (_, __) => Container(
                      color: Colors.grey[300],
                      child: const Icon(Icons.music_note),
                    ),
                  )
                : Container(
                    width: 48,
                    height: 48,
                    color: Colors.grey[300],
                    child: const Icon(Icons.music_note),
                  ),
          ),
          const SizedBox(width: 12),
          // Track info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Selected:',
                  style: TextStyle(
                    fontSize: 10,
                    color: Colors.grey[600],
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  _selectedTrack!.name,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  _selectedTrack!.artistName,
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          // Clear button
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => setState(() => _selectedTrack = null),
          ),
        ],
      ),
    );
  }

  /// Build search results list
  Widget _buildSearchResults(SpotifyService spotifyService) {
    if (spotifyService.isLoading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (spotifyService.errorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 48, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              spotifyService.errorMessage!,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey[600]),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: spotifyService.clearError,
              child: const Text('Dismiss'),
            ),
          ],
        ),
      );
    }

    if (spotifyService.searchResults.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search, size: 64, color: Colors.grey[300]),
            const SizedBox(height: 16),
            Text(
              'Search for songs to play\non your friends\' devices',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey[600]),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: spotifyService.searchResults.length,
      itemBuilder: (context, index) {
        final track = spotifyService.searchResults[index];
        final isSelected = _selectedTrack?.id == track.id;

        return _TrackListItem(
          track: track,
          isSelected: isSelected,
          onTap: () {
            setState(() {
              _selectedTrack = isSelected ? null : track;
            });
          },
        );
      },
    );
  }
}

/// Track list item widget
class _TrackListItem extends StatelessWidget {
  final SpotifyTrack track;
  final bool isSelected;
  final VoidCallback onTap;

  const _TrackListItem({
    required this.track,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: isSelected ? AppTheme.primaryColor.withOpacity(0.1) : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: isSelected
            ? const BorderSide(color: AppTheme.primaryColor, width: 2)
            : BorderSide.none,
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              // Album art
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: track.albumArtUrl != null
                    ? CachedNetworkImage(
                        imageUrl: track.albumArtUrl!,
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                        placeholder: (_, __) => Container(
                          width: 56,
                          height: 56,
                          color: Colors.grey[300],
                          child: const Icon(Icons.music_note),
                        ),
                        errorWidget: (_, __, ___) => Container(
                          width: 56,
                          height: 56,
                          color: Colors.grey[300],
                          child: const Icon(Icons.music_note),
                        ),
                      )
                    : Container(
                        width: 56,
                        height: 56,
                        color: Colors.grey[300],
                        child: const Icon(Icons.music_note),
                      ),
              ),
              const SizedBox(width: 12),
              // Track info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      track.artistName,
                      style: TextStyle(
                        color: Colors.grey[600],
                        fontSize: 12,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      track.albumName,
                      style: TextStyle(
                        color: Colors.grey[500],
                        fontSize: 11,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              // Duration & selection indicator
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    track.formattedDuration,
                    style: TextStyle(
                      color: Colors.grey[500],
                      fontSize: 12,
                    ),
                  ),
                  if (isSelected)
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Icon(
                        Icons.check_circle,
                        color: AppTheme.primaryColor,
                        size: 20,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
