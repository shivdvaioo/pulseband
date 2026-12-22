import 'dart:async';
import 'dart:math';

import 'band.dart';
import 'protocol.dart';
import 'sample_store.dart';

/// Copies the records of a band to the phone. See docs/protocol.md.
class SyncEngine {
  SyncEngine(
    this._store, {
    this.silenceLimit = const Duration(seconds: 5),
    this.attempts = 3,
  });

  final SampleStore _store;

  /// How long the band may send nothing before the app asks again.
  final Duration silenceLimit;

  /// How often in a row a transfer may fail without any progress.
  final int attempts;

  /// Fetches everything that is new and returns the number of records.
  ///
  /// After an error, what already arrived stays stored and the next call goes on
  /// from there.
  Future<int> sync(Band band) async {
    await band.writeTime(DateTime.now());
    final status = BandStatus.fromBytes(await band.readStatus());

    var stored = 0;
    var failures = 0;
    while (true) {
      final wanted = await _store.nextSeq(band.id, status.logId);
      final from = max(wanted, status.oldestSeq);
      if (from >= status.nextSeq) break;
      final transfer = await _receive(band, from);
      if (transfer.samples.isNotEmpty) {
        await _store.save(band.id, status.logId, transfer.samples);
        stored += transfer.samples.length;
        failures = 0;
      }
      if (transfer.error case final error?) {
        if (++failures == attempts) throw error;
      }
    }

    final next = await _store.nextSeq(band.id, status.logId);
    await band.writeSyncControl(StoredUpTo(next).toBytes());
    return stored;
  }

  /// Receives until the band is done or something goes wrong, and returns the
  /// records up to the first gap.
  Future<({List<Sample> samples, Exception? error})> _receive(
    Band band,
    int from,
  ) async {
    final samples = <Sample>[];
    // Listens before asking, so that the first answer cannot be missed.
    final frames = StreamIterator(band.syncData.timeout(silenceLimit));
    try {
      final first = frames.moveNext();
      // Handled below; without this an early error would be reported twice.
      first.ignore();
      await band.writeSyncControl(SendFrom(from).toBytes());
      var hasFrame = await first;
      while (hasFrame) {
        switch (SyncFrame.fromBytes(frames.current)) {
          case SampleFrame(samples: final received):
            for (final sample in received) {
              final expected = from + samples.length;
              if (sample.seq != expected) {
                throw SyncException('expected $expected, got ${sample.seq}');
              }
              samples.add(sample);
            }
          case EndFrame(:final nextSeq):
            final expected = from + samples.length;
            if (nextSeq != expected || samples.isEmpty) {
              throw SyncException('ended at $nextSeq instead of $expected');
            }
            return (samples: samples, error: null);
        }
        hasFrame = await frames.moveNext();
      }
      throw const SyncException('the connection was lost');
    } on Exception catch (error) {
      return (samples: samples, error: error);
    } finally {
      await frames.cancel();
    }
  }
}

/// The band sent something unexpected, or stopped sending.
class SyncException implements Exception {
  const SyncException(this.message);

  final String message;

  @override
  String toString() => 'Sync failed: $message';
}
