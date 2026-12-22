import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'live_cubit.dart';

/// The heart rate right now, and whether the phone has everything.
class LivePage extends StatelessWidget {
  const LivePage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<LiveCubit>().state;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('PulseBand'),
        actions: [
          if (state.battery case final battery?)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 16),
              child: Text('Band $battery%'),
            ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Heart rate', style: text.titleMedium),
              Semantics(
                label: state.bpm == null
                    ? 'No reading'
                    : '${state.bpm} beats per minute',
                excludeSemantics: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      '${state.bpm ?? '–'}',
                      style: text.displayLarge?.copyWith(
                        fontSize: 96,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('bpm', style: text.titleLarge),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Expanded(
                child: CustomPaint(
                  painter: _LinePainter(
                    state.recentBpm,
                    Theme.of(context).colorScheme.primary,
                  ),
                  size: Size.infinite,
                ),
              ),
              const SizedBox(height: 8),
              Text('Last minute', style: text.bodySmall),
              const SizedBox(height: 24),
              _SyncLine(state),
            ],
          ),
        ),
      ),
    );
  }
}

class _SyncLine extends StatelessWidget {
  const _SyncLine(this.state);

  final LiveState state;

  @override
  Widget build(BuildContext context) => switch (state.sync) {
    SyncState.running => const Text('Getting missed data from the band…'),
    SyncState.done when state.newMinutes == 0 => const Text('Up to date'),
    SyncState.done => Text('Up to date, ${state.newMinutes} minutes added'),
    SyncState.failed => Row(
      children: [
        const Expanded(child: Text('Some data is still on the band.')),
        TextButton(
          onPressed: context.read<LiveCubit>().retrySync,
          child: const Text('Try again'),
        ),
      ],
    ),
  };
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.values, this.color);

  final List<int> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final low = values.reduce(min) - 5;
    final high = values.reduce(max) + 5;
    final path = Path();
    for (final (i, value) in values.indexed) {
      final x = size.width * i / (values.length - 1);
      final y = size.height * (high - value) / (high - low);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.values != values || old.color != color;
}
