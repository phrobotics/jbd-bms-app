import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/basic_info.dart';
import '../models/widget_snapshot.dart';
import 'widget_bridge.dart';
import 'widget_settings.dart';

/// Owns widget preferences, the latest BMS snapshot, and native updates.
class WidgetController extends ChangeNotifier {
  WidgetController({WidgetBridge? bridge}) : bridge = bridge ?? WidgetBridge();

  final WidgetBridge bridge;

  WidgetSettings settings = const WidgetSettings();
  WidgetSnapshot snapshot = WidgetSnapshot.disconnected;
  Future<void> Function()? refreshBms;
  bool pinSupported = false;
  String? pinHint;
  bool bleMonitoring = false;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    settings = WidgetSettings.fromPrefs(prefs);
    snapshot = WidgetSnapshot.fromPrefs({
      for (final key in [
        'connected',
        'soc',
        'voltage',
        'current',
        'power',
        'temp',
        'charging',
        'status',
        'updated_ms',
        'device',
        'link_state',
        'residual',
        'nominal',
        'eta',
        'discharging',
      ])
        key: prefs.getString('ph_widget_$key') ?? '',
    });
    bridge.onRefreshRequested = _onNativeRefresh;
    bridge.listen();
    pinSupported = await bridge.isPinSupported();
    if (settings.liveSync) {
      await bridge.startLiveSync(intervalSeconds: settings.interval.seconds);
    }
    await _pushNative();
    notifyListeners();
  }

  Future<void> updateSettings(WidgetSettings next) async {
    settings = next;
    notifyListeners();
    await settings.save();
    await _syncForegroundService();
    await _pushNative();
  }

  Future<void> setBleMonitoring(bool enabled) async {
    bleMonitoring = enabled;
    await _syncForegroundService();
  }

  Future<void> publishFromBms(
    BasicInfo? info, {
    required bool connected,
    String? deviceName,
  }) async {
    snapshot = info == null
        ? WidgetSnapshot.disconnected
        : WidgetSnapshot.fromBasicInfo(
            info,
            connected: connected,
            deviceName: deviceName,
          );
    notifyListeners();
    await _saveSnapshot();
    await _pushNative();
  }

  Future<void> publishDisconnected() {
    return publishFromBms(null, connected: false);
  }

  Future<void> publishReconnecting({
    BasicInfo? info,
    String? deviceName,
  }) async {
    snapshot = WidgetSnapshot.reconnecting(
      info: info,
      deviceName: deviceName,
      previous: snapshot,
    );
    notifyListeners();
    await _saveSnapshot();
    await _pushNative();
  }

  Future<bool> pinToHome() async {
    pinHint = null;
    final pinned = await bridge.pinWidget();
    if (!pinned) {
      pinHint =
          'This launcher cannot pin widgets automatically. Long-press the home screen, choose Widgets, then add PH B Pack.';
    }
    notifyListeners();
    return pinned;
  }

  Future<void> _onNativeRefresh() async {
    final refresh = refreshBms;
    if (refresh != null) {
      await refresh();
    } else {
      await _pushNative();
    }
  }

  Future<void> _saveSnapshot() async {
    final prefs = await SharedPreferences.getInstance();
    for (final entry in snapshot.toPrefs().entries) {
      await prefs.setString('ph_widget_${entry.key}', entry.value);
    }
  }

  Future<void> _pushNative() async {
    await bridge.updateWidget({
      ...{
        for (final entry in snapshot.toPrefs().entries) entry.key: entry.value,
      },
      ...settings.toPrefs(),
    });
  }

  Future<void> _syncForegroundService() async {
    if (settings.liveSync || bleMonitoring) {
      await _ensureNotificationPermission();
      await bridge.startLiveSync(intervalSeconds: settings.interval.seconds);
    } else {
      await bridge.stopLiveSync();
    }
  }

  Future<void> _ensureNotificationPermission() async {
    if (!bridge.isAndroidNative) return;
    final status = await Permission.notification.status;
    if (status.isDenied) {
      await Permission.notification.request();
    }
  }
}
