import 'package:flutter_test/flutter_test.dart';
import 'package:neorecall/src/models/topics.dart';

void main() {
  test('repeated tags show once, with the first spelling', () {
    expect(
      uniqueTopics(<Object?>[
        'NeoCloud',
        ' Neo Cloud ',
        'neo-cloud',
        'Off White',
        'Off-White',
        '',
        null,
        'Begrüßung',
        'begrüßung',
        'S3',
      ]),
      <String>['NeoCloud', 'Off White', 'Begrüßung', 'S3'],
    );
  });
}
