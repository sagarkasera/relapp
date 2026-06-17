import 'package:flutter/material.dart';

class FollowButton extends StatelessWidget {
  const FollowButton({super.key, required this.isFollowing, required this.onTap});

  final bool isFollowing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      child: Text(isFollowing ? 'Following' : 'Follow'),
    );
  }
}
