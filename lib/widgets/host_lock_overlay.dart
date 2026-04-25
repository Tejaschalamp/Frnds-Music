/// Host Lock Overlay Widget
/// 
/// A full-screen overlay displayed when a play command is received.
/// Shows "Host Mode Active 🔒" with a 5-second countdown.
/// Prevents user from controlling playback during the countdown.
/// 
/// Features:
/// - Animated countdown circle
/// - Track information display
/// - Host name who selected the song
/// - Visually indicates the host lock state

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../config/app_theme.dart';

class HostLockOverlay extends StatefulWidget {
  final String hostName;
  final String trackName;
  final String artistName;
  final String? albumArtUrl;
  final int countdown;

  const HostLockOverlay({
    super.key,
    required this.hostName,
    required this.trackName,
    required this.artistName,
    this.albumArtUrl,
    required this.countdown,
  });

  @override
  State<HostLockOverlay> createState() => _HostLockOverlayState();
}

class _HostLockOverlayState extends State<HostLockOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    
    // Pulsing animation for the lock icon
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.2).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black.withOpacity(0.95),
      child: SafeArea(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Lock icon with pulse animation
            AnimatedBuilder(
              animation: _pulseAnimation,
              builder: (context, child) {
                return Transform.scale(
                  scale: _pulseAnimation.value,
                  child: Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withOpacity(0.2),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppTheme.primaryColor,
                        width: 3,
                      ),
                    ),
                    child: const Icon(
                      Icons.lock,
                      size: 50,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 32),

            // "Host Mode Active" text
            const Text(
              'Host Mode Active 🔒',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 16),

            // Host name
            Text(
              '${widget.hostName} is controlling your music',
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey[400],
              ),
            ),
            const SizedBox(height: 48),

            // Album art with glow effect
            Container(
              width: 200,
              height: 200,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.primaryColor.withOpacity(0.4),
                    blurRadius: 30,
                    spreadRadius: 5,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: widget.albumArtUrl != null
                    ? CachedNetworkImage(
                        imageUrl: widget.albumArtUrl!,
                        fit: BoxFit.cover,
                        placeholder: (_, __) => _buildPlaceholder(),
                        errorWidget: (_, __, ___) => _buildPlaceholder(),
                      )
                    : _buildPlaceholder(),
              ),
            ),
            const SizedBox(height: 24),

            // Track info
            Text(
              widget.trackName,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 8),
            Text(
              widget.artistName,
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey[400],
              ),
            ),
            const SizedBox(height: 48),

            // Countdown timer with circular progress
            _buildCountdownTimer(),
            const SizedBox(height: 16),

            // Countdown text
            Text(
              'Controls available in ${widget.countdown}s',
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey[500],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Build placeholder for album art
  Widget _buildPlaceholder() {
    return Container(
      color: Colors.grey[800],
      child: const Icon(
        Icons.music_note,
        size: 60,
        color: Colors.grey,
      ),
    );
  }

  /// Build animated countdown timer
  Widget _buildCountdownTimer() {
    // Calculate progress (5 seconds total)
    final progress = widget.countdown / 5.0;

    return SizedBox(
      width: 80,
      height: 80,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Background circle
          SizedBox(
            width: 80,
            height: 80,
            child: CircularProgressIndicator(
              value: 1.0,
              strokeWidth: 4,
              valueColor: AlwaysStoppedAnimation<Color>(
                Colors.grey[800]!,
              ),
            ),
          ),
          // Progress circle
          SizedBox(
            width: 80,
            height: 80,
            child: CircularProgressIndicator(
              value: progress,
              strokeWidth: 4,
              valueColor: const AlwaysStoppedAnimation<Color>(
                AppTheme.primaryColor,
              ),
            ),
          ),
          // Countdown number
          Text(
            '${widget.countdown}',
            style: const TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}
