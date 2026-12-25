import 'basic_info.dart';

/// Latest BMS values shown on the Android home-screen widget.
class WidgetSnapshot {
  const WidgetSnapshot({
    required this.connected,
    required this.socPercent,
    required this.voltageV,
    required this.currentA,
    required this.powerW,
    required this.temperatureC,
    required this.charging,
    required this.statusLabel,
    required this.updatedAtMs,
    this.deviceName,
    this.linkState = 'disconnected',
    this.residualAh = 0,
    this.nominalAh = 0,
  });

  final bool connected;
  final int socPercent;
  final double voltageV;
  final double currentA;
  final double powerW;
  final double? temperatureC;
  final bool charging;
  final String statusLabel;
  final int updatedAtMs;
  final String? deviceName;
  final String linkState;
  final double residualAh;
  final double nominalAh;

  bool get isLive => linkState == 'live';
  bool get isReconnecting => linkState == 'reconnecting';
  bool get isDischarging => currentA < -0.05;

  String get etaLabel => estimateEta(
    currentA: currentA,
    residualAh: residualAh,
    nominalAh: nominalAh,
    charging: charging,
  );

  static String estimateEta({
    required double currentA,
    required double residualAh,
    required double nominalAh,
    required bool charging,
  }) {
    final rate = currentA.abs();
    if (rate < 0.05) return '--';
    final remainingAh = charging
        ? (nominalAh - residualAh).clamp(0, nominalAh)
        : residualAh.clamp(0, nominalAh <= 0 ? residualAh : nominalAh);
    if (remainingAh <= 0) return charging ? 'Full' : '--';
    final minutes = (remainingAh / rate * 60).round();
    if (minutes < 1) return '<1m';
    final hours = minutes ~/ 60;
    final mins = minutes % 60;
    if (hours == 0) return '${mins}m';
    if (mins == 0) return '${hours}h';
    return '${hours}h ${mins}m';
  }

  static const disconnected = WidgetSnapshot(
    connected: false,
    socPercent: 0,
    voltageV: 0,
    currentA: 0,
    powerW: 0,
    temperatureC: null,
    charging: false,
    statusLabel: 'Disconnected',
    updatedAtMs: 0,
    linkState: 'disconnected',
  );

  factory WidgetSnapshot.fromBasicInfo(
    BasicInfo info, {
    required bool connected,
    String? deviceName,
    DateTime? updatedAt,
  }) {
    return WidgetSnapshot(
      connected: connected,
      socPercent: info.socPercent.clamp(0, 100),
      voltageV: info.packVoltageV,
      currentA: info.currentA,
      powerW: info.packVoltageV * info.currentA,
      temperatureC: info.temperaturesC.isEmpty
          ? null
          : info.temperaturesC.first,
      charging: connected && info.isCharging,
      statusLabel: connected
          ? (info.isCharging
                ? 'Charging'
                : info.isDischarging
                ? 'Discharging'
                : 'Idle')
          : 'Disconnected',
      updatedAtMs: (updatedAt ?? DateTime.now()).millisecondsSinceEpoch,
      deviceName: deviceName,
      linkState: connected ? 'live' : 'disconnected',
      residualAh: info.residualCapacityAh,
      nominalAh: info.nominalCapacityAh,
    );
  }

  factory WidgetSnapshot.reconnecting({
    BasicInfo? info,
    String? deviceName,
    WidgetSnapshot? previous,
  }) {
    if (info != null) {
      return WidgetSnapshot(
        connected: false,
        socPercent: info.socPercent.clamp(0, 100),
        voltageV: info.packVoltageV,
        currentA: info.currentA,
        powerW: info.packVoltageV * info.currentA,
        temperatureC: info.temperaturesC.isEmpty
            ? null
            : info.temperaturesC.first,
        charging: false,
        statusLabel: 'Reconnecting',
        updatedAtMs:
            previous?.updatedAtMs ?? DateTime.now().millisecondsSinceEpoch,
        deviceName: deviceName,
        linkState: 'reconnecting',
        residualAh: info.residualCapacityAh,
        nominalAh: info.nominalCapacityAh,
      );
    }
    final last = previous ?? disconnected;
    return WidgetSnapshot(
      connected: false,
      socPercent: last.socPercent,
      voltageV: last.voltageV,
      currentA: last.currentA,
      powerW: last.powerW,
      temperatureC: last.temperatureC,
      charging: false,
      statusLabel: 'Reconnecting',
      updatedAtMs: last.updatedAtMs,
      deviceName: deviceName ?? last.deviceName,
      linkState: 'reconnecting',
      residualAh: last.residualAh,
      nominalAh: last.nominalAh,
    );
  }

  bool isStale({Duration maxAge = const Duration(minutes: 3)}) {
    if (updatedAtMs <= 0) return true;
    if (!isLive && !isReconnecting) return true;
    final age = DateTime.now().millisecondsSinceEpoch - updatedAtMs;
    return age > maxAge.inMilliseconds;
  }

  Map<String, String> toPrefs() {
    return {
      'connected': connected ? 'true' : 'false',
      'soc': '$socPercent',
      'voltage': voltageV.toStringAsFixed(2),
      'current': currentA.toStringAsFixed(2),
      'power': powerW.toStringAsFixed(1),
      'temp': temperatureC?.toStringAsFixed(1) ?? '',
      'charging': charging ? 'true' : 'false',
      'status': statusLabel,
      'updated_ms': '$updatedAtMs',
      'device': deviceName ?? '',
      'link_state': linkState,
      'residual': residualAh.toStringAsFixed(2),
      'nominal': nominalAh.toStringAsFixed(2),
      'eta': etaLabel,
      'discharging': isDischarging ? 'true' : 'false',
    };
  }

  factory WidgetSnapshot.fromPrefs(Map<String, String> prefs) {
    final tempRaw = prefs['temp'] ?? '';
    return WidgetSnapshot(
      connected: prefs['connected'] == 'true',
      socPercent: int.tryParse(prefs['soc'] ?? '') ?? 0,
      voltageV: double.tryParse(prefs['voltage'] ?? '') ?? 0,
      currentA: double.tryParse(prefs['current'] ?? '') ?? 0,
      powerW: double.tryParse(prefs['power'] ?? '') ?? 0,
      temperatureC: tempRaw.isEmpty ? null : double.tryParse(tempRaw),
      charging: prefs['charging'] == 'true',
      statusLabel: prefs['status'] ?? 'Disconnected',
      updatedAtMs: int.tryParse(prefs['updated_ms'] ?? '') ?? 0,
      deviceName: (prefs['device'] ?? '').isEmpty ? null : prefs['device'],
      linkState: (prefs['link_state'] ?? '').isEmpty
          ? (prefs['connected'] == 'true' ? 'live' : 'disconnected')
          : prefs['link_state']!,
      residualAh: double.tryParse(prefs['residual'] ?? '') ?? 0,
      nominalAh: double.tryParse(prefs['nominal'] ?? '') ?? 0,
    );
  }
}
