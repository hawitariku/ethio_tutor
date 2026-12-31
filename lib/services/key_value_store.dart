import 'package:shared_preferences/shared_preferences.dart';

/// A minimal persistence seam over string key/value storage.
///
/// Services depend on this interface rather than reaching for
/// `SharedPreferences.getInstance()` directly, which makes them unit-testable
/// with an in-memory fake and keeps a single place to swap the backend.
abstract class KeyValueStore {
  Future<String?> getString(String key);

  Future<void> setString(String key, String value);

  Future<void> remove(String key);
}

/// Default [KeyValueStore] backed by `SharedPreferences`.
class SharedPreferencesStore implements KeyValueStore {
  const SharedPreferencesStore();

  @override
  Future<String?> getString(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(key);
  }

  @override
  Future<void> setString(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
  }

  @override
  Future<void> remove(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }
}
