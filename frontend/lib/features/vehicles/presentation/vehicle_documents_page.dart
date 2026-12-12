import 'package:smartcar/features/home/presentation/widgets/app_drawer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/theme/app_typography.dart';
import '../domain/vehicle.dart';
import 'vehicle_images.dart';
import 'vehicle_provider.dart';
import 'vehicle_theme.dart';

class VehicleDocumentsPage extends ConsumerStatefulWidget {
  const VehicleDocumentsPage({
    super.key,
    required this.vehicle,
    required this.vehicleType,
    required this.fuelType,
    required this.isCurrentAccount,
  });

  final VehicleInput vehicle;
  final VehicleType vehicleType;
  final FuelType fuelType;
  final bool Function() isCurrentAccount;

  @override
  ConsumerState<VehicleDocumentsPage> createState() =>
      _VehicleDocumentsPageState();
}

class _VehicleDocumentsPageState extends ConsumerState<VehicleDocumentsPage> {
  final _documents = <VehicleDocumentKind, Uint8List>{};
  VehicleDocumentKind? _picking;
  bool _sending = false;
  String? _error;

  bool get _busy => _sending || _picking != null;

  Future<void> _pick(VehicleDocumentKind kind, ImageSource source) async {
    if (_busy) return;
    setState(() {
      _picking = kind;
      _error = null;
    });
    try {
      final bytes = await ref.read(vehicleImagePickerProvider)(source,
          maxDimension: 2000);
      if (bytes == null || !mounted) return;
      if (bytes.lengthInBytes > 2 * 1024 * 1024) {
        setState(() => _error = 'Choose an image that is 2 MiB or smaller.');
      } else {
        setState(() => _documents[kind] = bytes);
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() => _error = error.code.toLowerCase().contains('access')
            ? 'Allow camera or photo access in your device settings.'
            : 'Could not load this image. Please try again.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not load this image. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _picking = null);
    }
  }

  Future<void> _send() async {
    if (_busy) return;
    if (!widget.isCurrentAccount()) {
      setState(
          () => _error = 'Your account changed. Return to the home screen.');
      return;
    }
    if (VehicleDocumentKind.values.any((kind) =>
        kind.requiredForSubmission && !_documents.containsKey(kind))) {
      setState(() => _error = 'Add all required documents before submitting.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final saved = await ref.read(vehiclesProvider.notifier).save(
            widget.vehicle,
            vehicleType: widget.vehicleType,
            fuelType: widget.fuelType,
            documents: Map.unmodifiable(_documents),
          );
      if (mounted && widget.isCurrentAccount()) {
        Navigator.pop(context, saved);
      } else if (mounted) {
        setState(
            () => _error = 'Your account changed. Return to the home screen.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'Could not upload the documents. Your images are still here; please try again.');
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _documentPair(
      String title, VehicleDocumentKind front, VehicleDocumentKind back) {
    return DriverCard(
      padding: 12,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppTypography.headlineSm),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _compactDocument(front, 'Recto')),
              const SizedBox(width: 8),
              Expanded(child: _compactDocument(back, 'Verso')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _compactDocument(VehicleDocumentKind kind, String title) {
    final bytes = _documents[kind];
    return Container(
      key: ValueKey(kind),
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 2),
      decoration: BoxDecoration(
        color: driverSurface,
        border: Border.all(color: driverOutline),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: AppTypography.labelMd),
          const SizedBox(height: 2),
          Text(
              bytes != null
                  ? 'Document added'
                  : kind.requiredForSubmission
                      ? 'Missing · required'
                      : 'If applicable',
              style: AppTypography.caption),
          if (_picking == kind) const LinearProgressIndicator(),
          if (bytes != null)
            SizedBox(
                height: 56,
                child: VehicleImagePreview(
                  bytes: bytes,
                  label: kind.label,
                  expandable: true,
                  fit: BoxFit.cover,
                )),
          Wrap(
            children: [
              IconButton(
                tooltip: 'Camera · ${kind.label}',
                visualDensity: VisualDensity.compact,
                onPressed: _busy ? null : () => _pick(kind, ImageSource.camera),
                icon: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.photo_camera_outlined,
                        color: driverAccent, size: 18),
                    Text('Camera', style: TextStyle(fontSize: 10))
                  ],
                ),
              ),
              IconButton(
                tooltip: bytes == null
                    ? 'Upload · ${kind.label}'
                    : 'Replace · ${kind.label}',
                visualDensity: VisualDensity.compact,
                onPressed:
                    _busy ? null : () => _pick(kind, ImageSource.gallery),
                icon: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.photo_library_outlined,
                        color: driverAccent, size: 18),
                    Text(bytes == null ? 'Upload' : 'Replace',
                        style: const TextStyle(fontSize: 10))
                  ],
                ),
              ),
              if (bytes != null)
                IconButton(
                  tooltip: 'Remove · ${kind.label}',
                  visualDensity: VisualDensity.compact,
                  onPressed: _busy
                      ? null
                      : () => setState(() => _documents.remove(kind)),
                  icon: const Icon(Icons.delete_outline,
                      color: driverError, size: 20),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      child: Theme(
        data: driverTheme(),
        child: Scaffold(
          drawer: const AppDrawer(),
          appBar: AppBar(
              leadingWidth: 96,
              leading: const DrawerNavigation(),
              title: const Text('Vehicle documents')),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(driverPageMargin),
              children: [
                Text('Step 2 of 2 · Documents',
                    style: AppTypography.headlineSm),
                const SizedBox(height: 4),
                Text('Take or upload a clear photo of each document.',
                    style: AppTypography.bodySm),
                const SizedBox(height: driverSectionGap),
                _documentPair(
                    'Vehicle registration',
                    VehicleDocumentKind.registrationFront,
                    VehicleDocumentKind.registrationBack),
                const SizedBox(height: driverSectionGap),
                _documentPair(
                    'Driver’s license',
                    VehicleDocumentKind.licenseFront,
                    VehicleDocumentKind.licenseBack),
                const SizedBox(height: driverSectionGap),
                for (final kind in [
                  VehicleDocumentKind.insurance,
                  VehicleDocumentKind.technicalInspection
                ]) ...[
                  _compactDocument(kind, kind.label),
                  const SizedBox(height: driverSectionGap),
                ],
              ],
            ),
          ),
          bottomNavigationBar: SafeArea(
            minimum: const EdgeInsets.all(driverPageMargin),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error case final message?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(message,
                        style: const TextStyle(color: driverError)),
                  ),
                if (_sending)
                  const LinearProgressIndicator(
                      semanticsLabel: 'Submitting documents'),
                FilledButton(
                  onPressed: _busy ? null : _send,
                  child: const Text('Submit for review'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
