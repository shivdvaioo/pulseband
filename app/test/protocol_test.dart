import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulseband/band/protocol.dart';

void main() {
  Uint8List bytes(List<int> values) => Uint8List.fromList(values);

  test('a record has the documented bytes', () {
    final sample = Sample(
      seq: 0x01020304,
      time: DateTime.fromMillisecondsSinceEpoch(0x05060708 * 1000, isUtc: true),
      bpm: 72,
      steps: 0x0A0B,
    );
    final frame = SampleFrame([sample]).toBytes();
    expect(frame, [1, 4, 3, 2, 1, 8, 7, 6, 5, 72, 0x0B, 0x0A]);

    final read = (SyncFrame.fromBytes(frame) as SampleFrame).samples.single;
    expect(read.seq, sample.seq);
    expect(read.time, sample.time);
    expect(read.bpm, 72);
    expect(read.steps, 0x0A0B);
  });

  test('zero means no time and no reading', () {
    final frame = SyncFrame.fromBytes(bytes([1, ...List.filled(11, 0)]));
    final sample = (frame as SampleFrame).samples.single;
    expect(sample.time, isNull);
    expect(sample.bpm, isNull);
  });

  test('commands and status survive a round trip', () {
    final command = SyncCommand.fromBytes(const SendFrom(4000000000).toBytes());
    expect(command, isA<SendFrom>());
    expect(command.seq, 4000000000);

    final status = BandStatus.fromBytes(
      const BandStatus(
        logId: 0xFFFFFFFF,
        oldestSeq: 5,
        nextSeq: 9,
        knowsTime: true,
      ).toBytes(),
    );
    expect(status.logId, 0xFFFFFFFF);
    expect(status.oldestSeq, 5);
    expect(status.nextSeq, 9);
    expect(status.knowsTime, isTrue);
  });

  test('heart rate may have one byte or two', () {
    expect(parseHeartRate(bytes([0, 72])), 72);
    expect(parseHeartRate(bytes([1, 0x2C, 0x01])), 300);
    expect(parseHeartRate(bytes([0, 0])), isNull);
  });

  test('damaged data is refused', () {
    final broken = <void Function()>[
      () => SyncFrame.fromBytes(bytes([])),
      () => SyncFrame.fromBytes(bytes([1, 2, 3])),
      () => SyncFrame.fromBytes(bytes([9])),
      () => SyncCommand.fromBytes(bytes([1])),
      () => BandStatus.fromBytes(bytes([1, 0])),
      () => BandStatus.fromBytes(bytes([2, ...List.filled(13, 0)])),
      () => parseHeartRate(bytes([1, 72])),
    ];
    for (final parse in broken) {
      expect(parse, throwsFormatException);
    }
  });
}
