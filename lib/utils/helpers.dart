/// Common Utilities
/// 
/// Shared utility functions and helpers used throughout the app.

import 'package:flutter/material.dart';

/// Show a snackbar with a message
void showSnackBar(BuildContext context, String message, {bool isError = false}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: isError ? Colors.red : null,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
      ),
    ),
  );
}

/// Format duration from milliseconds to mm:ss
String formatDuration(int milliseconds) {
  final minutes = (milliseconds / 60000).floor();
  final seconds = ((milliseconds % 60000) / 1000).floor();
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}

/// Get initials from a name (max 2 characters)
String getInitials(String name) {
  if (name.isEmpty) return '?';
  
  final parts = name.trim().split(' ');
  if (parts.length == 1) {
    return parts[0][0].toUpperCase();
  }
  return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
}

/// Validate email format
bool isValidEmail(String email) {
  return RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(email);
}

/// Debounce helper for search input
class Debouncer {
  final int milliseconds;
  Timer? _timer;

  Debouncer({this.milliseconds = 500});

  void run(VoidCallback action) {
    _timer?.cancel();
    _timer = Timer(Duration(milliseconds: milliseconds), action);
  }

  void cancel() {
    _timer?.cancel();
  }
}

// Timer import
import 'dart:async';
