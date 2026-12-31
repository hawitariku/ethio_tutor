import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ethio_tutor/models/daily_challenge.dart';
import 'package:ethio_tutor/services/challenge_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('watch() emits the current challenge, then every saved change',
      () async {
    final service = ChallengeService();
    addTearDown(service.dispose);

    final emitted = <DailyChallenge>[];
    final sub = service.watch().listen(emitted.add);
    addTearDown(sub.cancel);

    // Let the initial getDailyChallenge() resolve.
    await pumpEventQueue();
    expect(emitted, hasLength(1));
    expect(emitted.single.currentValue, 0);

    await service.updateProgress(emitted.single.type, 1);
    await pumpEventQueue();

    expect(emitted, hasLength(2));
    expect(emitted.last.currentValue, 1);
  });

  test('dispose() closes the update channel so watchers complete', () async {
    final service = ChallengeService();
    final done = service.watch().listen((_) {}).asFuture<void>();
    service.dispose();
    await done;
  });
}
