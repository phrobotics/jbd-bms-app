import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

/// Talks to the native Android widget, pin API, and live-sync service.
class WidgetBridge {
  WidgetBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('ph_b_pack/widget');

  final MethodChannel _channel;
  Future<void> Function()? onRefreshRequested;

  bool get isAndroidNative =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  void listen() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'refreshRequested' || call.method == 'liveSyncTick') {
        await onRefreshRequested?.call();
      }
    });
  }

  Future<void> updateWidget(Map<String, String> payload) async {
    if (!isAndroidNative) return;
    try {
      await _channel.invokeMethod<void>('updateWidget', payload);
    } on MissingPluginException {
      // Widget host is unavailable in tests and non-Android builds.
    } on PlatformException {
      // Keep the in-app UI running if the launcher rejects an update.
    }
    try {
      for (final entry in payload.entries) {
        await HomeWidget.saveWidgetData<String>(entry.key, entry.value);
      }
      await HomeWidget.updateWidget(
        qualifiedAndroidName: 'com.jbd.jbd_bms.widget.BmsWidgetProvider',
      );
    } on MissingPluginException {
      // home_widget is unavailable in tests.
    } on PlatformException {
      // Keep the in-app UI running if the launcher rejects an update.
    }
  }

  Future<bool> pinWidget() async {
    if (!isAndroidNative) return false;
    try {
      return await _channel.invokeMethod<bool>('pinWidget') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> isPinSupported() async {
    if (!isAndroidNative) return false;
    try {
      return await _channel.invokeMethod<bool>('isPinSupported') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> startLiveSync({required int intervalSeconds}) async {
    if (!isAndroidNative) return;
    try {
      await _channel.invokeMethod<void>('startLiveSync', {
        'intervalSeconds': intervalSeconds,
      });
    } on MissingPluginException {
      // Ignore on unsupported hosts.
    } on PlatformException {
      // Notification permission or FGS start can fail without crashing the app.
    }
  }

  Future<void> stopLiveSync() async {
    if (!isAndroidNative) return;
    try {
      await _channel.invokeMethod<void>('stopLiveSync');
    } on MissingPluginException {
      // Ignore on unsupported hosts.
    } on PlatformException {
      // Ignore stop failures.
    }
  }
}
