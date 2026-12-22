import 'protocol.dart';

/// Keeps the records of all bands on the phone.
abstract interface class SampleStore {
  /// The first record that is still missing, or 0 for an unknown log.
  Future<int> nextSeq(String bandId, int logId);

  /// Stores [samples]. A record that is already there stays as it is.
  Future<void> save(String bandId, int logId, List<Sample> samples);
}

/// Forgets everything when the app closes.
class MemorySampleStore implements SampleStore {
  final _logs = <(String, int), Map<int, Sample>>{};

  Iterable<Sample> samples(String bandId, int logId) =>
      _logs[(bandId, logId)]?.values ?? const [];

  @override
  Future<int> nextSeq(String bandId, int logId) async => samples(
    bandId,
    logId,
  ).fold<int>(0, (next, s) => s.seq >= next ? s.seq + 1 : next);

  @override
  Future<void> save(String bandId, int logId, List<Sample> samples) async {
    final log = _logs.putIfAbsent((bandId, logId), () => {});
    for (final sample in samples) {
      log.putIfAbsent(sample.seq, () => sample);
    }
  }
}
