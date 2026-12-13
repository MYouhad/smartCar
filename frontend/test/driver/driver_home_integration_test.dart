import 'package:smartcar/features/notifications/presentation/providers/notifications_provider.dart';
import 'dart:convert';
import 'package:smartcar/features/reservations/presentation/pages/ride_journey.dart';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/authentication/domain/entities/auth_user.dart';
import 'package:smartcar/features/authentication/presentation/providers/auth_provider.dart';
import 'package:smartcar/core/network/dio_client.dart';
import 'package:smartcar/features/trips/data/repositories/trip_repository_impl.dart';
import 'package:smartcar/features/trips/presentation/providers/trip_provider.dart';
import 'package:smartcar/features/driver/data/driver_reservation_repository.dart';
import 'package:smartcar/features/driver/presentation/pages/driver_home_page.dart';
import 'package:smartcar/features/driver/presentation/pages/driver_reservation_requests_page.dart';
import 'package:smartcar/features/home/presentation/pages/home_page.dart';
import 'package:smartcar/features/trips/presentation/pages/active_trip_page.dart';
import 'package:smartcar/features/trips/presentation/pages/my_trips_page.dart';
import 'package:smartcar/features/trips/presentation/pages/publish_trip_page.dart';
import 'package:smartcar/features/vehicles/data/api_vehicle_repository.dart';
import 'package:smartcar/features/vehicles/domain/vehicle.dart';
import 'package:smartcar/features/vehicles/presentation/vehicle_provider.dart';
import 'package:smartcar/features/vehicles/presentation/vehicle_form_page.dart';
import 'package:smartcar/features/vehicles/presentation/vehicle_images.dart';
import 'package:smartcar/features/vehicles/presentation/vehicles_page.dart';

class TestAuthNotifier extends AuthNotifier {
  TestAuthNotifier() {
    switchMode('PASSENGER');
  }

  Map<String, dynamic>? activation;
  void requireActivation() {
    state = const AuthState(
      user: AuthUser(
        id: 'driver-one',
        email: 'driver@example.com',
        displayName: 'Salma Test',
        isUniversityVerified: true,
      ),
    );
  }

  @override
  Future<bool> activateDriver(Map<String, dynamic> driverProfile) async {
    activation = driverProfile;
    return switchMode('DRIVER');
  }

  @override
  Future<bool> refreshProfile() async => true;

  @override
  Future<bool> switchMode(String activeMode) async {
    state = AuthState(
      user: AuthUser(
        id: 'driver-one',
        email: 'driver@example.com',
        displayName: 'Salma Test',
        role: 'DRIVER',
        driverProfile: const {},
        isUniversityVerified: true,
        activeMode: activeMode,
      ),
    );
    return true;
  }
}

