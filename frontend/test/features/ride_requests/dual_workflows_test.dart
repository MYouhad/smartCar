import 'package:flutter/services.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:dio/dio.dart';
import 'package:smartcar/features/trip_search/presentation/pages/trip_search_page.dart';
import 'package:smartcar/features/trip_search/presentation/providers/trip_search_provider.dart';
import 'package:smartcar/features/trip_search/domain/entities/search_trips.dart';
import 'package:smartcar/features/trip_search/domain/entities/passenger_search.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/home/presentation/widgets/passenger_ride_options.dart';
import 'package:smartcar/features/ride_requests/ride_requests.dart';
import 'package:smartcar/features/ride_requests/widgets/journey_location_field.dart';
import 'package:smartcar/features/maps/data/services/place_search_service.dart';
import 'package:smartcar/features/maps/domain/entities/map_location.dart';
import 'package:smartcar/features/maps/domain/entities/place_suggestion.dart';
import 'package:smartcar/features/maps/domain/entities/road_route.dart';

class TestRequests extends RideRequestApi {
  TestRequests() : super(Dio(), () async => 'test-token');
  final calls = <String>[];
  List<Map<String, dynamic>> rows = [];
  Map<String, dynamic>? submitted;
  Map<String, dynamic> createdRequest = {'id': 'request-created'};
  bool duplicate = false;
  bool fail = false;
  @override
  Future<Response<dynamic>> send(String method,
      {String action = '',
      Map<String, dynamic>? data,
      CancelToken? cancellation}) async {
    calls.add('$method $action');
    if (fail) throw DioException(requestOptions: RequestOptions(path: action));
    if (method == 'POST' && action.endsWith('/cancel')) {
      rows = [
        for (final row in rows) {...row, 'status': 'CANCELLED'}
      ];
    }
    if (method == 'POST' && action.isEmpty) {
      submitted = data;
      return Response(
          requestOptions: RequestOptions(path: action),
          data: duplicate
              ? {'duplicate': true, 'request': createdRequest}
              : createdRequest,
          statusCode: duplicate ? 200 : 201);
    }
    return Response(
        requestOptions: RequestOptions(path: action),
        data: rows,
        statusCode: 200);
  }
}

class TestPlaces extends PlaceSearchService {
  @override
  Future<List<PlaceSuggestion>> search(String query,
          {MapLocation? near,
          CancelToken? cancelToken,
          double? nearbyKm}) async =>
      [
        const PlaceSuggestion(
            name: 'University campus',
            address: 'Agadir',
            location: MapLocation(latitude: 30.4, longitude: -9.6),
            category: 'university',
            importance: 1,
            searchText: 'university campus')
      ];
}

Map<String, dynamic> requestRow() => {
      'id': 'request-a',
      'origin': 'Campus',
      'destination': 'Station',
      'departureAt':
          DateTime.now().add(const Duration(days: 1)).toUtc().toIso8601String(),
      'seats': 2,
      'contributionDh': 15,
      'status': 'PENDING',
      'passengerName': 'Test passenger',
      'notes': 'Campus gate'
    };
