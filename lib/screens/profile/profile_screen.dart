// lib/screens/profile/profile_screen.dart
//
// ✅ FIXES (this version):
//  • Light theme — Instagram jaisa white/black UI (dark theme hata diya)
//  • Profile header layout — avatar + stats Instagram style row mein
//  • "Add your name", bio, link, "Add banners" pill — Instagram jaisa
//  • Professional dashboard card — light grey box
//  • Edit profile / Share profile pill buttons
//  • Tabs row — grid / reels / tagged icons
//  • Grid item ko unique ValueKey(video id/url) diya
//  • ✅ ROOT CAUSE FIX (same video repeat): ReelVideoPlayer ek 3-player
//    POOL use karta hai (slot = pageIndex % 3). Grid mein 3 se zyada
//    items same slot/player/controller share karte the, isliye groups
//    mein same video repeat ho raha tha. Ab grid mein ReelVideoPlayer
//    ki jagah naya `ReelThumbnail` widget use kiya hai — har tile apna
//    independent static image thumbnail dikhata hai (Instagram jaisa),
//    koi shared pool/state nahi. (Naya file: widgets/reel_thumbnail.dart
//    — pubspec.yaml mein video_thumbnail dependency add karni hogi)
//  • isActive/pool wala overhead grid se hata diya — sirf thumbnails
//  • Videos query se non-existent 'views' column hata diya — wo column
//    na hone se query error throw karti thi aur "No reels yet" dikhta
//    tha chahe DB mein videos exist karte ho
//  • snapshot.hasError ko explicitly handle kiya — ab query fail hone par
//    actual error message screen pe dikhega (debug ke liye)
//  • "1 follower / 0 following / 1.4K views" hardcoded DEMO numbers
//    (screenshot se copy-paste) hata diye — ab real Supabase data se
//    follower/following counts (table: 'follows') aur total views
//    (videos.views sum) load hote hain. Agar tumhara schema alag hai,
//    _loadFollowCounts() / _loadTotalViews() mein table/column names
//    badal lena.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../controllers/video_controller.dart';
import '../../services/supabase_service.dart';
import '../../widgets/reel_thumbnail.dart';
import '../auth/login_screen.dart';
import '../search/search_screen.dart';

