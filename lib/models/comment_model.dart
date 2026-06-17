class CommentModel {
  const CommentModel({
    required this.author,
    required this.message,
    required this.timeAgo,
  });

  final String author;
  final String message;
  final String timeAgo;
}
