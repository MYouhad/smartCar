import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme/app_colors.dart';
import '../../core/network/dio_client.dart';
import '../../core/services/firebase_auth_service.dart';

final _apiProvider = Provider((ref) => _RideRequestApi(
      ref.watch(driverApiDioProvider),
      FirebaseAuthService().getIdToken,
    ));

class _RideRequestApi {
  const _RideRequestApi(this.dio, this.getToken);

  final Dio dio;
  final Future<String?> Function() getToken;

  Future<Response<dynamic>> send(String method,
      {String action = '', Map<String, dynamic>? data}) async {
    final token = await getToken();
    if (token == null || token.isEmpty) {
      throw StateError('A signed-in account is required.');
    }
    return dio.request<dynamic>('/ride-requests$action',
        data: data,
        options: Options(
            method: method, headers: {'Authorization': 'Bearer $token'}));
  }
}

String _errorMessage(Object error) {
  final data = error is DioException ? error.response?.data : null;
  if (data is Map && data['error'] is String) return data['error'] as String;
  if (data is Map && data['error'] is List) {
    return (data['error'] as List).join('\n');
  }
  return 'Connection unavailable. Please try again.';
}

class PublishRideRequestPage extends ConsumerStatefulWidget {
  const PublishRideRequestPage({super.key});

  @override
  ConsumerState<PublishRideRequestPage> createState() =>
      _PublishRideRequestPageState();
}

class _PublishRideRequestPageState
    extends ConsumerState<PublishRideRequestPage> {
  final _form = GlobalKey<FormState>();
  final _origin = TextEditingController();
  final _destination = TextEditingController();
  final _seats = TextEditingController(text: '1');
  final _price = TextEditingController();
  DateTime? _departure;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final controller in [_origin, _destination, _seats, _price]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDeparture() async {
    final now = DateTime.now();
    final date = await showDatePicker(
        context: context,
        initialDate: _departure ?? now,
        firstDate: DateUtils.dateOnly(now),
        lastDate: DateTime(now.year + 2));
    if (!mounted || date == null) return;
    final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(_departure ?? now));
    if (!mounted || time == null) return;
    setState(() => _departure =
        DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  Future<void> _publish() async {
    if (!_form.currentState!.validate()) return;
    final departure = _departure;
    if (departure == null || !departure.isAfter(DateTime.now())) {
      setState(() => _error = 'Choose a future departure date and time.');
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      await ref.read(_apiProvider).send('POST', data: {
        'origin': _origin.text.trim(),
        'destination': _destination.text.trim(),
        'departureAt': departure.toUtc().toIso8601String(),
        'seats': int.parse(_seats.text.trim()),
        'contributionDh': int.parse(_price.text.trim()),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: const Text('Request a ride')),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              _place('Departure', _origin),
              _place('Destination', _destination),
              OutlinedButton.icon(
                onPressed: _saving ? null : _pickDeparture,
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(_departure == null
                    ? 'Choose departure date and time'
                    : DateFormat('dd MMM yyyy · HH:mm').format(_departure!)),
              ),
              _number('Seats', _seats, 1, 4294967295),
              _number('Proposed price per seat (DH)', _price, 0, 40),
              if (_error != null)
                Text(_error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _saving ? null : _publish,
                child: Text(_saving ? 'Publishing…' : 'Publish request'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _place(String label, TextEditingController controller) =>
      TextFormField(
        controller: controller,
        maxLength: 255,
        decoration: InputDecoration(labelText: label),
        validator: (value) =>
            value?.trim().isNotEmpty == true ? null : 'Required',
      );

  Widget _number(
          String label, TextEditingController controller, int min, int max) =>
      TextFormField(
        controller: controller,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: label),
        validator: (value) {
          final number = int.tryParse(value?.trim() ?? '');
          if (number == null || number < min || number > max) {
            return min == 0
                ? 'Enter a price from 0 to 40 DH.'
                : 'Enter a valid number of seats.';
          }
          return null;
        },
      );
}
