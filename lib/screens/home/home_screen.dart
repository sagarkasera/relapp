// lib/screens/home/home_screen.dart
//
// ✅ FIXES:
//  • ReelVideoPlayer import — sirf reel_video_player.dart se aata hai
//  • UploadScreen import — sirf upload/upload_screen.dart se
//  • Dono alag imports — koi conflict nahi
//  • ReelVideoPlayer.pauseAll() static method kaam karta hai
//  • ✅ NEW: Info pills row -> Wrap (RIGHT OVERFLOWED BY 2.7 PIXELS fix)
//  • ✅ NEW: Reel UI ab Instagram jaisa minimal/clean — koi bada glass
//    card nahi. Bottom-left mein chota avatar + @handle + Follow,
//    2-line caption, audio line. Right side mein slim like/comment/share
//    icons with small counts. Top bar plain text tabs hai.
//  • ✅ NEW: PageView mein _ReelScrollPhysics — Insta/TikTok jaisi
//    smooth/snappy vertical reel scrolling (halka flick = next reel).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../controllers/profile_controller.dart';
import '../../controllers/video_controller.dart';
import '../../services/supabase_service.dart';
import '../../utils/helpers.dart';
import '../../utils/route_observer.dart';
import '../../widgets/comment_sheet.dart';
import '../../widgets/follow_button.dart';
import '../../widgets/like_button.dart';
import '../../widgets/reel_video_player.dart'; // ✅ ReelVideoPlayer + pauseAll — no UploadScreen
import '../profile/profile_screen.dart';
import '../search/search_screen.dart';
import '../upload/upload_screen.dart'; // ✅ UploadScreen sirf yahan se

// ─────────────────────────────────────────────────────────────────────────────
// ✅ FIX: Pehla spring "underdamped" tha (damping ratio < 1) — isliye drag
// karne par next/prev reel THODA dikhti thi aur phir WAPAS chali jaati thi
// (overshoot + bounce-back). Insta/TikTok mein aisa nahi hota: ek flick =
// seedha 1 page move, smooth settle, koi bounce nahi.
//
// Fix: damping ratio >= 1 (overdamped/critically damped) rakha hai — isse
// simulation target page tak seedha pahunchti hai, overshoot nahi karti.
// Mass kam (0.3) rakha hai for "light" feel, stiffness thodi badhi (160) for
// quick settle. minFlingVelocity ko default se thoda kam (30) kiya hai
// taaki halka sa bhi flick ek poora page move kare.
class _ReelScrollPhysics extends PageScrollPhysics {
  const _ReelScrollPhysics({super.parent});

  @override
  _ReelScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return _ReelScrollPhysics(parent: buildParent(ancestor));
  }

  @override
  SpringDescription get spring => SpringDescription.withDampingRatio(
        mass: 0.3,
        stiffness: 160.0,
        ratio: 1.2, // >1 => overdamped, koi overshoot/bounce-back nahi
      );

  // Halka flick bhi page-change fling count ho jaaye (default 50.0 se kam).
  @override
  double get minFlingVelocity => 30.0;
}


class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  static const routeName = '/home';

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with WidgetsBindingObserver, RouteAware {
  int _index = 0;
  int _feedIndex = 0;

  late final VideoController _videoController;
  late final ProfileController _profileController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _videoController = VideoController();
    _profileController = ProfileController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute) appRouteObserver.subscribe(this, route);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    appRouteObserver.unsubscribe(this);
    _videoController.dispose();
    super.dispose();
  }

  // ✅ ReelVideoPlayer.pauseAll() — static method, koi getter issue nahi
  @override
  void didPushNext() => ReelVideoPlayer.pauseAll();

  @override
  void didPopNext() {
    if (_index == 0) ReelVideoPlayer.pauseAll();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) ReelVideoPlayer.pauseAll();
  }

  void _setTab(int value) {
    if (value != 0) ReelVideoPlayer.pauseAll();
    setState(() => _index = value);
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      FeedView(
        controller: _videoController,
        profileController: _profileController,
        activeVideoIndex: _feedIndex,
        onVideoPageChanged: (value) => setState(() => _feedIndex = value),
      ),
      const SearchScreen(),
      UploadScreen(
        controller: _videoController,
        onPublished: () => setState(() {
          _index = 0;
          _feedIndex = 0;
        }),
      ),
      const ProfileScreen(),
    ];

    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _setTab,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Feed',
          ),
          NavigationDestination(
            icon: Icon(Icons.search),
            selectedIcon: Icon(Icons.search),
            label: 'Search',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_box_outlined),
            selectedIcon: Icon(Icons.add_box),
            label: 'Upload',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
