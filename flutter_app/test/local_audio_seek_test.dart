import 'package:flutter_test/flutter_test.dart';
import 'package:neorecall/src/sync/local_audio_seek.dart';

void main() {
  const first = Duration(seconds: 20);
  const last = Duration(seconds: 7);
  const parts = [first, last];

  test('seek before start lands on the first part at zero', () {
    expect(
      resolveLocalAudioSeek(parts, const Duration(seconds: -5)),
      (index: 0, position: Duration.zero),
    );
  });

  test('a seek inside the first part keeps its local offset', () {
    const target = Duration(seconds: 11);
    expect(resolveLocalAudioSeek(parts, target), (index: 0, position: target));
  });

  test('interior boundary selects the next part at zero', () {
    expect(
      resolveLocalAudioSeek(parts, first),
      (index: 1, position: Duration.zero),
    );
  });

  test('fast-forward clamps to the end of the last known part', () {
    expect(
      resolveLocalAudioSeek(parts, first + last),
      (index: 1, position: last),
    );
    expect(
      resolveLocalAudioSeek(parts, const Duration(seconds: 32)),
      (index: 1, position: last),
    );
  });

  test('the player handles offsets into a final part of unknown length', () {
    expect(
      resolveLocalAudioSeek([first, Duration.zero], const Duration(seconds: 25)),
      (index: 1, position: const Duration(seconds: 5)),
    );
  });

  test('an empty recording does not try to open any part', () {
    expect(resolveLocalAudioSeek(const [], Duration.zero), isNull);
  });
}
