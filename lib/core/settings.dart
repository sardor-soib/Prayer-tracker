import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// User settings, persisted in SharedPreferences. Listeners rebuild on any change.
class Settings extends ChangeNotifier {
  final SharedPreferences p;
  Settings(this.p);

  Future<void> _set(String k, Object? v) async {
    if (v == null) {
      await p.remove(k);
    } else if (v is bool) {
      await p.setBool(k, v);
    } else if (v is int) {
      await p.setInt(k, v);
    } else if (v is double) {
      await p.setDouble(k, v);
    } else {
      await p.setString(k, v as String);
    }
    notifyListeners();
  }

  bool get witr => p.getBool('witr') ?? true;
  Future<void> setWitr(bool v) => _set('witr', v);
  bool get qiyam => p.getBool('qiyam') ?? true;
  Future<void> setQiyam(bool v) => _set('qiyam', v);
  bool get female => p.getBool('female') ?? false;
  Future<void> setFemale(bool v) => _set('female', v);
  bool get reminders => p.getBool('reminders') ?? true;
  Future<void> setReminders(bool v) => _set('reminders', v);
  bool get remindersAsked => p.getBool('remindersAsked') ?? false;
  Future<void> setRemindersAsked(bool v) => _set('remindersAsked', v);
  int? get method => p.getInt('method');
  Future<void> setMethod(int? v) => _set('method', v);

  /// Custom method (Aladhan 99) angles; MWL-like defaults.
  double get fajrAngle => p.getDouble('fajrAngle') ?? 18;
  Future<void> setFajrAngle(double v) => _set('fajrAngle', v);
  double get ishaAngle => p.getDouble('ishaAngle') ?? 17;
  Future<void> setIshaAngle(double v) => _set('ishaAngle', v);
  int get school => p.getInt('school') ?? 1;
  Future<void> setSchool(int v) => _set('school', v);
  double? get lat => p.getDouble('lat');
  double? get lng => p.getDouble('lng');
  String? get city => p.getString('city');
  String? get country => p.getString('country');
  Future<void> setLocation({double? lat, double? lng, String? city, String? country}) async {
    for (final e in {'lat': lat, 'lng': lng, 'city': city, 'country': country}.entries) {
      await _set(e.key, e.value);
    }
  }

  String? get locale => p.getString('locale');
  Future<void> setLocale(String? v) => _set('locale', v);
  bool get setupDone => p.getBool('setupDone') ?? false;
  Future<void> setSetupDone(bool v) => _set('setupDone', v);
  bool get introSeen => p.getBool('introSeen') ?? false;
  Future<void> setIntroSeen(bool v) => _set('introSeen', v);
  String? get firstDay => p.getString('firstDay');
  Future<void> setFirstDay(String v) => _set('firstDay', v);
  String? lastChecked(String module) => p.getString('lastChecked.$module');
  Future<void> setLastChecked(String module, String date) => _set('lastChecked.$module', date);
}