void main() {
  testWidgets(
      'opens Driver routes from the signed-in home and returns to Passenger',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final auth = TestAuthNotifier();
    final dio = Dio();
    addTearDown(() => dio.close(force: true));
    final activeTrip = <String, dynamic>{
      'id': 'active-trip',
      'status': 'in_progress',
      'details': {
        'origin': 'Gare de test',
        'destination': 'Campus de test',
        'departureAt': DateTime.now()
            .subtract(const Duration(hours: 1))
            .toUtc()
            .toIso8601String(),
        'vehicleId': 'vehicle',
        'seats': 2,
      },
    };
    var hasVehicle = true;
    var submissionFails = true;
    var vehicleRequestFails = false;
    final vehicle = {
      'id': 'vehicle',
      'make': 'Renault',
      'model': 'Clio',
      'color': 'Blanche',
      'registrationNumber': '12345 | A | 1',
      'passengerCapacity': 4,
      'verificationStatus': 'APPROVED',
    };
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      if (options.path == '/reservations/driver/requests') {
        handler.reject(DioException.badResponse(
          statusCode: 404,
          requestOptions: options,
          response: Response(requestOptions: options, statusCode: 404),
        ));
        return;
      }
      if (options.path == '/vehicles' && vehicleRequestFails) {
        handler.reject(DioException(requestOptions: options));
        return;
      }
      if (options.path == '/vehicles' && options.method == 'POST') {
        expect(
            (options.data as FormData).files.map((entry) => entry.key),
            unorderedEquals([
              'registrationFront',
              'registrationBack',
              'licenseFront',
              'licenseBack',
              'insurance'
            ]));
        if (submissionFails) {
          handler.reject(DioException(requestOptions: options));
          return;
        }
        hasVehicle = true;
        handler.resolve(Response(requestOptions: options, data: vehicle));
        return;
      }
      final data = switch (options.path) {
        '/vehicles' => hasVehicle ? [vehicle] : <dynamic>[],
        '/trips' => [activeTrip],
        '/trips/active-trip' => activeTrip,
        '/trips/active-trip/complete' => activeTrip..['status'] = 'completed',
        _ => throw StateError('Unexpected endpoint: ${options.path}'),
      };
      handler.resolve(Response(requestOptions: options, data: data));
    }));
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith((ref) => auth),
        notificationRuntimeProvider
            .overrideWith((ref) => NotificationRuntime(ref)),
        vehicleImagePickerProvider.overrideWithValue(
            (source, {required maxDimension}) async => base64Decode(
                'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jFFcAAAAASUVORK5CYII=')),
        driverApiDioProvider.overrideWithValue(dio),
        apiDriverReservationRepositoryProvider.overrideWithValue(
          ApiDriverReservationRepository.withToken(
              dio, () async => 'test-token'),
        ),
        tripRepositoryProvider.overrideWithValue(
          ApiTripRepository(dio, () async => 'test-token'),
        ),
        vehicleRepositoryProvider.overrideWithValue(
          ApiVehicleRepository(dio, () async => 'test-token'),
        ),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: const HomePage(),
      ),
    ));
    await tester.pumpAndSettle();

    Future<void> switchMode(String label) async {
      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    }

    expect(find.text('Bonjour, Salma'), findsOneWidget);
    expect(find.byIcon(Icons.menu), findsOneWidget);
    Navigator.of(tester.element(find.byType(HomePage))).push(
      MaterialPageRoute<void>(
          builder: (_) => const RideJourney(destination: '')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tarification du trajet'), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
    await switchMode('Switch to Driver Mode');
    expect(find.byType(RideJourney), findsNothing);
    expect(find.byType(DriverHomePage), findsOneWidget);
    expect(find.textContaining('Salam,'), findsNothing);
    expect(find.text('Marrakech Train Station'), findsNothing);

    final vehicleCount = find.text('1 vehicle');
    await tester.ensureVisible(vehicleCount);
    await tester.tap(vehicleCount);
    await tester.pumpAndSettle();
    expect(find.byType(VehiclesPage), findsOneWidget);
    expect(find.text('Dacia Logan'), findsNothing);
    expect(find.text('Renault Clio'), findsOneWidget);
    expect(find.text('Demo · temporary data'), findsNothing);
    Navigator.of(tester.element(find.byType(VehiclesPage))).pop();
    await tester.pumpAndSettle();

    final activeMetric = find.text('In progress').first;
    await tester.ensureVisible(activeMetric);
    await tester.tap(activeMetric);
    await tester.pumpAndSettle();
    expect(find.byType(ActiveTripPage), findsOneWidget);
    await tester.tap(find.byTooltip('Back to dashboard'));
    await tester.pumpAndSettle();

    final openTrip = find.text('View trip');
    await tester.ensureVisible(openTrip);
    await tester.tap(openTrip);
    await tester.pumpAndSettle();
    final completeTrip = find.text('Complete trip');
    await tester.ensureVisible(completeTrip);
    await tester.tap(completeTrip);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmer la fin du trajet'));
    await tester.pumpAndSettle();
    expect(find.byType(ActiveTripPage), findsNothing);
    await tester.tap(find.byTooltip('Back to dashboard'));
    await tester.pumpAndSettle();

    final historyMetric = find.text('Completed');
    await tester.ensureVisible(historyMetric);
    await tester.tap(historyMetric);
    await tester.pumpAndSettle();
    expect(tester.widget<MyTripsPage>(find.byType(MyTripsPage)).showHistory,
        isTrue);
    expect(find.text('Gare de test'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    final dashboardScroll = tester.widget<SingleChildScrollView>(
      find
          .descendant(
            of: find.byType(DriverHomePage),
            matching: find.byType(SingleChildScrollView),
          )
          .first,
    );
    expect(dashboardScroll.controller!.offset, 0);

    await tester.tap(find.byTooltip('Publish a trip'));
    await tester.pumpAndSettle();
    expect(find.byType(PublishTripPage), findsOneWidget);
    Navigator.of(tester.element(find.byType(PublishTripPage))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Trips'));
    await tester.pumpAndSettle();
    expect(find.byType(MyTripsPage), findsOneWidget);
    Navigator.of(tester.element(find.byType(MyTripsPage))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(tester.widget<MyTripsPage>(find.byType(MyTripsPage)).showHistory,
        isTrue);
    expect(find.text('Publish a trip'), findsNothing);
    expect(find.text('Tous'), findsOneWidget);
    Navigator.of(tester.element(find.byType(MyTripsPage))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Demandes'));
    await tester.pumpAndSettle();
    expect(find.byType(DriverReservationRequestsPage), findsOneWidget);
    expect(find.text('Demandes indisponibles'), findsOneWidget);
    expect(find.text('You’re all caught up'), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await switchMode('Switch to Passenger Mode');
    expect(find.text('Bonjour, Salma'), findsOneWidget);
    expect(find.byType(DriverHomePage), findsNothing);
    auth.requireActivation();
    vehicleRequestFails = true;
    await tester.pumpAndSettle();
    await switchMode('Switch to Driver Mode');
    expect(find.byType(VehicleFormPage), findsNothing);
    expect(auth.activation, isNull);

    vehicleRequestFails = false;
    await switchMode('Switch to Driver Mode');
    expect(auth.activation?['vehicleId'], 'vehicle');
    expect(find.byType(DriverHomePage), findsOneWidget);

    await switchMode('Switch to Passenger Mode');
    auth.requireActivation();
    auth.activation = null;
    hasVehicle = false;
    await tester.pumpAndSettle();
    await switchMode('Switch to Driver Mode');
    expect(find.byType(VehicleFormPage), findsOneWidget);
    expect(auth.activation, isNull);
    for (final (index, value) in ['Renault', 'Clio', '2021', 'Bleue'].indexed) {
      final field = find.byType(TextFormField).at(index);
      await tester.ensureVisible(field);
      await tester.enterText(field, value);
    }
    await tester.enterText(find.byKey(const ValueKey('Number')), '12345');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final plateLetter = find.byKey(const ValueKey('plate-letter'));
    await tester.ensureVisible(plateLetter);
    await tester.tap(plateLetter);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ب').last);
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.enterText(find.byKey(const ValueKey('Region code')), '33');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue to documents'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit for review'));
    await tester.pumpAndSettle();
    expect(find.text('Add all required documents before submitting.'),
        findsOneWidget);
    for (final kind in VehicleDocumentKind.values
        .where((kind) => kind.requiredForSubmission)) {
      final panel = find.byKey(ValueKey(kind));
      await tester.scrollUntilVisible(panel, 120);
      final import = find.byTooltip('Upload · ${kind.label}');
      await tester.ensureVisible(import);
      await tester.tap(import);
      await tester.pumpAndSettle();
      expect(find.descendant(of: panel, matching: find.text('Document added')),
          findsOneWidget);
    }
    await tester.tap(find.text('Submit for review'));
    await tester.pumpAndSettle();
    expect(
        find.text(
            'Could not upload the documents. Your images are still here; please try again.'),
        findsOneWidget);
    expect(auth.activation, isNull);

    submissionFails = false;
    await tester.tap(find.text('Submit for review'));
    await tester.pumpAndSettle();
    expect(find.text('Vehicle documents'), findsNothing);
    expect(find.text('Vehicle submitted for review.'), findsOneWidget);
    expect(auth.activation?['vehicleId'], 'vehicle');
    expect(find.byType(DriverHomePage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
