import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:crypto/crypto.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart' show NeoDownload;

import 'diagnostics/client_diagnostic_log.dart';
import 'devices/plaud/plaud_session.dart';
import 'models/chunk.dart';
import 'sync/upload_compression.dart';
import 'models/recording.dart';
import 'models/recording_context.dart';
import '../l10n/gen/app_l10n.dart';
import 'l10n/app_language.dart';

class ApiException implements Exception {
  const ApiException(this.status, this.code, this.message, [this.details]);
  final int status;
  final String code;
  final String message;
  final dynamic details;
  @override
  String toString() => message;
}

/// A request that ran out of time, said in the reader's terms.
///
/// Dart reports a lapsed deadline as "Future not completed", which is true of
/// the code and meaningless to the person waiting. Every screen shows what the
/// client throws, so the translation belongs here rather than in each caller.
ApiException _requestTimedOut() =>
    ApiException(0, 'REQUEST_TIMEOUT', _strings().apiRequestTimeout);

ApiException _serverUnreachable() =>
    ApiException(0, 'SERVER_UNREACHABLE', _strings().apiServerUnreachable);

/// The translations for the language the app is currently in.
///
/// The client has no BuildContext and is constructed long before the first
/// frame, so it reads the shared language the controller keeps current.
AppL10n _strings() => appStrings;

class NeoRecallApiClient {
  NeoRecallApiClient({
    required String baseUrl,
    this.token,
    http.Client? client,
    this.requestTimeout = const Duration(seconds: 30),
    this.uploadTimeout = const Duration(minutes: 2),
  }) : baseUrl = baseUrl.replaceFirst(RegExp(r'/$'), ''),
       _client = client ?? http.Client();
  String baseUrl;
  String? token;
  final http.Client _client;
  final Duration requestTimeout;
  final Duration uploadTimeout;
  bool supportsGzipAudioUpload = false;
  // Older servers predate an advertised receipt-query limit. A conservative
  // fallback keeps those deployments compatible without coupling the upload
  // pump to an HTTP route's validation details.
  static const int _legacyChunkReceiptBatch = 100;
  int maxChunkReceiptBatch = _legacyChunkReceiptBatch;
  int? maxMemoryMergeItems;
  int? maxContextFileBytes;
  int? maxContextNoteCharacters;
  bool plaudEmbedded = false;

  /// Compression is opt-in only after the authenticated server explicitly
  /// advertises support. This keeps queued audio compatible with older backend
  /// deployments that hash the multipart payload before restoring gzip.
  Future<void> discoverServerCapabilities() async {
    supportsGzipAudioUpload = false;
    maxChunkReceiptBatch = _legacyChunkReceiptBatch;
    maxMemoryMergeItems = null;
    maxContextFileBytes = null;
    maxContextNoteCharacters = null;
    plaudEmbedded = false;
    if (token == null) return;
    try {
      final meta = await request('GET', '/api/v1/meta');
      final capabilities = meta is Map ? meta['capabilities'] : null;
      final limits = meta is Map ? meta['limits'] : null;
      supportsGzipAudioUpload =
          capabilities is Map && capabilities['gzipAudioUpload'] == true;
      final advertisedBatch = limits is Map
          ? (limits['chunkReceiptBatch'] as num?)?.toInt()
          : null;
      if (advertisedBatch != null && advertisedBatch > 0) {
        maxChunkReceiptBatch = advertisedBatch;
      }
      final advertisedMemoryMergeMax = limits is Map
          ? (limits['memoryMergeMaxItems'] as num?)?.toInt()
          : null;
      if (advertisedMemoryMergeMax != null && advertisedMemoryMergeMax >= 2) {
        maxMemoryMergeItems = advertisedMemoryMergeMax;
      }
      maxContextFileBytes = limits is Map
          ? (limits['contextMaxFileBytes'] as num?)?.toInt()
          : null;
      maxContextNoteCharacters = limits is Map
          ? (limits['contextNoteMaxCharacters'] as num?)?.toInt()
          : null;
      plaudEmbedded =
          capabilities is Map && capabilities['plaudEmbedded'] == true;
    } catch (_) {
      // Identity uploads are universally compatible and remain the safe
      // fallback while the server is offline or predates capability discovery.
    }
  }

