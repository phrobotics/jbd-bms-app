import 'package:shared_preferences/shared_preferences.dart';

import '../models/connection_mode.dart';

/// Last successfully connected BMS, plus the auto-reconnect preference.
class LastBmsRecord {
  const LastBmsRecord({
    required this.deviceId,
    required this.name,
    required this.mode,
    required this.autoReconnect,
  });

  final String deviceId;
  final String name;
  final BmsLinkMode mode;
  final bool autoReconnect;

  bool get isBle => mode == BmsLinkMode.ble && deviceId.isNotEmpty;
}

class LastBmsStore {
  static const _idKey = 'ph_last_bms_id';
  static const _nameKey = 'ph_last_bms_name';
  static const _modeKey = 'ph_last_bms_mode';
  static const _autoKey = 'ph_auto_reconnect';

  Future<LastBmsRecord?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(_idKey) ?? '';
    if (id.isEmpty) return null;
    final modeName = prefs.getString(_modeKey) ?? BmsLinkMode.ble.name;
    return LastBmsRecord(
      deviceId: id,
      name: prefs.getString(_nameKey) ?? id,
      mode: BmsLinkMode.values.firstWhere(
        (mode) => mode.name == modeName,
        orElse: () => BmsLinkMode.ble,
      ),
      autoReconnect: prefs.getBool(_autoKey) ?? true,
    );
  }

  Future<void> save({
    required String deviceId,
    required String name,
    required BmsLinkMode mode,
    bool autoReconnect = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_idKey, deviceId);
    await prefs.setString(_nameKey, name);
    await prefs.setString(_modeKey, mode.name);
    await prefs.setBool(_autoKey, autoReconnect);
  }

  Future<void> setAutoReconnect(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoKey, enabled);
  }

  Future<void> forget() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_idKey);
    await prefs.remove(_nameKey);
    await prefs.remove(_modeKey);
    await prefs.setBool(_autoKey, false);
  }
}
