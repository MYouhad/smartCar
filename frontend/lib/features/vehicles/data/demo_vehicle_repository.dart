import 'dart:typed_data';

import '../domain/vehicle.dart';

/// In-memory fixtures for the standalone preview. Restarting resets changes.
class DemoVehicleRepository implements VehicleRepository {
  DemoVehicleRepository({Iterable<Vehicle> initialVehicles = samples})
      : _vehicles = {
          for (final vehicle in initialVehicles) vehicle.id: vehicle
        };

  static const samples = [
    Vehicle(
      id: 'dacia',
      details: (
        make: 'Dacia',
        model: 'Logan',
        color: 'Gray',
        year: null,
        registrationNumber: '12345 | A | 1',
        passengerCapacity: 4,
        photo: null,
        registrationPhoto: null,
      ),
      vehicleType: VehicleType.car,
      fuelType: FuelType.essence,
    ),
  ];

  final Map<String, Vehicle> _vehicles;
  int _nextId = 0;
  final _documents = <String, Map<VehicleDocumentKind, Uint8List>>{};

  @override
  Future<List<Vehicle>> list() async => List.unmodifiable(_vehicles.values);

  @override
  Future<Vehicle> getById(String id) async =>
      _vehicles[id] ?? (throw StateError('Vehicle not found.'));

  @override
  Future<Vehicle> save(VehicleInput details,
      {String? id,
      VehicleType? vehicleType,
      FuelType? fuelType,
      Map<VehicleDocumentKind, Uint8List> documents = const {}}) async {
    if (id != null && !_vehicles.containsKey(id)) {
      throw StateError('Vehicle not found.');
    }
    String newId;
    do {
      newId = 'demo-${_nextId++}';
    } while (_vehicles.containsKey(newId) && id == null);
    final previous = _vehicles[id];
    if (documents.isNotEmpty) _documents[id ?? newId] = Map.of(documents);
    final vehicle = Vehicle(
      id: id ?? newId,
      details: details,
      vehicleType: vehicleType ?? previous?.vehicleType,
      fuelType: fuelType ?? previous?.fuelType,
      verificationStatus: previous?.verificationStatus,
      rejectionReason: previous?.rejectionReason,
      documentKinds: List.unmodifiable(
          _documents[id ?? newId]?.keys ?? const <VehicleDocumentKind>[]),
    );
    _vehicles[vehicle.id] = vehicle;
    return vehicle;
  }

  @override
  Future<Uint8List> readDocument(String id, VehicleDocumentKind kind) async {
    final bytes = _documents[id]?[kind];
    if (bytes == null) throw StateError('Document indisponible.');
    return bytes;
  }

  @override
  Future<void> delete(String id) async {
    if (_vehicles.remove(id) == null) throw StateError('Vehicle not found.');
    _documents.remove(id);
  }
}