// ── Instagram-style light palette ───────────────────────────────────────
const _kBg = Colors.white;
const _kText = Color(0xFF262626); // Instagram near-black
const _kSubText = Color(0xFF8E8E8E); // Instagram grey
const _kBorder = Color(0xFFDBDBDB);
const _kLink = Color(0xFF0095F6); // Instagram blue
const _kPillBg = Color(0xFFEFEFEF);
const _kDashboardBg = Color(0xFFFAFAFA);
const _kAccentGreen = Color(0xFF2ECC71);

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  static const routeName = '/profile';

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final VideoController _videoController;
  int _refreshNonce = 0;

  @override
  void initState() {
    super.initState();
    _videoController = VideoController();
  }

  @override
  void dispose() {
    _videoController.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>?> _loadProfile(String userId) async {
    try {
      return await SupabaseService.client
          .from('profiles')
          .select()
          .eq('id', userId)
          .maybeSingle();
    } catch (_) {
      return null;
    }
  }

  Future<void> _openEditProfileSheet({
    required String userId,
    required String displayName,
    required String handle,
    required String bio,
    required String avatarUrl,
  }) async {
    final nameController = TextEditingController(text: displayName);
    final handleController = TextEditingController(text: handle);
    final bioController = TextEditingController(text: bio);
    final avatarController = TextEditingController(text: avatarUrl);
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 8,
                bottom: MediaQuery.of(context).viewInsets.bottom + 16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Edit profile',
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'Name',
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: handleController,
                    decoration: const InputDecoration(
                      labelText: 'Handle',
                      prefixIcon: Icon(Icons.alternate_email),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: bioController,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Bio',
                      prefixIcon: Icon(Icons.description_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: avatarController,
                    decoration: const InputDecoration(
                      labelText: 'Avatar URL',
                      prefixIcon: Icon(Icons.image_outlined),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: saving
                        ? null
                        : () async {
                            setSheetState(() => saving = true);
                            try {
                              await SupabaseService.client.from('profiles').upsert({
                                'id': userId,
                                'name': nameController.text.trim(),
                                'handle': handleController.text.trim(),
                                'bio': bioController.text.trim(),
                                'avatar_url': avatarController.text.trim(),
                              });
                              if (!mounted) return;
                              setState(() => _refreshNonce++);
                              Navigator.of(sheetContext).pop();
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Profile updated'),
                                ),
                              );
                            } catch (error) {
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Profile update failed: $error'),
                                ),
                              );
                            } finally {
                              if (mounted) {
                                setSheetState(() => saving = false);
                              }
                            }
                          },
                    child: saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Save changes'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    nameController.dispose();
    handleController.dispose();
    bioController.dispose();
    avatarController.dispose();
  }

  Future<void> _shareProfile(String handle) async {
    await Clipboard.setData(ClipboardData(text: handle));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Profile handle copied')),
    );
  }

  Future<void> _signOut() async {
    await SupabaseService.client.auth.signOut();
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil(
      LoginScreen.routeName,
      (route) => false,
    );
  }

  // ✅ NAYA: real followers / following counts — pehle "1" aur "0"
  // hardcoded the (screenshot se copy paste demo numbers). Ab actual
  // `follows` table se count nikalte hain.
  //
  // ⚠️ IMPORTANT: agar tumhari follow table ka naam ya column names
  // alag hain to neeche 'follows', 'follower_id', 'following_id' ko
  // apne schema ke hisaab se badal do.
  Future<Map<String, int>> _loadFollowCounts(String userId) async {
    final client = SupabaseService.client;
    int followers = 0;
    int following = 0;

    try {
      final followersRes = await client
          .from('follows')
          .select('id')
          .eq('following_id', userId); // mujhe follow karne wale
      followers = (followersRes as List).length;
    } catch (_) {
      // table/column exist nahi karta — 0 hi rahega
    }

    try {
      final followingRes = await client
          .from('follows')
          .select('id')
          .eq('follower_id', userId); // jinhe maine follow kiya
      following = (followingRes as List).length;
    } catch (_) {
      // table/column exist nahi karta — 0 hi rahega
    }

    return {'followers': followers, 'following': following};
  }

  // ✅ NAYA: real total views — pehle "1.4K views in the last 30 days"
  // hardcoded text tha (screenshot se copy paste). Ab agar `videos`
  // table mein 'views' column hai to uska sum dikhata hai, warna
  // dashboard line hide ho jaati hai (fake number nahi dikhega).
  //
  // ⚠️ IMPORTANT: agar tumhari column ka naam 'views' nahi (e.g.
  // 'view_count') hai to neeche badal do.
  Future<int?> _loadTotalViews(String userId) async {
    final client = SupabaseService.client;
    try {
      final res = await client
          .from('videos')
          .select('view_count, views')
          .eq('user_id', userId);
      final list = res as List;
      if (list.isEmpty) return 0;
      int total = 0;
      for (final row in list) {
        final v = row['view_count'] ?? row['views'];
        if (v is num) total += v.toInt();
      }
      return total;
    } catch (_) {
      // 'views' column exist nahi karta — dashboard line hide karenge
      return null;
    }
  }

  // ✅ NAYA: profile + real follow counts + real total views — ek saath
  // load karte hain taaki nested FutureBuilders zyada na ho jaye.
  Future<Map<String, dynamic>> _loadHeaderData(String userId) async {
    final results = await Future.wait([
      _loadProfile(userId),
      _loadFollowCounts(userId),
      _loadTotalViews(userId),
    ]);
    return {
      'profile': results[0] as Map<String, dynamic>?,
      'followCounts': results[1] as Map<String, int>,
      'totalViews': results[2] as int?,
    };
  }

  @override
  Widget build(BuildContext context) {
    final client = SupabaseService.client;
    final user = client.auth.currentUser;

    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        backgroundColor: _kBg,
        elevation: 0,
        iconTheme: const IconThemeData(color: _kText),
        title: const Text(
          'Profile',
          style: TextStyle(
            color: _kText,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          IconButton(
            onPressed: () =>
                Navigator.pushNamed(context, SearchScreen.routeName),
            icon: const Icon(Icons.search, color: _kText),
          ),
          IconButton(
            onPressed: user == null ? null : _signOut,
            icon: const Icon(Icons.logout, color: _kText),
          ),
        ],
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        key: ValueKey(_refreshNonce),
        future: user == null
            ? Future.value(const {
                'profile': null,
                'followCounts': {'followers': 0, 'following': 0},
                'totalViews': null,
              })
            : _loadHeaderData(user.id),
        builder: (context, headerSnapshot) {
          final header = headerSnapshot.data ?? const {};
          final profile =
              (header['profile'] as Map<String, dynamic>?) ?? const {};
          final followCounts = (header['followCounts'] as Map<String, int>?) ??
              const {'followers': 0, 'following': 0};
          final totalViews = header['totalViews'] as int?;

          final displayName =
              (profile['name']?.toString().isNotEmpty == true)
                  ? profile['name'].toString()
                  : (user?.userMetadata?['name']?.toString().isNotEmpty ==
                          true)
                      ? user!.userMetadata!['name'].toString()
                      : (user?.email ?? 'Creator');
          final handle = profile['handle']?.toString().isNotEmpty == true
              ? profile['handle'].toString()
              : '@${(user?.email ?? 'user').split('@').first}';
          final bio = profile['bio']?.toString() ?? '';
          final avatarUrl = profile['avatar_url']?.toString() ?? '';

          return FutureBuilder<List<Map<String, dynamic>>>(
            // ✅ 'views' column hata diya — agar tumhari videos table mein
            // ye column nahi hai to query error throw karti thi, aur
            // FutureBuilder silently "No reels yet" dikhata tha
            // (chahe DB mein videos ho bhi). Original columns rakhe hain.
            future: client
                .from('videos')
                .select('id,caption,music,video_url,created_at')
                .eq('user_id', user?.id ?? '')
                .order('created_at', ascending: false),
            builder: (context, snapshot) {
              // ✅ Debug: agar query fail ho rahi hai to error screen pe
              // dikhao — taaki "No reels yet" vs "actual error" pata chale
              if (snapshot.hasError) {
                return Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Reels load nahi ho paaye',
                        style: TextStyle(
                          color: _kText,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${snapshot.error}',
                        style: const TextStyle(
                          color: Colors.red,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                );
              }

              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(child: CircularProgressIndicator()),
                );
              }

              final uploads = snapshot.data ?? const [];

              return ListView(
                padding: EdgeInsets.zero,
                children: [
                  const SizedBox(height: 8),

                  // ── Avatar + stats row ───────────────────────────────
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        Stack(
                          children: [
                            CircleAvatar(
                              radius: 40,
                              backgroundColor: _kPillBg,
                              backgroundImage: avatarUrl.isNotEmpty
                                  ? NetworkImage(avatarUrl)
                                  : null,
                              child: avatarUrl.isEmpty
                                  ? Text(
                                      displayName.isNotEmpty
                                          ? displayName[0].toUpperCase()
                                          : 'C',
                                      style: const TextStyle(
                                        fontSize: 28,
                                        fontWeight: FontWeight.w700,
                                        color: _kText,
                                      ),
                                    )
                                  : null,
                            ),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  color: _kLink,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: _kBg,
                                    width: 2,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.add,
                                  size: 14,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 28),
                        Expanded(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _Stat(
                                  value: '${uploads.length}', label: 'posts'),
                              _Stat(
                                  value: '${followCounts['followers'] ?? 0}',
                                  label: 'follower'),
                              _Stat(
                                  value: '${followCounts['following'] ?? 0}',
                                  label: 'following'),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // ── Name / bio / link ─────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Add your name',
                          style: TextStyle(
                            color: _kLink,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          displayName,
                          style: const TextStyle(
                            color: _kText,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 2),
                        if (bio.isNotEmpty)
                          Text(
                            bio,
                            style: const TextStyle(
                              color: _kText,
                              fontSize: 14,
                              height: 1.35,
                            ),
                          ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            const Icon(Icons.link,
                                size: 14, color: _kLink),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                handle,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: _kLink,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  // ── Add banners pill ──────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: OutlinedButton.icon(
                      onPressed: () {},
                      icon: const Icon(Icons.add, size: 16, color: _kText),
                      label: const Text(
                        'Add banners',
                        style: TextStyle(
                          color: _kText,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: _kBorder),
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 6),
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  // ── Professional dashboard card ──────────────────────
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _kDashboardBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _kBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Professional dashboard',
                            style: TextStyle(
                              color: _kText,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 6),
                          if (totalViews != null)
                            // ✅ Real total views (sum of 'views' column
                            // from videos table) — pehle "1.4K views in
                            // the last 30 days" hardcoded demo text tha
                            Row(
                              children: [
                                const Icon(Icons.north_east,
                                    size: 14, color: _kAccentGreen),
                                const SizedBox(width: 4),
                                Text(
                                  '$totalViews total views',
                                  style: const TextStyle(
                                    color: _kSubText,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            )
                          else
                            // 'views' column tumhari videos table mein
                            // nahi mila — fake number dikhane se behtar
                            // hai ye line hide kar dena. Agar tum view
                            // tracking add karna chahte ho, 'videos'
                            // table mein integer column 'views' add karo.
                            const Text(
                              'View stats unavailable',
                              style: TextStyle(
                                color: _kSubText,
                                fontSize: 13,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  // ── Edit profile / Share profile ─────────────────────
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: _PillButton(
                            label: 'Edit profile',
                            onTap: user == null
                                ? () {}
                                : () {
                                    _openEditProfileSheet(
                                      userId: user.id,
                                      displayName: displayName,
                                      handle: handle,
                                      bio: bio,
                                      avatarUrl: avatarUrl,
                                    );
                                  },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _PillButton(
                            label: 'Share profile',
                            onTap: user == null ? () {} : () => _shareProfile(handle),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // ── Tabs ───────────────────────────────────────────────
                  Container(
                    decoration: const BoxDecoration(
                      border: Border(
                        top: BorderSide(color: _kBorder),
                        bottom: BorderSide(color: _kBorder),
                      ),
                    ),
                    child: Row(
                      children: [
                        _TabIcon(icon: Icons.grid_on, isActive: true),
                        _TabIcon(icon: Icons.play_circle_outline),
                        _TabIcon(icon: Icons.person_pin_outlined),
                      ],
                    ),
                  ),

                  // ── Grid ──────────────────────────────────────────────
                  if (uploads.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(
                        child: Text(
                          'No reels yet',
                          style: TextStyle(color: _kSubText),
                        ),
                      ),
                    )
                  else
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(1.5),
                      itemCount: uploads.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 3,
                        crossAxisSpacing: 3,
                        childAspectRatio: 1, // ✅ square cells, Instagram jaisa
                      ),
                      itemBuilder: (context, index) {
                        final video = uploads[index];
                        final videoId = (video['id'] ?? index).toString();
                        final videoUrl =
                            (video['video_url'] ?? '').toString();

                        return _GridTile(
                          // ✅ unique key per video — pool-based player
                          // reuse ab ek hi instance ko mix nahi karega,
                          // jisse "double frame" dikhne wala bug fix hota
                          key: ValueKey('grid_tile_$videoId'),
                          videoUrl: videoUrl,
                          index: index,
                        );
                      },
                    ),

                  const SizedBox(height: 24),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Grid tile — square, full-bleed thumbnail, no crop/duplicate issue
// ─────────────────────────────────────────────────────────────────────────
class _GridTile extends StatelessWidget {
  const _GridTile({
    super.key,
    required this.videoUrl,
    required this.index,
  });

  final String videoUrl;
  final int index;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        // Fullscreen preview can be wired here later if needed.
      },
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (videoUrl.isNotEmpty)
              // ✅ ReelVideoPlayer (pooled, 3 players) ki jagah
              // ReelThumbnail use kar rahe hain. ReelVideoPlayer ka pool
              // sirf 3 players rakhta hai aur grid mein 3+ items same
              // player/controller share karte the — isi se "same video
              // repeat" wala bug aata tha. ReelThumbnail har tile ke liye
              // independent static image thumbnail dikhata hai (Instagram
              // jaisa), koi shared state nahi.
              ReelThumbnail(
                key: ValueKey('reel_thumb_${videoUrl}_$index'),
                videoUrl: videoUrl,
              )
            else
              Container(color: _kPillBg),

            // Play icon — top-right, small, like Instagram reels grid
            const Positioned(
              top: 6,
              right: 6,
              child: Icon(
                Icons.play_arrow,
                size: 18,
                color: Colors.white,
                shadows: [
                  Shadow(color: Colors.black45, blurRadius: 4),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: _kText,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: _kText),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
class _PillButton extends StatelessWidget {
  const _PillButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _kPillBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _kBorder),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: _kText,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
class _TabIcon extends StatelessWidget {
  const _TabIcon({required this.icon, this.isActive = false});
  final IconData icon;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isActive ? _kText : Colors.transparent,
              width: 1.5,
            ),
          ),
        ),
        child: Icon(
          icon,
          color: isActive ? _kText : _kSubText,
          size: 24,
        ),
      ),
    );
  }
}
