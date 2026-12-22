import 'dart:typed_data';

/// A connected band. It only moves bytes, so that a simulated band runs through
/// the same code as a real one.
abstract interface class Band {
  /// Stays the same for this band.
  String get id;

  /// Standard Heart Rate Measurements.
  Stream<Uint8List> get heartRate;

  /// Charge in percent.
  Stream<int> get battery;

  /// Answers to [writeSyncControl].
  Stream<Uint8List> get syncData;

  Future<Uint8List> readStatus();

  Future<void> writeTime(DateTime time);

  Future<void> writeSyncControl(Uint8List command);
}
