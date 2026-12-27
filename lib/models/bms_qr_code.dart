import 'dart:convert';

/// Parsed BMS identity from a scanned QR / barcode payload.
class BmsQrCode {
  const BmsQrCode({required this.raw, this.mac, this.name, this.serial});

  final String raw;
  final String? mac;
  final String? name;
  final String? serial;

  bool get hasIdentifier =>
      _hasText(mac) ||
      _hasText(name) ||
      _hasText(serial) ||
      raw.trim().isNotEmpty;

  /// Address, serial, or name shown on the Bluetooth screen.
  String get displayId {
    if (_hasText(mac)) return mac!;
    if (_hasText(serial)) return serial!;
    if (_hasText(name)) return name!;
    return raw.trim();
  }

  String get displayLabel {
    if (_hasText(name)) return name!;
    if (_hasText(serial)) return serial!;
    return displayId;
  }

  static BmsQrCode parse(String input) {
    final raw = input.trim();
    if (raw.isEmpty) {
      return const BmsQrCode(raw: '');
    }

    String? mac;
    String? name;
    String? serial;

    final json = _tryJsonMap(raw);
    if (json != null) {
      mac = _macFrom(
        json['mac'] ?? json['address'] ?? json['addr'] ?? json['ble'],
      );
      name = _textFrom(json['name'] ?? json['device'] ?? json['deviceName']);
      serial = _textFrom(
        json['serial'] ?? json['sn'] ?? json['software'] ?? json['sw'],
      );
    }

    final uri = Uri.tryParse(raw);
    if (uri != null && uri.hasQuery) {
      mac ??= _macFrom(
        uri.queryParameters['mac'] ??
            uri.queryParameters['address'] ??
            uri.queryParameters['addr'] ??
            uri.queryParameters['ble'],
      );
      name ??= _textFrom(
        uri.queryParameters['name'] ?? uri.queryParameters['device'],
      );
      serial ??= _textFrom(
        uri.queryParameters['serial'] ??
            uri.queryParameters['sn'] ??
            uri.queryParameters['software'],
      );
    }

    for (final match in _keyValuePattern.allMatches(raw)) {
      final key = match.group(1)!.toLowerCase();
      final value = match.group(2)!.trim();
      if (value.isEmpty) continue;
      if (_macKeys.contains(key)) {
        mac ??= _macFrom(value) ?? extractMac(value);
      } else if (_nameKeys.contains(key)) {
        name ??= value;
      } else if (_serialKeys.contains(key)) {
        serial ??= value;
        mac ??= extractMac(value);
      }
    }

    mac ??= extractMac(raw);

    if (!_hasText(mac) && !_hasText(name) && !_hasText(serial)) {
      serial = raw;
    }

    return BmsQrCode(raw: raw, mac: mac, name: name, serial: serial);
  }

  bool matches({required String id, required String deviceName}) {
    final idMac = normalizeMac(id);
    final qrMac = mac == null ? '' : normalizeMac(mac!);
    if (qrMac.length == 12 && idMac == qrMac) return true;

    final nameLower = deviceName.trim().toLowerCase();
    if (_hasText(name) && nameLower == name!.trim().toLowerCase()) return true;
    if (_hasText(serial)) {
      final needle = serial!.trim().toLowerCase();
      if (needle.isNotEmpty &&
          (nameLower.contains(needle) ||
              id.toLowerCase().contains(needle) ||
              (normalizeMac(serial!).length >= 8 &&
                  idMac.contains(normalizeMac(serial!))))) {
        return true;
      }
    }

    final rawLower = raw.trim().toLowerCase();
    if (rawLower.isNotEmpty &&
        (nameLower == rawLower || id.toLowerCase() == rawLower)) {
      return true;
    }
    return false;
  }

  static String? extractMac(String value) {
    final separated = _separatedMac.firstMatch(value);
    if (separated != null) {
      return formatMac(separated.group(0)!);
    }
    final compact = _compactMac.firstMatch(
      value.replaceAll(RegExp(r'[\s:]'), ''),
    );
    if (compact != null && normalizeMac(value).length == 12) {
      return formatMac(compact.group(0)!);
    }
    final embedded = _compactMac.firstMatch(
      value.replaceAll(RegExp(r'[^0-9A-Fa-f]'), ''),
    );
    if (embedded != null && normalizeMac(value).length == 12) {
      return formatMac(embedded.group(0)!);
    }
    return null;
  }

  static String normalizeMac(String value) {
    return value.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '').toUpperCase();
  }

  static String formatMac(String value) {
    final hex = normalizeMac(value);
    if (hex.length != 12) return value.trim().toUpperCase();
    final parts = <String>[];
    for (var i = 0; i < 12; i += 2) {
      parts.add(hex.substring(i, i + 2));
    }
    return parts.join(':');
  }

  static bool idsMatch(String? a, String? b) {
    if (a == null || b == null || a.isEmpty || b.isEmpty) return false;
    if (a.toLowerCase() == b.toLowerCase()) return true;
    final left = normalizeMac(a);
    final right = normalizeMac(b);
    return left.length == 12 && left == right;
  }

  static Map<String, dynamic>? _tryJsonMap(String raw) {
    if (!raw.startsWith('{')) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) {
        return decoded.map((key, value) => MapEntry(key.toString(), value));
      }
    } catch (_) {}
    return null;
  }

  static String? _macFrom(Object? value) {
    final text = _textFrom(value);
    if (text == null) return null;
    return extractMac(text) ??
        (normalizeMac(text).length == 12 ? formatMac(text) : null);
  }

  static String? _textFrom(Object? value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  static bool _hasText(String? value) =>
      value != null && value.trim().isNotEmpty;

  static const _macKeys = {'mac', 'address', 'addr', 'ble', 'id'};
  static const _nameKeys = {'name', 'device', 'devicename'};
  static const _serialKeys = {'serial', 'sn', 'software', 'sw', 'code'};

  static final _keyValuePattern = RegExp(
    r'(mac|address|addr|ble|id|name|device|serial|sn|software|sw|code)\s*[=:]\s*([^\s,;]+)',
    caseSensitive: false,
  );
  static final _separatedMac = RegExp(
    r'(?:[0-9A-Fa-f]{2}[:\-]){5}[0-9A-Fa-f]{2}',
  );
  static final _compactMac = RegExp(r'[0-9A-Fa-f]{12}');
}
