import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/trips/presentation/pages/trip_details_page.dart';

void main() {
  test('successful completion stops the local publisher after REST succeeds', () async {
    final order = <String>[];
    final result = await completeTripAndStopPublisher<String>(
      complete: () async { order.add('complete'); return 'completed'; },
      stopPublisher: () async { order.add('stop'); },
    );
    expect(result, 'completed');
    expect(order, ['complete', 'stop']);
  });

  test('failed completion keeps publishing', () async {
    var stopped = false;
    await expectLater(
      completeTripAndStopPublisher<void>(
        complete: () async => throw StateError('REST failed'),
        stopPublisher: () async { stopped = true; },
      ),
      throwsStateError,
    );
    expect(stopped, isFalse);
  });
}
