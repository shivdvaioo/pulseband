import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../band/band.dart';
import '../band/protocol.dart';
import '../band/sync_engine.dart';

enum SyncState { running, done, failed }

class LiveState {
  const LiveState({
    this.recentBpm = const [],
    this.bpm,
    this.battery,
    this.sync = SyncState.running,
    this.newMinutes = 0,
  });

  /// The last readings, oldest first.
  final List<int> recentBpm;

  /// Null while the band has no reading.
  final int? bpm;
  final int? battery;
  final SyncState sync;

  /// Minutes that the last sync added.
  final int newMinutes;

  LiveState copyWith({
    List<int>? recentBpm,
    int? Function()? bpm,
    int? battery,
    SyncState? sync,
    int? newMinutes,
  }) => LiveState(
    recentBpm: recentBpm ?? this.recentBpm,
    bpm: bpm == null ? this.bpm : bpm(),
    battery: battery ?? this.battery,
    sync: sync ?? this.sync,
    newMinutes: newMinutes ?? this.newMinutes,
  );
}

/// Follows a connected band and fetches what the phone missed.
class LiveCubit extends Cubit<LiveState> {
  LiveCubit(this._band, this._engine) : super(const LiveState()) {
    _subscriptions = [
      _band.heartRate.map(parseHeartRate).listen(_onHeartRate),
      _band.battery.listen((level) => emit(state.copyWith(battery: level))),
    ];
    unawaited(_sync());
  }

  static const _shownReadings = 60;

  final Band _band;
  final SyncEngine _engine;
  late final List<StreamSubscription<void>> _subscriptions;

  Future<void> retrySync() async {
    if (state.sync == SyncState.running) return;
    emit(state.copyWith(sync: SyncState.running));
    await _sync();
  }

  Future<void> _sync() async {
    try {
      final count = await _engine.sync(_band);
      if (isClosed) return;
      emit(state.copyWith(sync: SyncState.done, newMinutes: count));
    } on Exception catch (error, stackTrace) {
      if (isClosed) return;
      addError(error, stackTrace);
      emit(state.copyWith(sync: SyncState.failed));
    }
  }

  void _onHeartRate(int? bpm) {
    final recent = [...state.recentBpm, ?bpm];
    if (recent.length > _shownReadings) recent.removeAt(0);
    emit(state.copyWith(bpm: () => bpm, recentBpm: recent));
  }

  @override
  Future<void> close() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    return super.close();
  }
}
