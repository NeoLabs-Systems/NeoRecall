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

/// The sharing endpoints.
class MomentShareApi {
  MomentShareApi(this.client);

  final NeoRecallApiClient client;

  String get baseUrl => client.baseUrl;

  Future<List<ShareableLine>> lines(String conversationId) async {
    final payload = await client.request(
      'GET',
      '/api/v1/conversations/${Uri.encodeComponent(conversationId)}/segments',
    );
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

  Future<List<MomentShareLink>> list(String conversationId) async {
    final payload = await client.request(
      'GET',
      '/api/v1/conversations/${Uri.encodeComponent(conversationId)}/shares',
    );
    final items = payload is Map ? payload['items'] : null;
    if (items is! List) return const <MomentShareLink>[];
    return <MomentShareLink>[
      for (final item in items)
        if (item is Map)
          MomentShareLink.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  Future<MomentShareLink> create(
    String conversationId, {
    required bool includeSummary,
    required bool includeTasks,
    required List<String> segmentIds,
    required bool hideNames,
    required int expiresInHours,
    required bool requireCode,
  }) async {
    final payload = await client.request(
      'POST',
      '/api/v1/conversations/${Uri.encodeComponent(conversationId)}/shares',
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
