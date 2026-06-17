import 'package:flutter/material.dart';

class UserModel {
  UserModel({
    required this.id,
    required this.name,
    required this.handle,
    required this.bio,
    required this.avatarColor,
    this.isFollowing = false,
  });

  final String id;
  final String name;
  final String handle;
  final String bio;
  final Color avatarColor;
  bool isFollowing;
}
