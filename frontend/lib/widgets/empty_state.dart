import 'package:flutter/material.dart';

/// A large icon with a very short caption, centered, for empty screens.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;

  const EmptyState({required this.icon, required this.text, super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 72, color: Colors.grey[400]),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, color: Colors.grey[600]),
          ),
        ],
      ),
    );
  }
}
