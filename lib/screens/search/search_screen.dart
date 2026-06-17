import 'package:flutter/material.dart';

import '../../services/supabase_service.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  static const routeName = '/search';

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final client = SupabaseService.client;

    return Scaffold(
      appBar: AppBar(title: const Text('Search')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: client
            .from('videos')
            .select('id,caption,video_url,music,hashtags,creator_name,creator_handle,creator_avatar_url')
            .order('created_at'),
        builder: (context, snapshot) {
          final rows = snapshot.data ?? const [];
          final filtered = rows.where((row) {
            final haystack = [
              row['caption'],
              row['music'],
              row['hashtags'],
              row['creator_name'],
              row['creator_handle'],
            ].join(' ').toLowerCase();
            return haystack.contains(query.toLowerCase());
          }).toList();

          return ListView(
            padding: const EdgeInsets.all(18),
            children: [
              SearchBar(
                hintText: 'Search videos, users, hashtags',
                leading: const Icon(Icons.search),
                onChanged: (value) => setState(() => query = value),
              ),
              const SizedBox(height: 16),
              const Text('Videos', style: TextStyle(fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              ...filtered.map<Widget>((row) {
                return Card(
                  child: ListTile(
                    title: Text((row['caption'] ?? '').toString()),
                    subtitle: Text('${(row['creator_handle'] ?? '@creator').toString()} - ${(row['music'] ?? '').toString()}'),
                    trailing: const Icon(Icons.chevron_right),
                  ),
                );
              }),
            ],
          );
        },
      ),
    );
  }
}
