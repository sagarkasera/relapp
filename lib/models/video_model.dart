import 'package:flutter/material.dart';
import 'user_model.dart';

class VideoModel {
  VideoModel({
    required this.id,
    required this.creator,
    required this.caption,
    required this.tags,
    required this.music,
    required this.likes,
    required this.comments,
    required this.shares,
    required this.gradient,
    this.isLiked = false,
  });

  final String id;
  final UserModel creator;
  final String caption;
  final List<String> tags;
  final String music;
  final List<Color> gradient;
  int likes;
  int comments;
  int shares;
  bool isLiked;
}
