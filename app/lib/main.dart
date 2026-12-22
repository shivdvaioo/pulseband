import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'band/sample_store.dart';
import 'band/simulated_band.dart';
import 'band/sync_engine.dart';
import 'live/live_cubit.dart';
import 'live/live_page.dart';

void main() => runApp(const PulseBandApp());

class PulseBandApp extends StatelessWidget {
  const PulseBandApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'PulseBand',
    debugShowCheckedModeBanner: false,
    theme: _theme(Brightness.light),
    darkTheme: _theme(Brightness.dark),
    home: BlocProvider(
      // Simulated until the app can connect to a real band.
      create: (_) =>
          LiveCubit(SimulatedBand(), SyncEngine(MemorySampleStore())),
      child: const LivePage(),
    ),
  );

  ThemeData _theme(Brightness brightness) => ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFFD6264B),
      brightness: brightness,
    ),
  );
}
