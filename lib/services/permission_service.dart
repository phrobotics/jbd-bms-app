import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

class PermissionService {
  Future<PermissionResult> ensureBluetoothPermissions() async {
    if (kIsWeb) {
      return const PermissionResult.granted();
    }

    final permissions = <Permission>[Permission.locationWhenInUse];

    if (defaultTargetPlatform == TargetPlatform.android) {
      permissions.addAll([
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.location,
      ]);
    } else if (defaultTargetPlatform == TargetPlatform.iOS) {
      permissions.add(Permission.bluetooth);
    }

    final statuses = await permissions.request();
    final denied = statuses.entries
        .where((entry) => !entry.value.isGranted && !entry.value.isLimited)
        .map((entry) => entry.key)
        .toList();

    if (denied.isEmpty) {
      return const PermissionResult.granted();
    }

    final permanentlyDenied = statuses.values.any(
      (status) => status.isPermanentlyDenied,
    );
    return PermissionResult.denied(
      permanentlyDenied: permanentlyDenied,
      missing: denied.map((permission) => permission.toString()).toList(),
    );
  }

  Future<PermissionResult> ensureCameraPermission() async {
    if (kIsWeb) {
      return const PermissionResult.granted();
    }

    final status = await Permission.camera.request();
    if (status.isGranted || status.isLimited) {
      return const PermissionResult.granted();
    }

    return PermissionResult.denied(
      permanentlyDenied: status.isPermanentlyDenied,
      missing: [Permission.camera.toString()],
    );
  }

  Future<void> ensureNotificationPermission() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    final status = await Permission.notification.status;
    if (status.isDenied) {
      await Permission.notification.request();
    }
  }

  Future<void> requestIgnoreBatteryOptimizations() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    final status = await Permission.ignoreBatteryOptimizations.status;
    if (!status.isGranted) {
      await Permission.ignoreBatteryOptimizations.request();
    }
  }

  Future<bool> openSettings() => openAppSettings();
}

class PermissionResult {
  const PermissionResult.granted()
    : granted = true,
      permanentlyDenied = false,
      missing = const [];

  const PermissionResult.denied({
    required this.permanentlyDenied,
    required this.missing,
  }) : granted = false;

  final bool granted;
  final bool permanentlyDenied;
  final List<String> missing;
}
