import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Local Free / Pro gate. Defaults to Free until a real payment flow is connected.
class PlanController extends ChangeNotifier {
  static const _prefsKey = 'ph_b_pack_pro_preview';

  bool _proPreview = false;

  bool get isPro => _proPreview;
  bool get isFree => !_proPreview;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _proPreview = prefs.getBool(_prefsKey) ?? false;
    notifyListeners();
  }

  Future<void> setProPreview(bool enabled) async {
    if (_proPreview == enabled) return;
    _proPreview = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, enabled);
  }
}
