import 'dart:typed_data';

typedef VehicleInput = ({
  String make,
  String model,
  String color,
  int? year,
  String registrationNumber,
  int passengerCapacity,
  Uint8List? photo,
  Uint8List? registrationPhoto,
});

enum VehicleDocumentKind {
  registrationFront('Vehicle registration (front)'),
  registrationBack('Vehicle registration (back)'),
  licenseFront('Driver’s license (front)'),
  licenseBack('Driver’s license (back)'),
  insurance('Insurance certificate'),
  technicalInspection('Technical inspection');

  const VehicleDocumentKind(this.label);
  final String label;
  bool get requiredForSubmission => this != technicalInspection;
}

enum VehicleVerificationStatus { pending, approved, rejected }

enum VehicleType { car, motorcycle }

enum FuelType { diesel, essence }

class Vehicle {
  const Vehicle({
    required this.id,
    required this.details,
    this.verificationStatus,
    this.rejectionReason,
    this.documentKinds = const [],
    this.vehicleType,
    this.fuelType,
  });

  final String id;
  final VehicleInput details;
  final VehicleVerificationStatus? verificationStatus;
  final String? rejectionReason;
  final List<VehicleDocumentKind> documentKinds;
  final VehicleType? vehicleType;
  final FuelType? fuelType;

  String get name => '${details.make} ${details.model}';
}

abstract interface class VehicleRepository {
  Future<List<Vehicle>> list();
  Future<Vehicle> getById(String id);
  Future<Vehicle> save(VehicleInput details,
      {String? id,
      VehicleType? vehicleType,
      FuelType? fuelType,
      Map<VehicleDocumentKind, Uint8List> documents = const {}});
  Future<Uint8List> readDocument(String id, VehicleDocumentKind kind);
  Future<void> delete(String id);
}
