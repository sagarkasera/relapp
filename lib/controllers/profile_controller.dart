import '../services/supabase_service.dart';

class ProfileController {
  final _client = SupabaseService.client;

  Future<Map<String, dynamic>?> loadProfile(String userId) async {
    return await _client.from('profiles').select().eq('id', userId).maybeSingle();
  }

  Future<void> followUser(String followerId, String followingId) async {
    await _client.from('follows').upsert({
      'follower_id': followerId,
      'following_id': followingId,
    });
  }

  Future<void> unfollowUser(String followerId, String followingId) async {
    await _client.from('follows').delete().match({
      'follower_id': followerId,
      'following_id': followingId,
    });
  }

  Future<bool> isFollowing(String followerId, String followingId) async {
    final rows = await _client
        .from('follows')
        .select('follower_id')
        .match({'follower_id': followerId, 'following_id': followingId});
    return rows.isNotEmpty;
  }
}
