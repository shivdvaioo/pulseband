import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'band.dart';
import 'protocol.dart';

/// Behaves like a band that was worn for some hours without the phone.
class SimulatedBand implements Band {
  SimulatedBand({
    int minutes = 180,
    this.logId = 1,
    int firstSeq = 0,
    this.dropFrames = const {},
    Random? random,
  }) : _random = random ?? Random() {
    final now = DateTime.now().toUtc();
    for (var i = 0; i < minutes; i++) {
      final walking = i % 60 < 15;
      _log.add(
        Sample(
          seq: firstSeq + i,
          time: now.subtract(Duration(minutes: minutes - i)),
          bpm: (walking ? 105 : 68) + _random.nextInt(9),
          steps: walking ? 90 + _random.nextInt(30) : 0,
        ),
      );
    }
    _nextSeq = firstSeq + minutes;
  }

  /// Records in one notification at the usual packet size of 244 bytes.
  static const samplesPerFrame = 243 ~/ Sample.byteLength;

  final int logId;

  /// Data frames that get lost, counted from 0 over the whole connection.
  final Set<int> dropFrames;
  final Random _random;
  final _log = <Sample>[];
  final _syncData = StreamController<Uint8List>.broadcast();
  late final int _nextSeq;
  var _frames = 0;
  var _knowsTime = false;

  /// How many records the band still keeps.
  int get stored => _log.length;

  @override
  String get id => 'simulated';

  @override
  Stream<Uint8List> get syncData => _syncData.stream;

  @override
  Stream<Uint8List> get heartRate => Stream.periodic(
    const Duration(seconds: 1),
    (second) => Uint8List.fromList([
      0,
      (72 + 6 * sin(second / 8)).round() + _random.nextInt(3),
    ]),
  );

  @override
  Stream<int> get battery => Stream.value(84);

  @override
  Future<Uint8List> readStatus() async => BandStatus(
    logId: logId,
    oldestSeq: _log.firstOrNull?.seq ?? _nextSeq,
    nextSeq: _nextSeq,
    knowsTime: _knowsTime,
  ).toBytes();

  @override
  Future<void> writeTime(DateTime time) async => _knowsTime = true;

  @override
  Future<void> writeSyncControl(Uint8List command) async {
    switch (SyncCommand.fromBytes(command)) {
      case SendFrom(:final seq):
        final samples = _log.where((sample) => sample.seq >= seq).toList();
        for (var i = 0; i < samples.length; i += samplesPerFrame) {
          final end = min(i + samplesPerFrame, samples.length);
          _send(SampleFrame(samples.sublist(i, end)));
        }
        _send(EndFrame(_nextSeq));
      case StoredUpTo(:final seq):
        _log.removeWhere((sample) => sample.seq < seq);
    }
  }

  void _send(SyncFrame frame) {
    if (!dropFrames.contains(_frames++)) _syncData.add(frame.toBytes());
  }
}
