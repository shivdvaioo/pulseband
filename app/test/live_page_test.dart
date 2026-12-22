import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulseband/band/sample_store.dart';
import 'package:pulseband/band/simulated_band.dart';
import 'package:pulseband/band/sync_engine.dart';
import 'package:pulseband/live/live_cubit.dart';
import 'package:pulseband/live/live_page.dart';

void main() {
  Future<void> show(WidgetTester tester, SimulatedBand band) =>
      tester.pumpWidget(
        MaterialApp(
          home: BlocProvider(
            create: (_) => LiveCubit(band, SyncEngine(MemorySampleStore())),
            child: const LivePage(),
          ),
        ),
      );

  /// Closing a stream needs the real event loop, which the fake clock of a
  /// widget test never runs by itself.
  Future<void> wait(WidgetTester tester, {required int seconds}) async {
    for (var i = 0; i < seconds; i++) {
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    }
  }

  testWidgets('shows the heart rate, the battery and the sync', (tester) async {
    await show(tester, SimulatedBand(minutes: 30));
    expect(find.text('–'), findsOneWidget);

    await wait(tester, seconds: 10);
    expect(find.text('–'), findsNothing);
    expect(find.text('Band 84%'), findsOneWidget);
    expect(find.text('Up to date, 30 minutes added'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('offers to try again when the sync fails', (tester) async {
    // Two frames with records and the end, for each of the three attempts.
    final silent = {for (var i = 0; i < 3 * 3; i++) i};
    await show(tester, SimulatedBand(minutes: 30, dropFrames: silent));
    await wait(tester, seconds: 30);
    await tester.tap(find.text('Try again'));
    await wait(tester, seconds: 10);
    expect(find.text('Up to date, 30 minutes added'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}
