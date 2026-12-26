import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/basic_info.dart';
import '../models/discharge_ah_test.dart';

/// Coulomb-counts discharge current while an Ah test is running.
class DischargeAhTracker extends ChangeNotifier {
  static const _prefix = 'ph_ah_test_';

  DischargeAhSnapshot snapshot = const DischargeAhSnapshot();
  DateTime? _lastTick;
  double _heldCurrentA = 0;
  Timer? _ticker;
  DateTime Function() _now = DateTime.now;
  bool enableTicker = true;
  bool enabled = false;

  @visibleForTesting
  set clock(DateTime Function() now) => _now = now;

  bool get isRunning => snapshot.status == DischargeAhStatus.running;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    snapshot = DischargeAhSnapshot.fromPrefs({
      for (final key in [
        'status',
        'ah',
        'elapsed_ms',
        'start_v',
        'now_v',
        'current_a',
      ])
        key: prefs.getString('$_prefix$key') ?? '',
    });
    enabled = prefs.getBool('${_prefix}enabled') ?? false;
    _heldCurrentA = snapshot.currentA;
    if (enabled && snapshot.status == DischargeAhStatus.idle) {
      start(null);
      return;
    }
    if (enabled && isRunning) {
      // Skip the closed-app gap; current during that time is unknown.
      _lastTick = _now();
      _startTicker();
    }
    notifyListeners();
  }

  Future<void> setEnabled(bool value, {BasicInfo? info}) async {
    if (enabled == value) return;
    enabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('${_prefix}enabled', value);
    if (value) {
      if (snapshot.status == DischargeAhStatus.paused) {
        notifyListeners();
        return;
      }
      start(info);
      return;
    }
    if (isRunning) {
      await pause();
      return;
    }
    notifyListeners();
  }

  void start(BasicInfo? info) {
    snapshot = DischargeAhSnapshot(
      status: DischargeAhStatus.running,
      startVoltageV: info?.packVoltageV,
      currentVoltageV: info?.packVoltageV,
      currentA: info?.currentA ?? 0,
    );
    _heldCurrentA = snapshot.currentA;
    _lastTick = _now();
    _startTicker();
    notifyListeners();
    unawaited(_save());
  }

  Future<void> pause() async {
    if (!isRunning) return;
    _accumulate(_now());
    snapshot = _copy(status: DischargeAhStatus.paused);
    _stopTicker();
    notifyListeners();
    await _save();
  }

  void resume() {
    if (snapshot.status != DischargeAhStatus.paused) return;
    snapshot = _copy(status: DischargeAhStatus.running);
    _lastTick = _now();
    _startTicker();
    notifyListeners();
    unawaited(_save());
  }

  void stop() {
    if (snapshot.status == DischargeAhStatus.idle) return;
    if (isRunning) _accumulate(_now());
    snapshot = _copy(status: DischargeAhStatus.stopped);
    _stopTicker();
    notifyListeners();
    unawaited(_save());
  }

  void reset({BasicInfo? info}) {
    _stopTicker();
    snapshot = const DischargeAhSnapshot();
    _heldCurrentA = 0;
    _lastTick = null;
    if (enabled) {
      start(info);
      return;
    }
    notifyListeners();
    unawaited(_save());
  }

  void onReading(BasicInfo? info) {
    if (info == null) return;
    if (isRunning) {
      _accumulate(_now());
      _heldCurrentA = info.currentA;
    }
    snapshot = _copy(
      currentVoltageV: info.packVoltageV,
      currentA: info.currentA,
      startVoltageV:
          snapshot.startVoltageV ??
          (snapshot.status == DischargeAhStatus.idle
              ? null
              : info.packVoltageV),
    );
    notifyListeners();
    if (snapshot.status != DischargeAhStatus.idle) {
      unawaited(_save());
    }
  }

  void _accumulate(DateTime now) {
    final last = _lastTick;
    _lastTick = now;
    if (last == null || !isRunning) return;
    final deltaMs = now.difference(last).inMilliseconds;
    if (deltaMs <= 0) return;
    var ah = snapshot.dischargedAh;
    // JBD reports discharge as negative current.
    if (_heldCurrentA < -0.05) {
      ah += _heldCurrentA.abs() * (deltaMs / 1000.0) / 3600.0;
    }
    snapshot = _copy(dischargedAh: ah, elapsedMs: snapshot.elapsedMs + deltaMs);
  }

  DischargeAhSnapshot _copy({
    DischargeAhStatus? status,
    double? dischargedAh,
    int? elapsedMs,
    double? startVoltageV,
    double? currentVoltageV,
    double? currentA,
  }) {
    return DischargeAhSnapshot(
      status: status ?? snapshot.status,
      dischargedAh: dischargedAh ?? snapshot.dischargedAh,
      elapsedMs: elapsedMs ?? snapshot.elapsedMs,
      startVoltageV: startVoltageV ?? snapshot.startVoltageV,
      currentVoltageV: currentVoltageV ?? snapshot.currentVoltageV,
      currentA: currentA ?? snapshot.currentA,
    );
  }

  void _startTicker() {
    _ticker?.cancel();
    if (!enableTicker) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!isRunning) return;
      _accumulate(_now());
      notifyListeners();
      unawaited(_save());
    });
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    for (final entry in snapshot.toPrefs().entries) {
      await prefs.setString('$_prefix${entry.key}', entry.value);
    }
  }

  @override
  void dispose() {
    _stopTicker();
    super.dispose();
  }
}
