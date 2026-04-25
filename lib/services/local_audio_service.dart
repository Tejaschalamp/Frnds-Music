/// Local Audio Service
/// 
/// Handles local audio/video file operations:
/// - Pick files from device storage
/// - Upload files to FREE hosting service (0x0.st)
/// - Play audio files from URLs
/// 
/// This is a backup feature when Spotify is not available

import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as path;
import 'package:http/http.dart' as http;

class LocalAudioService extends ChangeNotifier {
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final AudioPlayer _audioPlayer = AudioPlayer();
  
  // Current state
  bool _isUploading = false;
  bool _isPlaying = false;
  double _uploadProgress = 0.0;
  String? _currentFileName;
  String? _currentFileUrl;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  
  // Getters
  bool get isUploading => _isUploading;
  bool get isPlaying => _isPlaying;
  double get uploadProgress => _uploadProgress;
  String? get currentFileName => _currentFileName;
  String? get currentFileUrl => _currentFileUrl;
  Duration get position => _position;
  Duration get duration => _duration;
  AudioPlayer get player => _audioPlayer;
  
  LocalAudioService() {
    _initAudioPlayer();
  }
  
  void _initAudioPlayer() {
    // Listen to position changes
    _audioPlayer.positionStream.listen((pos) {
      _position = pos;
      notifyListeners();
    });
    
    // Listen to duration changes
    _audioPlayer.durationStream.listen((dur) {
      _duration = dur ?? Duration.zero;
      notifyListeners();
    });
    
    // Listen to player state changes
    _audioPlayer.playerStateStream.listen((state) {
      _isPlaying = state.playing;
      notifyListeners();
    });
  }
  