class FeedView extends StatefulWidget {
  const FeedView({
    super.key,
    required this.controller,
    required this.profileController,
    required this.activeVideoIndex,
    required this.onVideoPageChanged,
  });

  final VideoController controller;
  final ProfileController profileController;
  final int activeVideoIndex;
  final ValueChanged<int> onVideoPageChanged;

  @override
  State<FeedView> createState() => _FeedViewState();
}

class _FeedViewState extends State<FeedView> {
  String? _currentUserId;
  late Future<Set<String>> _likedFuture;
  late Future<Set<String>> _followingFuture;
  Set<String> _likedIds = {};
  Set<String> _followingIds = {};

  @override
  void initState() {
    super.initState();
    _currentUserId = SupabaseService.client.auth.currentUser?.id;
    _likedFuture = _getLikedIds();
    _followingFuture = _getFollowingIds();
  }

  Future<Set<String>> _getLikedIds() async {
    if (_currentUserId == null) return {};
    final rows = await SupabaseService.client
        .from('video_likes')
        .select('video_id')
        .eq('user_id', _currentUserId!);
    return rows.map<String>((r) => r['video_id'].toString()).toSet();
  }

  Future<Set<String>> _getFollowingIds() async {
    if (_currentUserId == null) return {};
    final rows = await SupabaseService.client
        .from('follows')
        .select('following_id')
        .eq('follower_id', _currentUserId!);
    return rows.map<String>((r) => r['following_id'].toString()).toSet();
  }

  void _onLikeToggled(String videoId, bool nowLiked) {
    setState(() {
      if (nowLiked) {
        _likedIds.add(videoId);
      } else {
        _likedIds.remove(videoId);
      }
    });
  }

