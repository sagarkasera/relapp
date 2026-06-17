import 'package:flutter/material.dart';
import '../models/comment_model.dart';
import '../models/user_model.dart';
import '../models/video_model.dart';

class AppController extends ChangeNotifier {
  final UserModel currentUser = UserModel(
    id: 'u0',
    name: 'Aarav Creator',
    handle: '@aarav',
    bio: 'Daily reels, edits, and creator experiments.',
    avatarColor: const Color(0xffffd166),
  );

  final List<UserModel> creators = [
    UserModel(id: 'u1', name: 'Neha Films', handle: '@nehafilms', bio: 'Travel filmmaker and color grading nerd.', avatarColor: const Color(0xff06d6a0)),
    UserModel(id: 'u2', name: 'Kabir Kitchen', handle: '@kabircooks', bio: 'Fast recipes for busy people.', avatarColor: const Color(0xffff6b6b)),
    UserModel(id: 'u3', name: 'Devika Codes', handle: '@devikacodes', bio: 'Mobile app builds, UI notes, and dev life.', avatarColor: const Color(0xff4dabf7)),
  ];

  late final List<VideoModel> videos = [
    VideoModel(
      id: 'v1',
      creator: creators[0],
      caption: 'Mumbai rain walk with cinematic cuts',
      tags: const ['#mumbai', '#travel', '#cinematic'],
      music: 'Monsoon Lofi - Studio Mix',
      likes: 12400,
      comments: 328,
      shares: 91,
      gradient: const [Color(0xff151c2f), Color(0xff00b4d8)],
    ),
    VideoModel(
      id: 'v2',
      creator: creators[1],
      caption: '30 sec paneer wrap recipe',
      tags: const ['#food', '#recipe', '#quickbites'],
      music: 'Kitchen Pop Beat',
      likes: 8600,
      comments: 214,
      shares: 143,
      gradient: const [Color(0xff2d1b38), Color(0xffff7a59)],
    ),
    VideoModel(
      id: 'v3',
      creator: creators[2],
      caption: 'Flutter UI transition idea for reel apps',
      tags: const ['#flutter', '#dev', '#ui'],
      music: 'Synth Build 88',
      likes: 19300,
      comments: 681,
      shares: 252,
      gradient: const [Color(0xff0f2027), Color(0xff2c5364)],
    ),
  ];

  final List<CommentModel> comments = [
    const CommentModel(author: 'Neha', message: 'This edit is really clean.', timeAgo: '1 min ago'),
    const CommentModel(author: 'Kabir', message: 'Music sync looks premium.', timeAgo: '5 min ago'),
    const CommentModel(author: 'Devika', message: 'Nice motion rhythm.', timeAgo: '12 min ago'),
  ];

  final List<String> drafts = ['City cut sequence', 'Recipe short', 'Flutter build teaser'];
  final List<String> hashtags = ['#flutter', '#travel', '#food', '#cinematic', '#mumbai', '#creator'];
  final List<String> liveEvents = ['Friday live edit session', 'Q&A: creator monetization', 'Weekly upload challenge'];
  final List<String> monetizationCards = ['Brand deals', 'Tips and gifts', 'Paid subscriptions', 'Affiliate reels'];
  final List<String> musicTracks = ['Original Audio', 'Monsoon Lofi - Studio Mix', 'Kitchen Pop Beat', 'Synth Build 88', 'Night Drive Pulse'];
  final List<String> filters = ['Clean', 'Warm', 'Vintage', 'Neon', 'Mono'];

  final List<String> notifications = [
    'Neha liked your latest reel.',
    'Kabir commented: Smooth transition!',
    '12 new followers from #flutter.',
  ];

  void toggleLike(String videoId) {
    final video = videos.firstWhere((item) => item.id == videoId);
    video.isLiked = !video.isLiked;
    video.likes += video.isLiked ? 1 : -1;
    notifyListeners();
  }

  void follow(UserModel user) {
    user.isFollowing = !user.isFollowing;
    notifyListeners();
  }

  void publishDraft({required String caption, required String source, required String music}) {
    final video = VideoModel(
      id: 'v${DateTime.now().millisecondsSinceEpoch}',
      creator: currentUser,
      caption: caption.isEmpty ? 'Untitled reel from $source' : caption,
      tags: const ['#new', '#upload'],
      music: music,
      likes: 0,
      comments: 0,
      shares: 0,
      gradient: const [Color(0xff113f67), Color(0xff00c9a7)],
    );
    videos.insert(0, video);
    drafts.insert(0, video.caption);
    notifications.insert(0, 'Your new reel is live.');
    notifyListeners();
  }

  void addNotification(String title) {
    notifications.insert(0, title);
    notifyListeners();
  }
}
