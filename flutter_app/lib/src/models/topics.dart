/// Tags as shown: trimmed, without empty ones and without repeats of an
/// earlier tag. Two tags are the same when their letters and digits match,
/// ignoring case, so "Neo Cloud", "NeoCloud" and "neo-cloud" show once, with
/// the first spelling.
List<String> uniqueTopics(Iterable<Object?> topics) {
  final seen = <String>{};
  final out = <String>[];
  for (final raw in topics) {
    final topic = (raw?.toString() ?? '').trim();
    final key = topic.toLowerCase().replaceAll(
      RegExp(r'[^\p{L}\p{N}]', unicode: true),
      '',
    );
    if (key.isEmpty || !seen.add(key)) continue;
    out.add(topic);
  }
  return out;
}