  void _onFollowToggled(String authorId, bool nowFollowing) {
    setState(() {
      if (nowFollowing) {
        _followingIds.add(authorId);
      } else {
        _followingIds.remove(authorId);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Set<String>>(
      future: _likedFuture,
      builder: (context, likedSnap) {
        if (likedSnap.hasData && _likedIds.isEmpty) {
          _likedIds = likedSnap.data!;
        }
        return FutureBuilder<Set<String>>(
          future: _followingFuture,
          builder: (context, followSnap) {
            if (followSnap.hasData && _followingIds.isEmpty) {
              _followingIds = followSnap.data!;
            }
            return StreamBuilder<List<Map<String, dynamic>>>(
              stream: widget.controller.feedStream(),
              builder: (context, snapshot) {
                if (snapshot.hasError) return _buildError(snapshot.error);
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const _FeedLoadingState();
                }
                final rows = snapshot.data ?? [];
                if (rows.isEmpty) return const _EmptyFeedState();

                final videoUrls = rows
                    .map((r) => (r['video_url'] ?? '').toString())
                    .where((u) => u.isNotEmpty)
                    .toList();

                return PageView.builder(
                  scrollDirection: Axis.vertical,
                  physics: const _ReelScrollPhysics(),
                  itemCount: rows.length,
                  onPageChanged: (value) {
                    widget.onVideoPageChanged(value);
                    widget.controller.prefetchAround(value, videoUrls);
                    final id = (rows[value]['id'] ?? '').toString();
                    if (id.isNotEmpty) widget.controller.recordView(id);
                  },
                  itemBuilder: (context, index) {
                    final row = rows[index];
                    final videoId = (row['id'] ?? '').toString();
                    final authorId = (row['user_id'] ?? '').toString();
                    final videoUrl = (row['video_url'] ?? '').toString();

                    return _ReelCard(
                      row: row,
                      pageIndex: index,
                      tags: List<String>.from(row['hashtags'] ?? []),
                      authorId: authorId,
                      authorName:
                          (row['creator_name'] ?? 'Creator').toString(),
                      authorHandle:
                          (row['creator_handle'] ?? '@creator').toString(),
                      likeCount: (row['like_count'] ?? 0).toString(),
                      commentCount: (row['comment_count'] ?? 0).toString(),
                      viewCount: (row['view_count'] ?? 0).toString(),
                      isLiked: _likedIds.contains(videoId),
                      isFollowing: _followingIds.contains(authorId),
                      isActive: index == widget.activeVideoIndex,
                      videoUrl: videoUrl,
                      controller: widget.controller,
                      profileController: widget.profileController,
                      currentUserId: _currentUserId,
                      onLikeToggled: _onLikeToggled,
                      onFollowToggled: _onFollowToggled,
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildError(Object? error) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 48, color: Colors.redAccent),
          const SizedBox(height: 16),
          const Text('Failed to load feed',
              style: TextStyle(color: Colors.white70)),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: () => setState(() {
              _likedFuture = _getLikedIds();
              _followingFuture = _getFollowingIds();
            }),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
class _EmptyFeedState extends StatelessWidget {
  const _EmptyFeedState();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xff060816), Color(0xff121a2d), Color(0xff08243a)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .06),
                shape: BoxShape.circle,
                border:
                    Border.all(color: Colors.white.withValues(alpha: .08)),
              ),
              child: const Icon(Icons.video_library_outlined,
                  size: 40, color: Colors.white),
            ),
            const SizedBox(height: 18),
            const Text('No reels yet',
                style:
                    TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            Text(
              'Upload the first reel and it will appear here instantly.',
              textAlign: TextAlign.center,
              style:
                  TextStyle(color: Colors.white.withValues(alpha: .7)),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
class _ReelCard extends StatelessWidget {
  const _ReelCard({
    required this.row,
    required this.pageIndex,
    required this.tags,
    required this.authorId,
    required this.authorName,
    required this.authorHandle,
    required this.likeCount,
    required this.commentCount,
    required this.viewCount,
    required this.isLiked,
    required this.isFollowing,
    required this.isActive,
    required this.videoUrl,
    required this.controller,
    required this.profileController,
    required this.currentUserId,
    required this.onLikeToggled,
    required this.onFollowToggled,
  });

  final Map<String, dynamic> row;
  final int pageIndex;
  final List<String> tags;
  final String authorId;
  final String authorName;
  final String authorHandle;
  final String likeCount;
  final String commentCount;
  final String viewCount;
  final bool isLiked;
  final bool isFollowing;
  final bool isActive;
  final String videoUrl;
  final VideoController controller;
  final ProfileController profileController;
  final String? currentUserId;
  final void Function(String videoId, bool nowLiked) onLikeToggled;
  final void Function(String authorId, bool nowFollowing) onFollowToggled;

  @override
  Widget build(BuildContext context) {
    final videoId = row['id'].toString();

    return Stack(
      fit: StackFit.expand,
      children: [
        Container(color: const Color(0xff050816)),

        // ✅ ReelVideoPlayer — pool-based, no conflict
        if (videoUrl.isNotEmpty)
          ReelVideoPlayer(
            videoUrl: videoUrl,
            pageIndex: pageIndex,
            isActive: isActive,
          ),

        // Gradient overlay
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: .12),
                    Colors.black.withValues(alpha: .56),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ),
        ),

        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ✅ Minimal top bar — plain text tabs, no pill background
                Row(
                  children: [
                    const _MinimalTab(label: 'For You', selected: true),
                    const SizedBox(width: 18),
                    _MinimalTab(
                      label: 'Following',
                      selected: false,
                      onTap: () => ReelVideoPlayer.pauseAll(),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () {
                        ReelVideoPlayer.pauseAll();
                        Navigator.pushNamed(
                            context, SearchScreen.routeName);
                      },
                      icon: const Icon(Icons.search, color: Colors.white),
                    ),
                  ],
                ),
                const Spacer(),

                // ✅ Bottom bar — clean Instagram-style: small profile +
                // username + Follow on the left, caption + audio below,
                // and a slim action column on the right.
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 16,
                                backgroundColor: const Color(0xff25d0f0),
                                child: Text(
                                  initial(authorName),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.black,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  authorHandle,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (currentUserId != null &&
                                  currentUserId != authorId) ...[
                                const SizedBox(width: 12),
                                GestureDetector(
                                  onTap: () {
                                    final nowFollowing = !isFollowing;
                                    if (isFollowing) {
                                      profileController.unfollowUser(
                                          currentUserId!, authorId);
                                    } else {
                                      profileController.followUser(
                                          currentUserId!, authorId);
                                    }
                                    onFollowToggled(authorId, nowFollowing);
                                  },
                                  child: Text(
                                    isFollowing ? 'Following' : 'Follow',
                                    style: TextStyle(
                                      color: isFollowing
                                          ? Colors.white.withValues(alpha: .65)
                                          : Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if ((row['caption'] ?? '').toString().isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              (row['caption'] ?? '').toString(),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                height: 1.3,
                              ),
                            ),
                          ],
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(Icons.music_note,
                                  size: 13, color: Colors.white),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  (row['music'] ?? 'Original audio')
                                      .toString(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: .85),
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),

                    // Slim right-side action column
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        LikeButton(
                          count: likeCount,
                          isLiked: isLiked,
                          onTap: currentUserId == null
                              ? () {}
                              : () {
                                  final nowLiked = !isLiked;
                                  controller.toggleLike(
                                      videoId, currentUserId!, isLiked);
                                  onLikeToggled(videoId, nowLiked);
                                },
                        ),
                        const SizedBox(height: 18),
                        _ActionButton(
                          icon: Icons.mode_comment_outlined,
                          label: commentCount,
                          onTap: () => CommentSheet.open(
                            context,
                            videoId: videoId,
                            title: (row['caption'] ?? '').toString(),
                            authorHandle: authorHandle,
                          ),
                        ),
                        const SizedBox(height: 18),
                        _ActionButton(
                          icon: Icons.send_outlined,
                          label: 'Share',
                          onTap: () async {
                            final text =
                                'Check out this reel: ${videoUrl.isNotEmpty ? videoUrl : videoId}';
                            await Clipboard.setData(ClipboardData(text: text));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Reel link copied'),
                                ),
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _FeedLoadingState extends StatelessWidget {
  const _FeedLoadingState();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xff060816), Color(0xff121a2d), Color(0xff08243a)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: const Center(
        child: SizedBox(
          width: 36,
          height: 36,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
class _MinimalTab extends StatelessWidget {
  const _MinimalTab({
    required this.label,
    required this.selected,
    this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 16,
            color: selected
                ? Colors.white
                : Colors.white.withValues(alpha: .6),
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

// ✅ Minimal action button — Instagram style: icon + small count below,
// no background circle / pill.
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color = Colors.white,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(28),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}


String initial(String name) {
  if (name.isEmpty) return '?';
  final parts = name.trim().split(' ');
  if (parts.length == 1) return parts[0][0].toUpperCase();
  return (parts[0][0] + parts[1][0]).toUpperCase();
}