  /// Pick an audio or video file from device
  /// Returns the selected file or null if cancelled
  Future<PlatformFile?> pickAudioFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['mp3', 'wav', 'aac', 'm4a', 'flac', 'ogg', 'mp4', 'mkv', 'avi', 'mov'],
        allowMultiple: false,
      );
      
      if (result != null && result.files.isNotEmpty) {
        return result.files.first;
      }
      return null;
    } catch (e) {
      debugPrint('Error picking file: $e');
      return null;
    }
  }
  
  /// Upload a file to Firebase Storage
  /// Returns the download URL or null on failure
  /// Optional onProgress callback for upload progress (0.0 to 1.0)
  Future<String?> uploadFile(
    PlatformFile file, 
    String senderId, 
    {void Function(double progress)? onProgress}
  ) async {
    if (file.path == null) {
      debugPrint('File path is null');
      return null;
    }
    
    try {
      _isUploading = true;
      _uploadProgress = 0.0;
      _currentFileName = file.name;
      notifyListeners();
      
      // Create a unique file path
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final extension = path.extension(file.name);
      final storagePath = 'shared_audio/$senderId/${timestamp}_${file.name}';
      
      // Get file reference
      final ref = _storage.ref().child(storagePath);
      
      // Upload file with progress tracking
      final uploadTask = ref.putFile(
        File(file.path!),
        SettableMetadata(
          contentType: _getContentType(extension),
          customMetadata: {
            'originalName': file.name,
            'uploadedBy': senderId,
            'uploadedAt': DateTime.now().toIso8601String(),
          },
        ),
      );
      
      // Listen to upload progress
      uploadTask.snapshotEvents.listen((event) {
        _uploadProgress = event.bytesTransferred / event.totalBytes;
        onProgress?.call(_uploadProgress);
        notifyListeners();
      });
      
      // Wait for upload to complete
      await uploadTask;
      
      // Get download URL
      final downloadUrl = await ref.getDownloadURL();
      
      _isUploading = false;
      _uploadProgress = 1.0;
      _currentFileUrl = downloadUrl;
      notifyListeners();
      
      return downloadUrl;
    } catch (e) {
      debugPrint('Error uploading file: $e');
      _isUploading = false;
      _uploadProgress = 0.0;
      notifyListeners();
      return null;
    }
  }
  
  /// Upload file to FREE hosting service
  /// Tries multiple free hosting services for reliability
  /// Returns the download URL or null on failure
  Future<String?> uploadToFreeHost(
    PlatformFile file,
    {void Function(double progress)? onProgress}
  ) async {
    if (file.path == null) {
      debugPrint('File path is null');
      return null;
    }
    
    try {
      _isUploading = true;
      _uploadProgress = 0.0;
      _currentFileName = file.name;
      notifyListeners();
      
      final fileToUpload = File(file.path!);
      final fileSize = await fileToUpload.length();
      
      // Check file size (max 100MB for free services)
      if (fileSize > 100 * 1024 * 1024) {
        debugPrint('File too large (max 100MB for free hosting)');
        _isUploading = false;
        notifyListeners();
        return null;
      }
      
      onProgress?.call(0.1);
      _uploadProgress = 0.1;
      notifyListeners();
      
      // Try catbox.moe first (allows anonymous uploads, mobile-friendly)
      String? downloadUrl = await _uploadToCatbox(file, onProgress);
      
      // If catbox fails, try litterbox (temporary files)
      if (downloadUrl == null) {
        debugPrint('catbox.moe failed, trying litterbox...');
        downloadUrl = await _uploadToLitterbox(file, onProgress);
      }
      
      // If litterbox fails, try gofile.io
      if (downloadUrl == null) {
        debugPrint('litterbox failed, trying gofile.io...');
        downloadUrl = await _uploadToGofile(file, onProgress);
      }
      
      if (downloadUrl != null) {
        _isUploading = false;
        _uploadProgress = 1.0;
        _currentFileUrl = downloadUrl;
        notifyListeners();
        debugPrint('File uploaded successfully: $downloadUrl');
        return downloadUrl;
      } else {
        _isUploading = false;
        _uploadProgress = 0.0;
        notifyListeners();
        return null;
      }
    } catch (e) {
      debugPrint('Error uploading to free host: $e');
      _isUploading = false;
      _uploadProgress = 0.0;
      notifyListeners();
      return null;
    }
  }
  
  /// Upload to catbox.moe (permanent files, mobile-friendly)
  Future<String?> _uploadToCatbox(PlatformFile file, void Function(double)? onProgress) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('https://catbox.moe/user/api.php'),
      );
      
      request.fields['reqtype'] = 'fileupload';
      
      request.files.add(
        await http.MultipartFile.fromPath(
          'fileToUpload',
          file.path!,
          filename: file.name,
        ),
      );
      
      onProgress?.call(0.4);
      _uploadProgress = 0.4;
      notifyListeners();
      
      final streamedResponse = await request.send().timeout(
        const Duration(minutes: 5),
        onTimeout: () => throw Exception('Upload timeout'),
      );
      
      onProgress?.call(0.8);
      _uploadProgress = 0.8;
      notifyListeners();
      
      final response = await http.Response.fromStream(streamedResponse);
      
      if (response.statusCode == 200 && response.body.startsWith('https://')) {
        return response.body.trim();
      }
      debugPrint('catbox.moe failed: ${response.statusCode} - ${response.body}');
      return null;
    } catch (e) {
      debugPrint('catbox.moe error: $e');
      return null;
    }
  }
  
  /// Upload to litterbox.catbox.moe (temporary files, 1 hour - 72 hours)
  Future<String?> _uploadToLitterbox(PlatformFile file, void Function(double)? onProgress) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('https://litterbox.catbox.moe/resources/internals/api.php'),
      );
      
      request.fields['reqtype'] = 'fileupload';
      request.fields['time'] = '72h'; // Keep file for 72 hours
      
      request.files.add(
        await http.MultipartFile.fromPath(
          'fileToUpload',
          file.path!,
          filename: file.name,
        ),
      );
      
      onProgress?.call(0.5);
      _uploadProgress = 0.5;
      notifyListeners();
      
      final streamedResponse = await request.send().timeout(
        const Duration(minutes: 5),
      );
      
      onProgress?.call(0.9);
      _uploadProgress = 0.9;
      notifyListeners();
      
      final response = await http.Response.fromStream(streamedResponse);
      
      if (response.statusCode == 200 && response.body.startsWith('https://')) {
        return response.body.trim();
      }
      debugPrint('litterbox failed: ${response.statusCode} - ${response.body}');
      return null;
    } catch (e) {
      debugPrint('litterbox error: $e');
      return null;
    }
  }
  
  /// Upload to gofile.io (free, no limits)
  Future<String?> _uploadToGofile(PlatformFile file, void Function(double)? onProgress) async {
    try {
      // First get the best server
      final serverResponse = await http.get(
        Uri.parse('https://api.gofile.io/servers'),
      ).timeout(const Duration(seconds: 10));
      
      String server = 'store1'; // default
      if (serverResponse.statusCode == 200) {
        final serverMatch = RegExp(r'"server"\s*:\s*"([^"]+)"').firstMatch(serverResponse.body);
        if (serverMatch != null) {
          server = serverMatch.group(1)!;
        }
      }
      
      onProgress?.call(0.3);
      _uploadProgress = 0.3;
      notifyListeners();
      
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('https://$server.gofile.io/contents/uploadFile'),
      );
      
      request.files.add(
        await http.MultipartFile.fromPath(
          'file',
          file.path!,
          filename: file.name,
        ),
      );
      
      onProgress?.call(0.6);
      _uploadProgress = 0.6;
      notifyListeners();
      
      final streamedResponse = await request.send().timeout(
        const Duration(minutes: 5),
      );
      
      onProgress?.call(0.9);
      _uploadProgress = 0.9;
      notifyListeners();
      
      final response = await http.Response.fromStream(streamedResponse);
      
      if (response.statusCode == 200) {
        // Parse JSON response to get download link
        // Format: {"status":"ok","data":{"downloadPage":"https://gofile.io/d/xxx","code":"xxx","parentFolder":"xxx","fileId":"xxx","fileName":"xxx","md5":"xxx"}}
        final linkMatch = RegExp(r'"downloadPage"\s*:\s*"([^"]+)"').firstMatch(response.body);
        if (linkMatch != null) {
          // Gofile returns a page link, we need to construct direct link
          final code = RegExp(r'"code"\s*:\s*"([^"]+)"').firstMatch(response.body)?.group(1);
          if (code != null) {
            // Return the download page - listener will open it
            return 'https://gofile.io/d/$code';
          }
        }
      }
      debugPrint('gofile.io failed: ${response.statusCode} - ${response.body}');
      return null;
    } catch (e) {
      debugPrint('gofile.io error: $e');
      return null;
    }
  }
  
  /// Play audio from a URL
  Future<bool> playFromUrl(String url, {String? fileName}) async {
    try {
      _currentFileName = fileName;
      _currentFileUrl = url;
      
      await _audioPlayer.setUrl(url);
      await _audioPlayer.play();
      
      return true;
    } catch (e) {
      debugPrint('Error playing audio: $e');
      return false;
    }
  }
  
  /// Pause playback
  Future<void> pause() async {
    await _audioPlayer.pause();
  }
  
  /// Resume playback
  Future<void> resume() async {
    await _audioPlayer.play();
  }
  
  /// Stop playback
  Future<void> stop() async {
    await _audioPlayer.stop();
    _currentFileName = null;
    _currentFileUrl = null;
    notifyListeners();
  }
  
  /// Seek to a position
  Future<void> seek(Duration position) async {
    await _audioPlayer.seek(position);
  }
  
  /// Get content type from file extension
  String _getContentType(String extension) {
    switch (extension.toLowerCase()) {
      case '.mp3':
        return 'audio/mpeg';
      case '.wav':
        return 'audio/wav';
      case '.aac':
        return 'audio/aac';
      case '.m4a':
        return 'audio/mp4';
      case '.flac':
        return 'audio/flac';
      case '.ogg':
        return 'audio/ogg';
      case '.mp4':
        return 'video/mp4';
      case '.mkv':
        return 'video/x-matroska';
      case '.avi':
        return 'video/x-msvideo';
      case '.mov':
        return 'video/quicktime';
      default:
        return 'application/octet-stream';
    }
  }
  
  /// Format duration for display
  static String formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    
    if (hours > 0) {
      return '${twoDigits(hours)}:${twoDigits(minutes)}:${twoDigits(seconds)}';
    }
    return '${twoDigits(minutes)}:${twoDigits(seconds)}';
  }
  
  @override
  void dispose() {
    _audioPlayer.dispose();
    super.dispose();
  }
}
