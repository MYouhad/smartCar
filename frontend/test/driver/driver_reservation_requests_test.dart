import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartcar/features/trips/data/repositories/demo_trip_repository.dart';
import 'package:smartcar/features/trips/presentation/providers/trip_provider.dart';
import 'package:smartcar/features/driver/data/driver_reservation_repository.dart';
import 'package:smartcar/features/driver/presentation/pages/driver_home_page.dart';
import 'package:smartcar/features/driver/presentation/pages/driver_reservation_requests_page.dart';

DriverReservationRequest request(String name,
        {int seats = 1, double? rate = 15}) =>
    DriverReservationRequest(
      id: name,
      passengerName: name,
      pickup: 'Gare',
      departureAt: DateTime(2027, 1, 8, 8, 15),
      seats: seats,
      contributionDh: rate,
      isUniversityVerified: true,
    );

Future<void> openRequests(
  WidgetTester tester,
  DemoDriverReservationRepository repository, {
  bool fromDashboard = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 620);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final page = DriverReservationRequestsPage(repository: repository);
  await tester.pumpWidget(ProviderScope(
    overrides: [tripRepositoryProvider.overrideWithValue(DemoTripRepository())],
    child: MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: fromDashboard
          ? DriverHomePage(reservationRepository: repository)
          : page,
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the total for booked seats, including free requests',
      (tester) async {
    final repository = DemoDriverReservationRepository([
      request('Salma', seats: 2, rate: 15.67),
      request('Omar', seats: 2, rate: 0),
      request('Aya', seats: 2, rate: null),
    ]);
    await openRequests(tester, repository);
    expect(find.text('31.34 DH estimated\n15.67 DH / person'), findsOneWidget);

    for (final label in ['Free', 'Calculating']) {
      final accept = find.byTooltip('Accept request');
      await tester.ensureVisible(accept);
      await tester.tap(accept);
      await tester.pumpAndSettle();
      expect(find.text(label), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('right swipe accepts and left swipe requires confirmation',
      (tester) async {
    final repository =
        DemoDriverReservationRepository([request('Salma'), request('Omar')]);
    await openRequests(tester, repository);
    expect(find.text('Demandes (2)'), findsOneWidget);

    await tester.drag(find.text('Salma'), const Offset(55, 0));
    await tester.pumpAndSettle();
    expect(repository.requests.first.status, DriverReservationStatus.pending);

    await tester.drag(find.text('Salma'), const Offset(145, 0));
    await tester.pumpAndSettle();
    expect(repository.requests.first.status, DriverReservationStatus.accepted);
    expect(find.text('Demandes (1)'), findsOneWidget);

    await tester.drag(find.text('Omar'), const Offset(-145, 0));
    await tester.pumpAndSettle();
    expect(find.text('Decline this request?'), findsOneWidget);
    expect(repository.requests.last.status, DriverReservationStatus.pending);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Omar'), findsOneWidget);

    await tester.drag(find.text('Omar'), const Offset(-145, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm decline'));
    await tester.pumpAndSettle();
    expect(repository.requests.last.status, DriverReservationStatus.rejected);
    expect(repository.requests, hasLength(2));
    expect(find.text('No pending requests'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard opens requests and buttons share the decision flow',
      (tester) async {
    final repository =
        DemoDriverReservationRepository([request('Salma'), request('Omar')]);
    await openRequests(tester, repository, fromDashboard: true);
    await tester.tap(find.text('Demandes').last);
    await tester.pumpAndSettle();
    final details = find.text('View details');
    await tester.ensureVisible(details);
    await tester.tap(details);
    await tester.pumpAndSettle();
    expect(find.text('Pickup').last.hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('Close details'));
    await tester.pumpAndSettle();
    final accept = find.byTooltip('Accept request');
    await tester.ensureVisible(accept);
    await tester.tap(accept);
    await tester.pumpAndSettle();
    expect(repository.requests.first.status, DriverReservationStatus.accepted);

    await tester.ensureVisible(find.byTooltip('Decline request'));
    await tester.tap(find.byTooltip('Decline request'));
    await tester.pumpAndSettle();
    expect(repository.requests.last.status, DriverReservationStatus.pending);
    await tester.tap(find.text('Confirm decline'));
    await tester.pumpAndSettle();
    expect(await repository.listPending(), isEmpty);
    expect(find.byTooltip('Accept request'), findsNothing);
  });

  test('repository rejects a second decision and keeps the accepted request',
      () async {
    final repository = DemoDriverReservationRepository([request('Salma')]);
    await repository.decide('Salma', DriverReservationStatus.accepted);
    await expectLater(
      repository.decide('Salma', DriverReservationStatus.rejected),
      throwsStateError,
    );
    expect(repository.requests.single.status, DriverReservationStatus.accepted);
    expect(await repository.listPending(), isEmpty);
  });
}
