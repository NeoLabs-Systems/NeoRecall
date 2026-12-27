import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

/// Published firmware release metadata from `dongle-firmware-latest/manifest.json`.
class DongleFirmwareRelease {
  const DongleFirmwareRelease({
    required this.version,
    required this.sha256Hex,
    required this.url,
  });

  final String version;
  final String sha256Hex;
  final Uri url;

  static DongleFirmwareRelease? tryParse(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, Object?>) return null;
      final version = decoded['version'];
      final sha = decoded['sha256'];
      final urlStr = decoded['url'];
      if (version is! String || version.trim().isEmpty) return null;
      if (sha is! String || sha.trim().length != 64) return null;
      if (urlStr is! String) return null;
      final uri = Uri.tryParse(urlStr.trim());
      if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
      return DongleFirmwareRelease(
        version: version.trim(),
        sha256Hex: sha.trim().toLowerCase(),
        url: uri,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Fetches and SHA-256-verifies NeoRecall Dongle firmware releases before
/// handing the binary to [DongleControlController.installFirmware].
class DongleFirmwareUpdater {
  DongleFirmwareUpdater({this._client, Uri? manifestUri})
    : manifestUri = manifestUri ?? defaultManifestUri;

  static final Uri defaultManifestUri = Uri.parse(
    'https://github.com/NeoLabs-Systems/NeoRecall/releases/download/'
    'dongle-firmware-latest/manifest.json',
  );

  final http.Client? _client;
  final Uri manifestUri;

  Future<DongleFirmwareRelease> fetchLatest() async {
    final ownClient = _client == null;
    final client = _client ?? http.Client();
    try {
      final res = await client
          .get(manifestUri)
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) {
        throw StateError('HTTP ${res.statusCode}');
      }
      final parsed = DongleFirmwareRelease.tryParse(res.body);
      if (parsed == null) {
        throw const FormatException('Invalid firmware manifest.');
      }
      return parsed;
    } finally {
      if (ownClient) client.close();
    }
  }

  Future<Uint8List> downloadAndVerify(DongleFirmwareRelease release) async {
    final ownClient = _client == null;
    final client = _client ?? http.Client();
    try {
      final res = await client
          .get(release.url)
          .timeout(const Duration(seconds: 45));
      if (res.statusCode != 200) {
        throw StateError('HTTP ${res.statusCode}');
      }
      final bytes = res.bodyBytes;
      final actualSha = sha256.convert(bytes).toString().toLowerCase();
      if (actualSha != release.sha256Hex) {
        throw const FormatException('Downloaded firmware checksum mismatch.');
      }
      return bytes;
    } finally {
      if (ownClient) client.close();
    }
  }
}
