import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:neorecall/src/capture/capture_pipeline.dart';
import 'package:neorecall/src/capture/capture_source_base.dart';

class _SinglePcmSource extends CaptureSourceBase {
  _SinglePcmSource({required this.permitted}) : super(broadcastPcm: false);

  final bool permitted;
  bool stopped = false;

  @override
  String get id => 'synthetic';

  @override
  String get kind => 'microphone';

  @override
  Future<bool> ensurePermission() async => permitted;

  @override
  Future<void> start({required int sampleRate, required int channels}) async {
    active = true;
    emitPcm(Uint8List.fromList([1, 0]));
  }

  @override
  Future<void> stop() async {
    stopped = true;
    active = false;
  }
}

void main() {
  test(
    'a refused single-listener source can be disposed before subscribing',
    () async {
      final source = _SinglePcmSource(permitted: false);
      final pipeline = CapturePipeline(
        sources: [source],
        chunkMs: 100,
        overlapMs: 0,
      );

      await expectLater(pipeline.start(), throwsA(isA<StateError>()));
      await pipeline.dispose().timeout(const Duration(seconds: 1));
      expect(source.stopped, isTrue);
    },
  );

  test('a subscribed source drains startup PCM and delivers done', () async {
    final source = _SinglePcmSource(permitted: true);
    await source.start(sampleRate: 16000, channels: 1);
    final frames = source.pcm16Stream.toList();

    await source.dispose().timeout(const Duration(seconds: 1));
    final drained = await frames;
    expect(drained, hasLength(1));
    expect(drained.single, orderedEquals([1, 0]));
  });
}
