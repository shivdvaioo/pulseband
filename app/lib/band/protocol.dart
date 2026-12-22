/// The bytes that the app and the band exchange. See docs/protocol.md.
library;

import 'dart:typed_data';

const protocolVersion = 1;

/// Heart rate, steps and time of one minute.
class Sample {
  const Sample({
    required this.seq,
    required this.time,
    required this.bpm,
    required this.steps,
  });

  static const byteLength = 11;

  final int seq;

  /// Null if the band did not know the time.
  final DateTime? time;

  /// Null if there was no reading.
  final int? bpm;
  final int steps;
}

/// What the band has in its memory.
class BandStatus {
  const BandStatus({
    required this.logId,
    required this.oldestSeq,
    required this.nextSeq,
    required this.knowsTime,
  });

  factory BandStatus.fromBytes(Uint8List bytes) {
    if (bytes.isEmpty) throw const FormatException('Empty band status');
    if (bytes[0] != protocolVersion) {
      throw FormatException('Unknown protocol version ${bytes[0]}');
    }
    if (bytes.length < _byteLength) {
      throw const FormatException('Band status is too short');
    }
    final data = ByteData.sublistView(bytes);
    return BandStatus(
      logId: data.getUint32(1, Endian.little),
      oldestSeq: data.getUint32(5, Endian.little),
      nextSeq: data.getUint32(9, Endian.little),
      knowsTime: data.getUint8(13) & 1 != 0,
    );
  }

  static const _byteLength = 14;

  final int logId;
  final int oldestSeq;
  final int nextSeq;
  final bool knowsTime;

  Uint8List toBytes() {
    final data = ByteData(_byteLength)
      ..setUint8(0, protocolVersion)
      ..setUint32(1, logId, Endian.little)
      ..setUint32(5, oldestSeq, Endian.little)
      ..setUint32(9, nextSeq, Endian.little)
      ..setUint8(13, knowsTime ? 1 : 0);
    return data.buffer.asUint8List();
  }
}

/// A request from the app to the band.
sealed class SyncCommand {
  const SyncCommand(this.seq);

  factory SyncCommand.fromBytes(Uint8List bytes) {
    if (bytes.length != 5) throw const FormatException('Bad sync command');
    final seq = ByteData.sublistView(bytes).getUint32(1, Endian.little);
    return switch (bytes[0]) {
      1 => SendFrom(seq),
      2 => StoredUpTo(seq),
      final code => throw FormatException('Unknown sync command $code'),
    };
  }

  final int seq;

  Uint8List toBytes() => _withSeq(switch (this) {
    SendFrom() => 1,
    StoredUpTo() => 2,
  }, seq);
}

/// Asks for every record from [seq] on.
class SendFrom extends SyncCommand {
  const SendFrom(super.seq);
}

/// Allows the band to forget every record before [seq].
class StoredUpTo extends SyncCommand {
  const StoredUpTo(super.seq);
}

/// An answer from the band.
sealed class SyncFrame {
  const SyncFrame();

  factory SyncFrame.fromBytes(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    return switch (bytes.firstOrNull) {
      1 when (bytes.length - 1) % Sample.byteLength == 0 => SampleFrame([
        for (var i = 1; i < bytes.length; i += Sample.byteLength)
          _readSample(data, i),
      ]),
      2 when bytes.length == 5 => EndFrame(data.getUint32(1, Endian.little)),
      _ => throw const FormatException('Bad sync data'),
    };
  }

  Uint8List toBytes();
}

/// Some of the records.
class SampleFrame extends SyncFrame {
  const SampleFrame(this.samples);

  final List<Sample> samples;

  @override
  Uint8List toBytes() {
    final data = ByteData(1 + samples.length * Sample.byteLength)
      ..setUint8(0, 1);
    for (final (i, sample) in samples.indexed) {
      final seconds = (sample.time?.millisecondsSinceEpoch ?? 0) ~/ 1000;
      final offset = 1 + i * Sample.byteLength;
      data
        ..setUint32(offset, sample.seq, Endian.little)
        ..setUint32(offset + 4, seconds, Endian.little)
        ..setUint8(offset + 8, sample.bpm ?? 0)
        ..setUint16(offset + 9, sample.steps, Endian.little);
    }
    return data.buffer.asUint8List();
  }
}

/// Every record before [nextSeq] was sent.
class EndFrame extends SyncFrame {
  const EndFrame(this.nextSeq);

  final int nextSeq;

  @override
  Uint8List toBytes() => _withSeq(2, nextSeq);
}

/// Reads the standard Heart Rate Measurement (0x2A37). Null means no reading.
int? parseHeartRate(Uint8List bytes) {
  if (bytes.isEmpty) throw const FormatException('Empty heart rate');
  // Bit 0 tells whether the value has one byte or two.
  final isWide = bytes[0] & 1 != 0;
  if (bytes.length < (isWide ? 3 : 2)) {
    throw const FormatException('Heart rate is too short');
  }
  final bpm = isWide
      ? ByteData.sublistView(bytes).getUint16(1, Endian.little)
      : bytes[1];
  return bpm == 0 ? null : bpm;
}

Sample _readSample(ByteData data, int offset) {
  final seconds = data.getUint32(offset + 4, Endian.little);
  final bpm = data.getUint8(offset + 8);
  return Sample(
    seq: data.getUint32(offset, Endian.little),
    time: seconds == 0
        ? null
        : DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true),
    bpm: bpm == 0 ? null : bpm,
    steps: data.getUint16(offset + 9, Endian.little),
  );
}

Uint8List _withSeq(int code, int seq) =>
    (ByteData(5)
          ..setUint8(0, code)
          ..setUint32(1, seq, Endian.little))
        .buffer
        .asUint8List();