  Map<String, String> get _headers => <String, String>{
    'Accept': 'application/json',
    // Lets the server's anonymous API usage counts tell its own apps apart
    // from scripts; it carries no identifier.
    'X-NeoLabs-Client': kIsWeb ? 'web' : 'native',
    if (token != null) 'Authorization': 'Bearer $token',
  };

  Uri _resolve(String path) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    if (baseUrl.isEmpty) return Uri.parse(normalizedPath);
    return Uri.parse('$baseUrl$normalizedPath');
  }

  Future<Uint8List> speakerPreview(String speakerId) async {
    final path = '/api/v1/speakers/$speakerId/preview';
    final response = await _waitForResponse(
      _client.get(
        _resolve(path),
        headers: <String, String>{..._headers, 'Accept': 'audio/wav'},
      ),
      method: 'GET',
      path: path,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _decode(response);
    }
    return response.bodyBytes;
  }

  Future<PlaudEmbeddedSession?> fetchPlaudSession() async {
    try {
      final payload = await request('POST', '/api/v1/devices/plaud/session');
      if (payload is! Map) return null;
      final token = payload['accessToken'] as String?;
      final domain = payload['customDomain'] as String?;
      final userId = payload['userId'] as String?;
      final expiresIn = (payload['expiresIn'] as num?)?.toInt() ?? 0;
      if (token == null || domain == null || userId == null) return null;
      final skew = expiresIn > 120 ? 60 : 0;
      return PlaudEmbeddedSession(
        accessToken: token,
        customDomain: domain,
        userId: userId,
        expiresAt: DateTime.now().add(Duration(seconds: expiresIn - skew)),
      );
    } on ApiException catch (error) {
      if (error.status == 404) return null;
      rethrow;
    }
  }

  /// [timeout] replaces [requestTimeout] for a call known to take longer.
  Future<dynamic> request(
    String method,
    String path, {
    Object? body,
    Duration? timeout,
  }) async {
    final uri = _resolve(path);
    final headers = <String, String>{
      ..._headers,
      if (body != null) 'Content-Type': 'application/json',
    };
    late Future<http.Response> responseFuture;
    final encoded = body == null ? null : jsonEncode(body);
    switch (method) {
      case 'GET':
        responseFuture = _client.get(uri, headers: headers);
      case 'POST':
        responseFuture = _client.post(uri, headers: headers, body: encoded);
      case 'PUT':
        responseFuture = _client.put(uri, headers: headers, body: encoded);
      case 'PATCH':
        responseFuture = _client.patch(uri, headers: headers, body: encoded);
      case 'DELETE':
        responseFuture = _client.delete(uri, headers: headers, body: encoded);
      default:
        throw ArgumentError.value(method, 'method');
    }
    final response = await _waitForResponse(
      responseFuture,
      method: method,
      path: path,
      timeout: timeout,
    );
    if (response.statusCode >= 400) {
      ClientDiagnosticLog.instance.record(
        'network',
        'request_rejected',
        level: 'warning',
        details: <String, Object?>{
          'method': method,
          'path': _diagnosticPath(path),
          'status': response.statusCode,
        },
      );
    }
    return _decode(response);
  }

  Future<Map<String, dynamic>> fetchAccountUsage() async {
    return Map<String, dynamic>.from(
      await request('GET', '/api/v1/auth/account/usage') as Map,
    );
  }

  /// A file the server answers with, such as the account export. [body] is
  /// sent as JSON.
  Future<NeoDownload> download(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final request = http.Request(method, _resolve(path))
      ..headers.addAll(<String, String>{
        ..._headers,
        'Accept': '*/*',
        if (body != null) 'Content-Type': 'application/json',
      });
    if (body != null) request.body = jsonEncode(body);
    final response = await _waitForResponse(
      _client.send(request).then(http.Response.fromStream),
      method: method,
      path: path,
      timeout: uploadTimeout,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _decode(response);
    }
    return NeoDownload(
      bytes: response.bodyBytes,
      filename: NeoDownload.filenameFrom(
        response.headers['content-disposition'],
        'neorecall-export',
      ),
      mimeType: response.headers['content-type'] ?? 'application/octet-stream',
    );
  }

  Future<http.Response> _waitForResponse(
    Future<http.Response> responseFuture, {
    required String method,
    required String path,
    Duration? timeout,
  }) async {
    try {
      return await responseFuture.timeout(timeout ?? requestTimeout);
    } catch (error) {
      ClientDiagnosticLog.instance.record(
        'network',
        'request_failed',
        level: 'error',
        details: <String, Object?>{
          'method': method,
          'path': _diagnosticPath(path),
          'error': error.toString(),
        },
      );
      if (error is TimeoutException) throw _requestTimedOut();
      throw _serverUnreachable();
    }
  }

  String _diagnosticPath(String path) => path.replaceAll(
    RegExp(
      r'[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}',
      caseSensitive: false,
    ),
    ':id',
  );

  dynamic _decode(http.Response response) {
    dynamic payload;
    if (response.body.isNotEmpty) {
      try {
        payload = jsonDecode(response.body);
      } on FormatException {
        if (response.statusCode >= 200 && response.statusCode < 300) {
          throw ApiException(
            response.statusCode,
            'INVALID_SERVER_RESPONSE',
            _strings().apiInvalidResponse(response.statusCode),
          );
        }
      }
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final errorValue = payload is Map ? payload['error'] : null;
      final error = errorValue is Map ? errorValue : null;
      final fallback = response.statusCode >= 500
          ? _strings().apiServerUnavailable(response.statusCode)
          : _strings().apiRequestRejected(response.statusCode);
      throw ApiException(
        response.statusCode,
        error?['code'] as String? ?? 'HTTP_ERROR',
        error?['message'] as String? ?? fallback,
        error?['details'],
      );
    }
    return payload;
  }

  Future<Map<String, dynamic>> uploadChunk(
    AudioChunk chunk,
    Uint8List bytes,
  ) async {
    final upload = await prepareAudioUpload(
      bytes,
      allowCompression: supportsGzipAudioUpload,
    );
    final request = http.MultipartRequest(
      'PUT',
      _resolve(
        '/api/v1/ingest/sessions/${chunk.sessionId}/sources/${chunk.sourceId}/chunks/${chunk.sequence}',
      ),
    );
    request.headers.addAll(<String, String>{
      ..._headers,
      'Idempotency-Key': chunk.id,
      'X-Chunk-Sha256': chunk.sha256,
      'X-Chunk-Duration-Ms': '${chunk.durationMs}',
      'X-Chunk-Overlap-Ms': '${chunk.overlapMs}',
      'X-Channel-Layout': chunk.channelLayout,
      'X-Monotonic-Offset-Ms': '${chunk.monotonicOffsetMs}',
      'X-Device-Started-At': chunk.startedAt.toUtc().toIso8601String(),
      'X-Audio-Container': chunk.container,
      'X-Audio-Codec': chunk.codec,
      if (upload.contentEncoding != null)
        'X-Audio-Content-Encoding': upload.contentEncoding!,
      if (chunk.isFinal) 'X-Final-Chunk': 'true',
    });
    request.files.add(
      http.MultipartFile.fromBytes(
        'audio',
        upload.bytes,
        filename: '${chunk.id}.${chunk.container}',
      ),
    );
    late http.Response response;
    try {
      final streamed = await _client.send(request).timeout(uploadTimeout);
      response = await http.Response.fromStream(
        streamed,
      ).timeout(uploadTimeout);
    } catch (error) {
      ClientDiagnosticLog.instance.record(
        'network',
        'audio_upload_failed',
        level: 'warning',
        details: <String, Object?>{
          'path': _diagnosticPath(request.url.path),
          'errorType': error.runtimeType.toString(),
        },
      );
      throw ApiException(
        0,
        'UPLOAD_CONNECTION_INTERRUPTED',
        _strings().apiUploadInterrupted,
      );
    }
    try {
      return Map<String, dynamic>.from(_decode(response) as Map);
    } on ApiException catch (error) {
      if (error.code == 'HASH_MISMATCH' && upload.contentEncoding == 'gzip') {
        // A mixed-version deployment may advertise gzip at one node while an
        // older ingest node still verifies the compressed multipart bytes.
        // The local preflight already verified the original bytes, so retrying
        // this idempotent PUT once with identity encoding is safe.
        supportsGzipAudioUpload = false;
        return uploadChunk(chunk, bytes);
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> uploadRecordingContext(
    RecordingContextItem item,
    Uint8List? bytes,
  ) => _uploadContext(
    '/api/v1/ingest/sessions/${item.sessionId}/context/${item.id}',
    item,
    bytes,
  );

  Future<Map<String, dynamic>> uploadMemoryContext({
    required String memoryId,
    required RecordingContextItem item,
    Uint8List? bytes,
  }) => _uploadContext(
    '/api/v1/memories/$memoryId/context/${item.id}',
    item,
    bytes,
  );

  Future<Map<String, dynamic>> _uploadContext(
    String path,
    RecordingContextItem item,
    Uint8List? bytes,
  ) async {
    final request = http.MultipartRequest('PUT', _resolve(path));
    request.headers.addAll(_headers);
    request.fields.addAll(<String, String>{
      'kind': item.kind.name,
      if (item.noteText != null) 'noteText': item.noteText!,
      if (item.contentType != null) 'contentType': item.contentType!,
      if (path.contains('/ingest/'))
        'capturedOffsetMs': '${item.capturedOffsetMs}',
    });
    if (bytes != null) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: item.originalName ?? item.id,
        ),
      );
    }
    try {
      final streamed = await _client.send(request).timeout(uploadTimeout);
      final response = await http.Response.fromStream(
        streamed,
      ).timeout(uploadTimeout);
      return Map<String, dynamic>.from(_decode(response) as Map);
    } catch (error) {
      if (error is ApiException) rethrow;
      throw ApiException(
        0,
        'CONTEXT_UPLOAD_INTERRUPTED',
        _strings().apiContextUploadInterrupted,
      );
    }
  }

  Future<List<Map<String, dynamic>>> chunkStatuses(List<String> ids) async {
    final receipts = <Map<String, dynamic>>[];
    for (var offset = 0; offset < ids.length; offset += maxChunkReceiptBatch) {
      final end = (offset + maxChunkReceiptBatch).clamp(0, ids.length);
      final payload =
          await request(
                'POST',
                '/api/v1/ingest/chunks/status',
                body: <String, dynamic>{'chunkIds': ids.sublist(offset, end)},
              )
              as Map;
      receipts.addAll(
        (payload['receipts'] as List).cast<Map>().map(
          Map<String, dynamic>.from,
        ),
      );
    }
    return receipts;
  }

  Future<void> releaseChunks(List<String> ids) async {
    for (var offset = 0; offset < ids.length; offset += maxChunkReceiptBatch) {
      final end = (offset + maxChunkReceiptBatch).clamp(0, ids.length);
      await request(
        'POST',
        '/api/v1/ingest/chunks/released',
        body: <String, dynamic>{'chunkIds': ids.sublist(offset, end)},
      );
    }
  }

  Future<void> measureDeviceClock(String deviceId) async {
    final clientSentAt = DateTime.now().toUtc();
    final first =
        await request(
              'POST',
              '/api/v1/devices/$deviceId/heartbeat',
              body: <String, dynamic>{
                'clientSentAt': clientSentAt.toIso8601String(),
              },
            )
            as Map;
    final clientReceivedAt = DateTime.now().toUtc();
    final serverReceivedAt = DateTime.parse(
      first['serverReceivedAt'] as String,
    );
    final serverSentAt = DateTime.parse(first['serverSentAt'] as String);
    final networkMs =
        clientReceivedAt.difference(clientSentAt).inMicroseconds -
        serverSentAt.difference(serverReceivedAt).inMicroseconds;
    final serverMinusClientMicroseconds =
        (serverReceivedAt.difference(clientSentAt).inMicroseconds +
            serverSentAt.difference(clientReceivedAt).inMicroseconds) /
        2;
    // The server corrects device timestamps by subtracting this value, so
    // persist client-minus-server rather than the conventional NTP theta.
    final clientMinusServerMs = -serverMinusClientMicroseconds / 1000;
    await request(
      'POST',
      '/api/v1/devices/$deviceId/heartbeat',
      body: <String, dynamic>{
        'clientSentAt': clientReceivedAt.toIso8601String(),
        'clockOffsetMs': clientMinusServerMs,
        'clockRttMs': (networkMs / 1000).clamp(0, double.infinity),
      },
    );
  }

  /// Device kind this client reports for [platform].
  static String deviceKindFor(String platform) => platform == 'web'
      ? 'browser'
      : (platform == 'android' || platform == 'ios')
      ? 'mobile'
      : 'desktop';

  /// Registers this client as a device and returns the id the server holds.
  ///
  /// Registration is keyed on the client UUID and is therefore idempotent, so it
  /// is safe to call before any request that needs the device to exist — an
  /// import that wants its audio attributed to this device, for instance.
  Future<String> registerDevice({
    required String id,
    required String clientUuid,
    required String name,
    required String platform,
    Map<String, dynamic> capabilities = const <String, dynamic>{},
  }) async {
    final device =
        await request(
              'POST',
              '/api/v1/devices',
              body: <String, dynamic>{
                'id': id,
                'clientUuid': clientUuid,
                'name': name,
                'platform': platform,
                'kind': deviceKindFor(platform),
                'capabilities': capabilities,
              },
            )
            as Map;
    return device['id'] as String;
  }

  Future<void> syncSession(LocalRecordingDeclaration session) async {
    await registerDevice(
      id: session.deviceId,
      clientUuid: session.deviceClientUuid,
      name: session.deviceName,
      platform: session.platform,
      capabilities: <String, dynamic>{
        'microphone': session.sourceKind != 'system',
        'systemAudio': <String>{
          'system',
          'combined',
        }.contains(session.sourceKind),
      },
    );
    try {
      await measureDeviceClock(session.deviceId);
    } catch (_) {
      // Clock telemetry must never block durable audio synchronization.
    }
    await request(
      'POST',
      '/api/v1/ingest/sessions',
      body: <String, dynamic>{
        'id': session.id,
        'deviceId': session.deviceId,
        'clientUuid': session.id,
        'startedAt': session.startedAt.toUtc().toIso8601String(),
        'timezone': session.timezone,
        'consentAttestedAt': session.consentAttestedAt
            .toUtc()
            .toIso8601String(),
        'sources': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': session.sourceId,
            'clientUuid': session.sourceId,
            'kind': session.sourceKind,
            'channelLayout': session.channelLayout,
            'sampleRate': session.sampleRate,
            'sampleFormat': 'pcm_s16le',
            'metadata': <String, dynamic>{
              'actualSampleRate': session.sampleRate,
              'platform': session.platform,
            },
          },
        ],
      },
    );
    if (session.endedAt != null && session.finalSequence != null) {
      await request(
        'PATCH',
        '/api/v1/ingest/sessions/${session.id}',
        body: <String, dynamic>{
          'endedAt': session.endedAt!.toUtc().toIso8601String(),
          'status': session.interrupted ? 'interrupted' : 'ended',
          'sources': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': session.sourceId,
              'finalSequence': session.finalSequence,
            },
          ],
        },
      );
    }
  }

  Future<void> importAudio({
    required String importId,
    required Uint8List bytes,
    required String filename,
    required String contentType,
    DateTime? captureTime,
    String? deviceId,
  }) async {
    final digest = sha256.convert(bytes).toString();
    final declared =
        await request(
              'POST',
              '/api/v1/imports',
              body: <String, dynamic>{
                'id': importId,
                'originalName': filename,
                'contentType': contentType,
                'totalSize': bytes.length,
                'sha256': digest,
                if (captureTime != null)
                  'captureTime': captureTime.toUtc().toIso8601String(),
                // Naming the device is what lets the server recognise
                // consecutive sync sweeps as one recording instead of one
                // conversation each.
                'deviceId': ?deviceId,
                'timezone': 'UTC',
              },
            )
            as Map;
    final id = declared['id'] as String;
    final partSize = declared['part_size'] as int;
    final missingParts = (declared['missingParts'] as List)
        .cast<num>()
        .map((part) => part.toInt())
        .toList();
    for (final part in missingParts) {
      final offset = part * partSize;
      final endExclusive = (offset + partSize).clamp(0, bytes.length);
      final content = Uint8List.sublistView(bytes, offset, endExclusive);
      final partRequest = http.MultipartRequest(
        'PUT',
        _resolve('/api/v1/imports/$id/parts/$part'),
      );
      partRequest.headers.addAll(<String, String>{
        ..._headers,
        'Content-Range': 'bytes $offset-${endExclusive - 1}/${bytes.length}',
        'X-Part-Sha256': sha256.convert(content).toString(),
      });
      partRequest.files.add(
        http.MultipartFile.fromBytes(
          'part',
          content,
          filename: '$filename.part-$part',
        ),
      );
      late http.Response partResponse;
      try {
        partResponse = await http.Response.fromStream(
          await _client.send(partRequest).timeout(uploadTimeout),
        ).timeout(uploadTimeout);
      } on TimeoutException {
        throw ApiException(
          0,
          'UPLOAD_CONNECTION_INTERRUPTED',
          _strings().apiImportInterrupted,
        );
      }
      _decode(partResponse);
    }
    await request('POST', '/api/v1/imports/$id/complete');
  }
}
