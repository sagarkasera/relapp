import 'package:flutter/material.dart';

import '../controllers/video_controller.dart'; // ✅ correct controller
import '../services/supabase_service.dart';
import '../utils/text_helpers.dart';

class CommentSheet extends StatefulWidget {
  const CommentSheet({
    super.key,
    required this.videoId,
    required this.title,
    required this.authorHandle,
  });

  final String videoId;
  final String title;
  final String authorHandle;

  static Future<void> open(
    BuildContext context, {
    required String videoId,
    required String title,
    required String authorHandle,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => CommentSheet(
        videoId: videoId,
        title: title,
        authorHandle: authorHandle,
      ),
    );
  }

  @override
  State<CommentSheet> createState() => _CommentSheetState();
}

class _CommentSheetState extends State<CommentSheet> {
  // ✅ FIX: was "ReelFeedController" (non-existent) → now VideoController
  late final VideoController _controller;
  final _textController = TextEditingController();
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    // ✅ Safe to instantiate here — MediaKit is already initialised by main()
    _controller = VideoController();
  }

  @override
  void dispose() {
    _controller.dispose();
    _textController.dispose();
    super.dispose();
  }

  Future<void> _sendComment() async {
    final user = SupabaseService.client.auth.currentUser;
    final text = _textController.text.trim();
    if (user == null || text.isEmpty || _sending) return;

    setState(() => _sending = true);
    try {
      await _controller.addComment(
        videoId: widget.videoId,
        userId: user.id,
        text: text,
      );
      _textController.clear();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 18,
        right: 18,
        bottom: MediaQuery.of(context).viewInsets.bottom + 18,
        top: 0,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 6),
          Text(
            widget.title,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            widget.authorHandle,
            style:
                TextStyle(color: Colors.white.withValues(alpha: .7)),
          ),
          const SizedBox(height: 14),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 320),
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _controller.commentsStream(widget.videoId),
              builder: (context, snapshot) {
                final comments = snapshot.data ?? const [];

                if (comments.isEmpty) {
                  return const Center(
                    child:
                        Text('No comments yet. Start the conversation.'),
                  );
                }

                return ListView.separated(
                  shrinkWrap: true,
                  itemCount: comments.length,
                  separatorBuilder: (_, __) =>
                      const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final comment = comments[index];
                    final author =
                        (comment['user_id'] ?? 'User').toString();
                    final text = (comment['text'] ?? '').toString();
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        child: Text(initial(author)),
                      ),
                      title: Text(author),
                      subtitle: Text(text),
                    );
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _textController,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _sendComment(),
            decoration: InputDecoration(
              hintText: 'Add a comment',
              suffixIcon: IconButton(
                onPressed: _sending ? null : _sendComment,
                icon: _sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send),
              ),
            ),
          ),
        ],
      ),
    );
  }
}