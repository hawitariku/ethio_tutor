import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ethio_tutor/models/achievement.dart';
import 'package:ethio_tutor/services/key_value_store.dart';
import 'package:ethio_tutor/services/progress_service.dart';

/// In-memory [KeyValueStore] so services can be exercised without the
/// SharedPreferences plugin.
class FakeKeyValueStore implements KeyValueStore {
  final Map<String, String> _values = {};

  @override
  Future<String?> getString(String key) async => _values[key];

  @override
  Future<void> setString(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    _values.remove(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the fake store round-trips and removes values', () async {
    final store = FakeKeyValueStore();

    await store.setString('k', 'v');
    expect(await store.getString('k'), 'v');

    await store.remove('k');
    expect(await store.getString('k'), isNull);
  });

  test('an injected fake store drives ProgressService hermetically', () async {
    final store = FakeKeyValueStore();
    final service = ProgressService(store: store);

    final unlocked = await service.completeLesson('am');
    expect(unlocked.map((a) => a.id), contains(Achievements.firstLesson.id));

    // The write went to the fake store and is readable by a fresh instance.
    final reloaded = await ProgressService(store: store).getProgress();
    expect(reloaded.lessonsCompleted, 1);
  });

  test('the SharedPreferences-backed store reads, writes and removes',
      () async {
    SharedPreferences.setMockInitialValues({});
    const store = SharedPreferencesStore();

    await store.setString('k', 'v');
    expect(await store.getString('k'), 'v');

    await store.remove('k');
    expect(await store.getString('k'), isNull);
  });
}
