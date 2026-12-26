/// Persisted discharge-capacity test shown on the Real-Time Monitor.
enum DischargeAhStatus { idle, running, paused, stopped }

class DischargeAhSnapshot {
  const DischargeAhSnapshot({
    this.status = DischargeAhStatus.idle,
    this.dischargedAh = 0,
    this.elapsedMs = 0,
    this.startVoltageV,
    this.currentVoltageV,
    this.currentA = 0,
  });

  final DischargeAhStatus status;
  final double dischargedAh;
  final int elapsedMs;
  final double? startVoltageV;
  final double? currentVoltageV;
  final double currentA;

  bool get isActive =>
      status == DischargeAhStatus.running || status == DischargeAhStatus.paused;

  String get capacityLabel => '${dischargedAh.toStringAsFixed(2)} Ah';

  String get elapsedLabel {
    final totalSeconds = elapsedMs ~/ 1000;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(hours)}:${two(minutes)}:${two(seconds)}';
  }

  Map<String, String> toPrefs() {
    return {
      'status': status.name,
      'ah': dischargedAh.toStringAsFixed(6),
      'elapsed_ms': '$elapsedMs',
      'start_v': startVoltageV?.toStringAsFixed(3) ?? '',
      'now_v': currentVoltageV?.toStringAsFixed(3) ?? '',
      'current_a': currentA.toStringAsFixed(3),
    };
  }

  factory DischargeAhSnapshot.fromPrefs(Map<String, String> prefs) {
    return DischargeAhSnapshot(
      status: DischargeAhStatus.values.firstWhere(
        (value) => value.name == prefs['status'],
        orElse: () => DischargeAhStatus.idle,
      ),
      dischargedAh: double.tryParse(prefs['ah'] ?? '') ?? 0,
      elapsedMs: int.tryParse(prefs['elapsed_ms'] ?? '') ?? 0,
      startVoltageV: double.tryParse(prefs['start_v'] ?? ''),
      currentVoltageV: double.tryParse(prefs['now_v'] ?? ''),
      currentA: double.tryParse(prefs['current_a'] ?? '') ?? 0,
    );
  }
}
