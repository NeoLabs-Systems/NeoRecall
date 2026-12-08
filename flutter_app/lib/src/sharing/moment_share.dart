import '../api_client.dart';

/// One shared link as its owner sees it.
class MomentShareLink {
  const MomentShareLink({
    required this.id,
    required this.conversationId,
    required this.title,
    required this.path,
    this.url,
    this.code,
    this.expiresAt,
    this.revokedAt,
    this.locked = false,
    this.active = true,
    this.viewCount = 0,
  });

  factory MomentShareLink.fromJson(Map<String, dynamic> json) {
    DateTime? time(Object? v) =>
        v is String && v.isNotEmpty ? DateTime.tryParse(v) : null;
    final url = json['url'];
    return MomentShareLink(
      id: '${json['id'] ?? ''}',
      conversationId: '${json['conversationId'] ?? ''}',
      title: '${json['title'] ?? ''}',
      path: '${json['path'] ?? ''}',
      url: url is String && url.isNotEmpty ? url : null,
      code: json['code'] as String?,
      expiresAt: time(json['expiresAt']),
      revokedAt: time(json['revokedAt']),
      locked: json['locked'] == true,
      active: json['active'] == true,
      viewCount: (json['viewCount'] as num?)?.toInt() ?? 0,
    );
  }

  final String id;
  final String conversationId;
  final String title;
  final String path;

  /// The full address when the server knows its public address.
  final String? url;

  /// The code a visitor must type, for links that need one.
  final String? code;
  final DateTime? expiresAt;
  final DateTime? revokedAt;
  final bool locked;
  final bool active;
  final int viewCount;
}

/// A transcript line the owner can pick to share.
class ShareableLine {
  const ShareableLine({required this.id, required this.text, this.speaker});

  final String id;
  final String text;
  final String? speaker;
}

/// What a link is made from: one moment, or one memory that may span several.
class ShareTarget {
  const ShareTarget.moment(String id) : conversationId = id, memoryId = null;
  const ShareTarget.memory(String id) : memoryId = id, conversationId = null;

  final String? conversationId;
  final String? memoryId;

  String get _base => memoryId != null
      ? '/api/v1/memories/${Uri.encodeComponent(memoryId!)}'
      : '/api/v1/conversations/${Uri.encodeComponent(conversationId!)}';
}

/// The sharing endpoints.
class MomentShareApi {
  MomentShareApi(this.client);

  final NeoRecallApiClient client;

  String get baseUrl => client.baseUrl;

  Future<List<ShareableLine>> lines(ShareTarget target) async {
    if (target.memoryId != null) {
      final payload = await client.request(
        'GET',
        '${target._base}/shares/lines',
      );
      final items = payload is Map ? payload['items'] : null;
      if (items is! List) return const <ShareableLine>[];
      return <ShareableLine>[
        for (final item in items)
          if (item is Map && item['id'] is String)
            ShareableLine(
              id: item['id'] as String,
              text: '${item['text'] ?? ''}',
              speaker:
                  item['speaker'] is String &&
                      (item['speaker'] as String).isNotEmpty
                  ? item['speaker'] as String
                  : null,
            ),
      ];
    }
    final payload = await client.request('GET', '${target._base}/segments');
    final rows = payload is Map ? payload['segments'] : null;
    if (rows is! List) return const <ShareableLine>[];
    final out = <ShareableLine>[];
    for (final row in rows) {
      if (row is! Map) continue;
      final id = row['public_id'];
      final text = '${row['text'] ?? ''}'.trim();
      if (id is! String || id.isEmpty || text.isEmpty) continue;
      String? speaker;
      for (final key in const <String>['voiceprint_name', 'local_label']) {
        final v = row[key];
        if (v is String && v.trim().isNotEmpty) {
          speaker = v.trim();
          break;
        }
      }
      out.add(ShareableLine(id: id, text: text, speaker: speaker));
    }
    return out;
  }

  Future<List<MomentShareLink>> list(ShareTarget target) async {
    final payload = await client.request('GET', '${target._base}/shares');
    final items = payload is Map ? payload['items'] : null;
    if (items is! List) return const <MomentShareLink>[];
    return <MomentShareLink>[
      for (final item in items)
        if (item is Map)
          MomentShareLink.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  Future<MomentShareLink> create(
    ShareTarget target, {
    required bool includeSummary,
    required bool includeTasks,
    required List<String> segmentIds,
    required bool hideNames,
    required int expiresInHours,
    required bool requireCode,
  }) async {
    final payload = await client.request(
      'POST',
      '${target._base}/shares',
      body: <String, Object?>{
        'includeSummary': includeSummary,
        'includeTasks': includeTasks,
        'segmentIds': segmentIds,
        'hideNames': hideNames,
        'expiresInHours': expiresInHours,
        'requireCode': requireCode,
      },
    );
    return MomentShareLink.fromJson(
      Map<String, dynamic>.from(payload as Map<dynamic, dynamic>),
    );
  }

  Future<void> revoke(String id) async {
    await client.request('DELETE', '/api/v1/shares/${Uri.encodeComponent(id)}');
  }
}
