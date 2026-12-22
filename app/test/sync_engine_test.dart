import 'package:flutter_test/flutter_test.dart';
import 'package:pulseband/band/sample_store.dart';
import 'package:pulseband/band/simulated_band.dart';
import 'package:pulseband/band/sync_engine.dart';

void main() {
  late MemorySampleStore store;
  late SyncEngine engine;

  setUp(() {
    store = MemorySampleStore();
    engine = SyncEngine(store, silenceLimit: const Duration(milliseconds: 50));
  });

  List<int> stored(SimulatedBand band) => [
    for (final sample in store.samples(band.id, band.logId)) sample.seq,
  ];

  test('copies a whole day and lets the band forget it', () async {
    final band = SimulatedBand(minutes: 1440);
    expect(await engine.sync(band), 1440);
    expect(stored(band), List.generate(1440, (i) => i));
    expect(band.stored, 0);
    expect(await engine.sync(band), 0);
  });

  test('asks again after lost frames', () async {
    // Frame 2 has records, frame 11 is the end of the second transfer.
    final band = SimulatedBand(minutes: 200, dropFrames: {2, 11});
    expect(await engine.sync(band), 200);
    expect(stored(band), List.generate(200, (i) => i));
  });

  test('keeps what arrived when the band goes silent', () async {
    final silentAfterTwo = {for (var i = 2; i < 100; i++) i};
    final band = SimulatedBand(minutes: 200, dropFrames: silentAfterTwo);
    await expectLater(engine.sync(band), throwsException);

    const arrived = 2 * SimulatedBand.samplesPerFrame;
    expect(stored(band), hasLength(arrived));
    expect(band.stored, 200, reason: 'nothing was confirmed');

    final again = SimulatedBand(minutes: 200);
    expect(await engine.sync(again), 200 - arrived);
  });

  test('starts at the oldest record that is left', () async {
    final band = SimulatedBand(minutes: 10, firstSeq: 500);
    expect(await engine.sync(band), 10);
    expect(stored(band).first, 500);
  });

  test('an erased band is not mistaken for the old one', () async {
    await engine.sync(SimulatedBand(minutes: 100));
    final erased = SimulatedBand(minutes: 30, logId: 2);
    expect(await engine.sync(erased), 30);
  });
}
