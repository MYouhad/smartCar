import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show listEquals;

import '../domain/vehicle.dart';

class ApiVehicleRepository implements VehicleRepository {
  ApiVehicleRepository(this._dio, this._getIdToken);

  final Dio _dio;
  final Future<String?> Function() _getIdToken;

  Future<Options> _authorization() async {
    final token = await _getIdToken();
    if (token == null || token.isEmpty) {
      throw StateError('Sign in again to access your vehicles.');
    }
    return Options(headers: {'Authorization': 'Bearer $token'});
  }

  String _vehiclePath(String id) => '/vehicles/${Uri.encodeComponent(id)}';

  @override
  Future<List<Vehicle>> list() async {
    final response = await _dio.get<List<dynamic>>('/vehicles',
        options: await _authorization());
    return response.data!
        .map((value) => _decode(value as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Vehicle> getById(String id) async {
    final response = await _dio.get<Map<String, dynamic>>(
      _vehiclePath(id),
      options: await _authorization(),
    );
    return _decode(response.data!);
  }

  @override
  Future<Vehicle> save(VehicleInput details,
      {String? id,
      VehicleType? vehicleType,
      FuelType? fuelType,
      Map<VehicleDocumentKind, Uint8List> documents = const {}}) async {
    if (id != null && documents.isNotEmpty) {
      throw ArgumentError(
          'Documents can only be uploaded when adding a vehicle.');
    }
    final fields = <String, Object?>{
      'make': details.make,
      'model': details.model,
      'color': details.color,
      'year': details.year,
      'registrationNumber': details.registrationNumber,
      'passengerCapacity': details.passengerCapacity,
      if (vehicleType != null) 'vehicleType': vehicleType.name.toUpperCase(),
      if (fuelType != null) 'fuelType': fuelType.name.toUpperCase(),
      if (id != null && details.photo == null) 'removePhoto': true,
      if (id != null && details.registrationPhoto == null)
        'removeRegistrationPhoto': true,
    };
    final photo = details.photo;
    final registration = details.registrationPhoto;
    final Object payload;
    if (photo == null && registration == null && documents.isEmpty) {
      payload = fields;
    } else {
      payload = FormData.fromMap({
        ...fields,
        'year': details.year?.toString() ?? '',
        if (photo != null) 'photo': _imageFile(photo),
        for (final entry in documents.entries)
          entry.key.name: _imageFile(entry.value),
        if (registration != null) 'registrationPhoto': _imageFile(registration),
      });
    }
    final options = await _authorization();
    final response = id == null
        ? await _dio.post<Map<String, dynamic>>('/vehicles',
            data: payload, options: options)
        : await _dio.patch<Map<String, dynamic>>(_vehiclePath(id),
            data: payload, options: options);
    return _decode(response.data!);
  }

  @override
  Future<Uint8List> readDocument(String id, VehicleDocumentKind kind) async {
    final options = await _authorization();
    final response = await _dio.get<Uint8List>(
      '${_vehiclePath(id)}/documents/${kind.name}',
      options: options.copyWith(responseType: ResponseType.bytes),
    );
    return response.data!;
  }

  @override
  Future<void> delete(String id) async {
    await _dio.delete<void>(_vehiclePath(id), options: await _authorization());
  }

  static Vehicle _decode(Map<String, dynamic> value) => Vehicle(
        id: value['id'] as String,
        verificationStatus: switch (value['verificationStatus']) {
          'PENDING' => VehicleVerificationStatus.pending,
          'APPROVED' => VehicleVerificationStatus.approved,
          'REJECTED' => VehicleVerificationStatus.rejected,
          _ => null,
        },
        rejectionReason: value['rejectionReason'] as String?,
        vehicleType: switch (value['vehicleType']) {
          'CAR' => VehicleType.car,
          'MOTORCYCLE' => VehicleType.motorcycle,
          _ => null,
        },
        fuelType: switch (value['fuelType']) {
          'DIESEL' => FuelType.diesel,
          'ESSENCE' => FuelType.essence,
          _ => null,
        },
        documentKinds: VehicleDocumentKind.values.where((kind) {
          final kinds = value['documentKinds'];
          return kinds is List && kinds.contains(kind.name);
        }).toList(),
        details: (
          make: value['make'] as String,
          model: value['model'] as String,
          color: value['color'] as String,
          year: value['year'] as int?,
          registrationNumber: value['registrationNumber'] as String,
          passengerCapacity: value['passengerCapacity'] as int,
          photo: _decodeImage(value['photo'] as String?),
          registrationPhoto:
              _decodeImage(value['registrationPhoto'] as String?),
        ),
      );

  static Uint8List? _decodeImage(String? encoded) =>
      encoded == null ? null : base64Decode(encoded);

  static MultipartFile _imageFile(Uint8List bytes) {
    if (bytes.length > 2 * 1024 * 1024) {
      throw const FormatException('Image must be 2 MiB or smaller.');
    }
    final String subtype;
    if (listEquals(bytes.take(3).toList(), const [255, 216, 255])) {
      subtype = 'jpeg';
    } else if (listEquals(
        bytes.take(8).toList(), const [137, 80, 78, 71, 13, 10, 26, 10])) {
      subtype = 'png';
    } else if (bytes.length >= 12 &&
        String.fromCharCodes(bytes.take(4)) == 'RIFF' &&
        String.fromCharCodes(bytes.skip(8).take(4)) == 'WEBP') {
      subtype = 'webp';
    } else {
      throw const FormatException('Choose a JPEG, PNG, or WebP image.');
    }
    return MultipartFile.fromBytes(bytes,
        filename: 'vehicle.$subtype',
        contentType: DioMediaType('image', subtype));
  }
}