Future<void> open(WidgetTester tester, Widget page, TestRequests api) async {
  await tester.pumpWidget(ProviderScope(overrides: [
    rideRequestApiProvider.overrideWithValue(api),
    journeyPlaceSearchProvider.overrideWithValue(TestPlaces())
  ], child: MaterialApp(home: page)));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    if (const bool.fromEnvironment('SMARTCAR_CAPTURE_UI')) {
      final sdk = Platform.environment['FLUTTER_ROOT'];
      if (sdk != null) {
        final font = File([
          sdk,
          'bin',
          'cache',
          'artifacts',
          'material_fonts',
          'Roboto-Regular.ttf'
        ].join(Platform.pathSeparator));
        final icons = File([
          sdk,
          'bin',
          'cache',
          'artifacts',
          'material_fonts',
          'MaterialIcons-Regular.otf'
        ].join(Platform.pathSeparator));
        if (await icons.exists()) {
          await (FontLoader('MaterialIcons')
                ..addFont(Future.value(
                    ByteData.sublistView(await icons.readAsBytes()))))
              .load();
        }
        if (await font.exists()) {
          await (FontLoader('SnapshotRoboto')
                ..addFont(Future.value(
                    ByteData.sublistView(await font.readAsBytes()))))
              .load();
        }
      }
    }
  });
  for (final width in [320.0, 390.0, 768.0, 1440.0]) {
    testWidgets('home directions remain distinct at $width pixels',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var requested = 0, explored = 0;
      await tester.pumpWidget(MaterialApp(
          theme: ThemeData(
              fontFamily: const bool.fromEnvironment('SMARTCAR_CAPTURE_UI')
                  ? 'SnapshotRoboto'
                  : null),
          home: Scaffold(
              body: SingleChildScrollView(
                  child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: RepaintBoundary(
                          key: const ValueKey('options-capture'),
                          child: PassengerRideOptions(
                              onRequest: () => requested++,
                              onExplore: () => explored++)))))));
      await tester.tap(find.widgetWithText(OutlinedButton, 'Request a Ride'));
      await tester.tap(find.text('Search Trips'));
      expect(requested, 1);
      expect(explored, 1);
      expect(tester.takeException(), isNull);
      expect(find.byType(BottomNavigationBar), findsNothing);
      await tester.pumpAndSettle();
      if (const bool.fromEnvironment('SMARTCAR_CAPTURE_UI')) {
        await tester.runAsync(() async {
          final boundary = tester.renderObject<RenderRepaintBoundary>(
              find.byKey(const ValueKey('options-capture')));
          final image = await boundary.toImage(pixelRatio: 1);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(['../backend/.test-output/options-', width.toInt(), '.png']
                  .join())
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
    });
  }
  testWidgets('request form rejects unselected locations without publishing',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1200);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = TestRequests();
    await open(tester, const PublishRideRequestPage(), api);
    await tester.ensureVisible(find.text('Find a Driver'));
    await tester.tap(find.text('Find a Driver'));
    await tester.pumpAndSettle();
    expect(find.text('Select a location from the results or map.'),
        findsNWidgets(2));
    expect(api.calls, isEmpty);
    expect(find.text('Additional notes (optional)'), findsOneWidget);
  });
  testWidgets(
      'Search a Trip loads the existing driver-trip endpoint without publishing',
      (tester) async {
    final api = TestRequests();
    var searches = 0;
    await tester.pumpWidget(ProviderScope(overrides: [
      rideRequestApiProvider.overrideWithValue(api),
      tripSearchProvider.overrideWith((ref, filter) async {
        searches++;
        expect(filter.minSeats, 1);
        return const TripSearchPageResult(
            items: [],
            pagination: TripSearchPagination(
                page: 1, limit: 50, total: 0, totalPages: 0));
      }),
    ], child: const MaterialApp(home: PassengerSearchResults())));
    await tester.pumpAndSettle();
    expect(searches, 1);
    expect(find.text('Trips published by drivers'), findsOneWidget);
    expect(find.text('Search a Trip'), findsOneWidget);
    expect(api.calls, isEmpty);
  });
  for (final size in [const Size(320, 640), const Size(390, 844)]) {
    testWidgets(
        'no-rides dialog fits small screens and the keyboard at ${size.width}',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      const search = PassengerSearch(
          origin: MapLocation(latitude: 30.4, longitude: -9.6),
          destination: PlaceSuggestion(
              name: 'Fac De Sciences',
              address: 'Agadir',
              location: MapLocation(latitude: 30.42, longitude: -9.62),
              category: 'university',
              importance: 1,
              searchText: 'fac de sciences'),
          route: RoadRoute(
              distanceMeters: 800,
              distanceKm: .8,
              durationSeconds: 120,
              durationMinutes: 2,
              points: [
                MapLocation(latitude: 30.4, longitude: -9.6),
                MapLocation(latitude: 30.42, longitude: -9.62)
              ]),
          userId: 'passenger');
      await tester.pumpWidget(ProviderScope(
          overrides: [
            tripSearchProvider.overrideWith((ref, filter) async =>
                const TripSearchPageResult(
                    items: [],
                    pagination: TripSearchPagination(
                        page: 1, limit: 50, total: 0, totalPages: 0)))
          ],
          child: MaterialApp(
              theme: ThemeData(
                  fontFamily: const bool.fromEnvironment('SMARTCAR_CAPTURE_UI')
                      ? 'SnapshotRoboto'
                      : null),
              home: PassengerSearchResults(search: search))));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
          find.text('Send Request to Drivers'), 120);
      await tester.tap(find.text('Send Request to Drivers'));
      await tester.pumpAndSettle();
      expect(find.text('No rides available yet'), findsOneWidget);
      expect(tester.takeException(), isNull);
      if (const bool.fromEnvironment('SMARTCAR_CAPTURE_UI')) {
        RenderObject object = tester.renderObject(find.byType(Dialog));
        while (object is! RenderRepaintBoundary && object.parent != null) {
          object = object.parent!;
        }
        final boundary = object as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File([
            '../backend/.test-output/no-rides-dialog-',
            size.width.toInt(),
            '.png'
          ].join())
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      final notes = find.byType(TextField).last;
      await tester.ensureVisible(notes);
      await tester.tap(notes);
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final submit =
          find.widgetWithText(FilledButton, 'Send Request to Drivers').last;
      expect(
          tester.getRect(submit).bottom, lessThanOrEqualTo(size.height - 260));
      expect(tester.widget<TextField>(notes).decoration!.fillColor,
          isNot(Colors.white));
      await tester.pumpWidget(const SizedBox());
    });
  }
  testWidgets('a no-match search confirms and publishes the selected journey',
      (tester) async {
    final api = TestRequests();
    final departure = DateTime.now().add(const Duration(days: 2));
    const search = PassengerSearch(
      origin: MapLocation(latitude: 30.4, longitude: -9.6),
      destination: PlaceSuggestion(
          name: 'Fac De Sciences',
          address: 'Agadir',
          location: MapLocation(latitude: 30.42, longitude: -9.62),
          category: 'university',
          importance: 1,
          searchText: 'fac de sciences'),
      route: RoadRoute(
        distanceMeters: 800,
        distanceKm: 0.8,
        durationSeconds: 120,
        durationMinutes: 2,
        points: [
          MapLocation(latitude: 30.4, longitude: -9.6),
          MapLocation(latitude: 30.42, longitude: -9.62),
        ],
      ),
      userId: 'passenger',
    );
    await tester.pumpWidget(ProviderScope(
        overrides: [
          rideRequestApiProvider.overrideWithValue(api),
          tripSearchProvider.overrideWith((ref, filter) async =>
              const TripSearchPageResult(
                  items: [],
                  pagination: TripSearchPagination(
                      page: 1, limit: 50, total: 0, totalPages: 0))),
        ],
        child: MaterialApp(
            home: PassengerSearchResults(
          search: search,
          departure: departure,
        ))));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Send Request to Drivers'));
    await tester.pumpAndSettle();
    expect(find.text('No rides available yet'), findsOneWidget);
    expect(find.text('Fac De Sciences'), findsOneWidget);
    await tester
        .tap(find.widgetWithText(FilledButton, 'Send Request to Drivers').last);
    await tester.pumpAndSettle();

    expect(api.submitted, isNotNull);
    expect(api.submitted, containsPair('origin', 'Current location'));
    expect(api.submitted, containsPair('destination', 'Fac De Sciences'));
    expect(api.submitted, containsPair('originLatitude', 30.4));
    expect(api.submitted, containsPair('destinationLongitude', -9.62));
    expect(api.submitted, containsPair('seats', 1));
    expect(api.submitted!['departureAt'], departure.toUtc().toIso8601String());
    expect(find.text('Request Sent Successfully!'), findsOneWidget);

    await tester.tap(find.text('View My Requests'));
    await tester.pumpAndSettle();
    expect(find.text('My Trip Requests'), findsOneWidget);
  });
  testWidgets(
      'trip filters only search driver trips and never publish an empty search',
      (tester) async {
    final api = TestRequests();
    await open(tester, const PublishRideRequestPage(exploreTrips: true), api);
    expect(find.text('Search a Trip'), findsOneWidget);
    expect(find.text('Find a Driver'), findsNothing);
    await tester.ensureVisible(find.text('Explore Trips'));
    await tester.tap(find.text('Explore Trips'));
    await tester.pumpAndSettle();
    expect(api.calls, isEmpty);
    expect(find.text('Additional notes (optional)'), findsNothing);
  });
  testWidgets('autocomplete stores a selected coordinate and editing clears it',
      (tester) async {
    PlaceSuggestion? selected;
    await tester.pumpWidget(ProviderScope(
        overrides: [journeyPlaceSearchProvider.overrideWithValue(TestPlaces())],
        child: MaterialApp(
            home: Scaffold(
                body: JourneyLocationField(
                    label: 'Pickup',
                    value: selected,
                    onChanged: (p) => selected = p)))));
    await tester.enterText(find.byType(TextFormField), 'University');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('University campus'));
    await tester.pumpAndSettle();
    expect(selected?.location.latitude, 30.4);
    await tester.enterText(find.byType(TextFormField), 'Another');
    expect(selected, isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
  testWidgets(
      'history cancellation requires confirmation and synchronizes status',
      (tester) async {
    final api = TestRequests()..rows = [requestRow()];
    await open(tester, const MyRideRequestsPage(), api);
    await tester.tap(find.text('Cancel request'));
    await tester.pumpAndSettle();
    expect(api.calls.where((c) => c.startsWith('POST')), isEmpty);
    await tester.tap(find.widgetWithText(FilledButton, 'Cancel request'));
    await tester.pumpAndSettle();
    expect(api.calls, contains('POST /request-a/cancel'));
    expect(find.text('Status: CANCELLED'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('history has retry and empty states', (tester) async {
    final api = TestRequests()..fail = true;
    await open(tester, const MyRideRequestsPage(), api);
    expect(find.textContaining('Tap to retry'), findsOneWidget);
    api.fail = false;
    await tester.tap(find.textContaining('Tap to retry'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No ride requests yet'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
      'legacy ASAP matching request opens full details without a date crash',
      (tester) async {
    final api = TestRequests()
      ..rows = [
        {...requestRow(), 'source': 'matching', 'departureAt': null}
      ];
    await open(
        tester,
        const Scaffold(
            body: SingleChildScrollView(child: DriverRideRequests())),
        api);
    await tester.tap(find.text('View details and route'));
    await tester.pumpAndSettle();
    expect(find.text('As soon as possible'), findsOneWidget);
    expect(find.text('Campus gate'), findsOneWidget);
    expect(find.text('Accept request'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
