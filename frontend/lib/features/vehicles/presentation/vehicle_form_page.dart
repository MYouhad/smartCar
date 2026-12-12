import 'package:smartcar/features/home/presentation/widgets/app_drawer.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/theme/app_typography.dart';
import '../domain/vehicle.dart';
import 'vehicle_documents_page.dart';
import 'vehicle_form_art.dart';
import 'vehicle_images.dart';
import 'vehicle_provider.dart';
import 'vehicle_theme.dart';

class VehicleFormPage extends ConsumerStatefulWidget {
  const VehicleFormPage({super.key, this.vehicle, this.documentAccountCheck});

  final Vehicle? vehicle;
  final bool Function()? documentAccountCheck;

  @override
  ConsumerState<VehicleFormPage> createState() => _VehicleFormPageState();
}

class _VehicleFormPageState extends ConsumerState<VehicleFormPage>
    with TickerProviderStateMixin {
  static const _letters = ['أ', 'ب', 'د', 'ه', 'و'];
  final _form = GlobalKey<FormState>();
  final _information = GlobalKey();
  late final _make = TextEditingController(text: widget.vehicle?.details.make);
  late final _model =
      TextEditingController(text: widget.vehicle?.details.model);
  late final _color =
      TextEditingController(text: widget.vehicle?.details.color);
  late final _year =
      TextEditingController(text: widget.vehicle?.details.year?.toString());
  late final _originalPlate = widget.vehicle?.details.registrationNumber ?? '';
  late final _plateParts = RegExp(
          r'^\s*(\d{1,5})\s*(?:\|\s*)?([A-Za-z\u0600-\u06ff])\s*(?:\|\s*)?(\d{1,2})\s*$')
      .firstMatch(_originalPlate);
  late final _serial = TextEditingController(text: _plateParts?.group(1));
  late String? _letter = _plateParts?.group(2);
  late final _region = TextEditingController(text: _plateParts?.group(3));
  late final _capacity = TextEditingController(
    text: widget.vehicle?.details.passengerCapacity.toString() ?? '4',
  );
  late bool _customCapacity =
      !const [2, 3, 4, 5, 6].contains(int.tryParse(_capacity.text));
  late Uint8List? _photo = widget.vehicle?.details.photo;
  late Uint8List? _registrationPhoto =
      widget.vehicle?.details.registrationPhoto;
  late VehicleType? _vehicleType = widget.vehicle?.vehicleType;
  late FuelType? _fuelType = widget.vehicle?.fuelType;
  late final _entry = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100));
  late final _shake = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 400));
  bool _saving = false;
  bool? _pickingRegistration;
  Vehicle? _saved;

  bool get _busy => _saving || _pickingRegistration != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _entry.value = 1;
    } else if (_entry.value == 0 && !_entry.isAnimating) {
      _entry.forward();
    }
  }

  @override
  void dispose() {
    for (final controller in [
      _make,
      _model,
      _color,
      _year,
      _serial,
      _region,
      _capacity
    ]) {
      controller.dispose();
    }
    _entry.dispose();
    _shake.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source, {required bool registration}) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() => _pickingRegistration = registration);
    try {
      final bytes = await ref.read(vehicleImagePickerProvider)(
        source,
        maxDimension: registration ? 2400 : 1600,
      );
      if (!mounted || bytes == null) return;
      setState(() {
        if (registration) {
          _registrationPhoto = bytes;
        } else {
          _photo = bytes;
        }
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Could not load this image. Try another photo.'),
      ));
    } finally {
      if (mounted) setState(() => _pickingRegistration = null);
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    if (!_form.currentState!.validate()) {
      final reduced = MediaQuery.disableAnimationsOf(context);
      if (!reduced) _shake.forward(from: 0);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _information.currentContext;
        if (mounted && target != null) {
          Scrollable.ensureVisible(target,
              duration:
                  reduced ? Duration.zero : const Duration(milliseconds: 350));
        }
      });
      return;
    }
    if (_vehicleType == null || _fuelType == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose the vehicle category and fuel type.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final input = (
        make: _make.text.trim(),
        model: _model.text.trim(),
        color: _color.text.trim(),
        year: int.tryParse(_year.text),
        registrationNumber: '${_serial.text} | $_letter | ${_region.text}',
        passengerCapacity: int.parse(_capacity.text.trim()),
        photo: _photo,
        registrationPhoto: _registrationPhoto,
      );
      final accountCheck = widget.documentAccountCheck;
      if (accountCheck != null) {
        final saved =
            await Navigator.of(context).push<Vehicle>(MaterialPageRoute(
          builder: (_) => VehicleDocumentsPage(
              vehicle: input,
              vehicleType: _vehicleType!,
              fuelType: _fuelType!,
              isCurrentAccount: accountCheck),
        ));
        if (!mounted) return;
        setState(() => _saving = false);
        if (saved != null && accountCheck()) {
          final messenger = ScaffoldMessenger.of(context);
          Navigator.pop(context, saved);
          messenger.showSnackBar(const SnackBar(
            content: Text('Vehicle submitted for review.'),
          ));
        }
        return;
      }
      final saved = await ref.read(vehiclesProvider.notifier).save(input,
          id: widget.vehicle?.id,
          vehicleType: _vehicleType,
          fuelType: _fuelType);
      if (mounted) setState(() => _saved = saved);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Could not save the vehicle. Please try again.'),
      ));
    }
  }

  Widget _reveal(int index, Widget child) {
    final start = index * 80 / 1100;
    final opacity = _entry.drive(CurveTween(
        curve:
            Interval(start, start + 700 / 1100, curve: Curves.easeOutCubic)));
    return FadeTransition(
      opacity: opacity,
      child: SlideTransition(
        position:
            opacity.drive(Tween(begin: const Offset(0, .06), end: Offset.zero)),
        child: child,
      ),
    );
  }

  Widget _field(String label, TextEditingController controller,
          {bool year = false, String? hint}) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 5),
          TextFormField(
            controller: controller,
            enabled: !_busy,
            textInputAction: TextInputAction.next,
            keyboardType: year ? TextInputType.number : TextInputType.text,
            inputFormatters: year
                ? [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4)
                  ]
                : null,
            decoration: InputDecoration(
              hintText: hint,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
            validator: (value) {
              final text = value?.trim() ?? '';
              if (year) {
                final number = int.tryParse(text);
                return text.isNotEmpty &&
                        (number == null ||
                            number < 1900 ||
                            number > DateTime.now().year + 1)
                    ? 'Enter a valid year.'
                    : null;
              }
              return text.isEmpty ? 'This field is required.' : null;
            },
          ),
        ],
      );

  Widget _plate() => FormField<String>(
        validator: (_) =>
            _serial.text.isEmpty || _letter == null || _region.text.isEmpty
                ? 'Enter the registration number, letter, and region code.'
                : null,
        builder: (field) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Immatriculation *',
                style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            InputDecorator(
              decoration: InputDecoration(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                errorMaxLines: 3,
                errorText: field.errorText,
              ),
              child: Row(
                textDirection: TextDirection.ltr,
                children: [
                  Expanded(
                      flex: 2,
                      child: _platePart(_serial, 'Number', '12345', 5)),
                  const Text('|'),
                  Expanded(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        key: const ValueKey('plate-letter'),
                        isExpanded: true,
                        alignment: Alignment.center,
                        iconSize: 14,
                        hint: Text('—',
                            textAlign: TextAlign.center,
                            style: AppTypography.labelMd),
                        value: _letter,
                        items: [
                          for (final letter in {
                            ..._letters,
                            if (_letter != null) _letter!
                          })
                            DropdownMenuItem(
                                value: letter,
                                child: Center(child: Text(letter))),
                        ],
                        onChanged: _busy
                            ? null
                            : (value) => setState(() => _letter = value),
                      ),
                    ),
                  ),
                  const Text('|'),
                  Expanded(child: _platePart(_region, 'Region code', '33', 2)),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _platePart(TextEditingController controller, String label, String hint,
          int limit) =>
      Semantics(
        label: label,
        child: TextField(
          key: ValueKey(label),
          controller: controller,
          enabled: !_busy,
          textAlign: TextAlign.center,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(limit)
          ],
          decoration: InputDecoration(
            hintText: hint,
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
          ),
        ),
      );

  Widget _places() {
    final selected = int.tryParse(_capacity.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InputDecorator(
          decoration: const InputDecoration(
            labelText: 'Number of seats *',
            contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              isExpanded: true,
              value: _customCapacity ? 0 : selected,
              items: [
                for (var count = 2; count <= 6; count++)
                  DropdownMenuItem(value: count, child: Text('$count places')),
                const DropdownMenuItem(value: 0, child: Text('Other capacity')),
              ],
              onChanged: _busy
                  ? null
                  : (count) {
                      if (count == null) return;
                      setState(() {
                        _customCapacity = count == 0;
                        if (count > 0) _capacity.text = '$count';
                      });
                    },
            ),
          ),
        ),
        if (_customCapacity) ...[
          const SizedBox(height: 8),
          TextFormField(
            controller: _capacity,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'Passenger seats'),
            validator: (value) => (int.tryParse(value ?? '') ?? 0) < 1
                ? 'Enter a whole number greater than zero.'
                : null,
          ),
        ],
      ],
    );
  }

  Widget _informationCard() => AnimatedBuilder(
        animation: _shake,
        builder: (context, child) => Transform.translate(
          offset: Offset(
              math.sin(_shake.value * math.pi * 4) * 6 * (1 - _shake.value), 0),
          child: child,
        ),
        child: Column(
          key: _information,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _field('Make *', _make, hint: 'Select'),
            const SizedBox(height: 6),
            _field('Model *', _model, hint: 'Clio 4'),
            const SizedBox(height: 8),
            DropdownButtonFormField<VehicleType>(
              value: _vehicleType,
              decoration:
                  const InputDecoration(labelText: 'Vehicle category *'),
              items: const [
                DropdownMenuItem(value: VehicleType.car, child: Text('Car')),
                DropdownMenuItem(
                    value: VehicleType.motorcycle, child: Text('Motorcycle')),
              ],
              onChanged: _busy
                  ? null
                  : (value) => setState(() {
                        _vehicleType = value;
                        if (value == VehicleType.motorcycle) {
                          _fuelType = FuelType.essence;
                        }
                      }),
            ),
            const SizedBox(height: 6),
            DropdownButtonFormField<FuelType>(
              value: _fuelType,
              decoration: const InputDecoration(labelText: 'Fuel type *'),
              items: [
                if (_vehicleType == VehicleType.car)
                  const DropdownMenuItem(
                      value: FuelType.diesel, child: Text('Diesel')),
                const DropdownMenuItem(
                    value: FuelType.essence, child: Text('Essence')),
              ],
              onChanged: _busy || _vehicleType == null
                  ? null
                  : (value) => setState(() => _fuelType = value),
            ),
            const SizedBox(height: 8),
            _field('Year', _year, year: true, hint: '2021'),
            const SizedBox(height: 6),
            _plate(),
            const SizedBox(height: 8),
            _field('Color *', _color),
            const SizedBox(height: 10),
            _places(),
          ],
        ),
      );

  Widget _registrationCard() {
    final photo = _registrationPhoto;
    final scanning = _pickingRegistration == true;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return _Section(
      child: AnimatedSwitcher(
        duration:
            reducedMotion ? Duration.zero : const Duration(milliseconds: 260),
        child: scanning
            ? const SizedBox(
                key: ValueKey('registration-scanning'),
                height: 110,
                width: double.infinity,
                child: VehicleScanFrame(),
              )
            : Column(
                key: const ValueKey('registration-actions'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.badge_outlined,
                          size: 24, color: driverText),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Vehicle registration',
                                style: TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 15)),
                            Text(
                              photo == null
                                  ? 'Take a photo of the document'
                                  : 'Image added',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: driverText.withValues(alpha: .72)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _PressScale(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 52),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            textStyle: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(fontSize: 12),
                          ),
                          onPressed: _busy
                              ? null
                              : () =>
                                  _pick(ImageSource.camera, registration: true),
                          child: Text(photo == null ? 'Scan' : 'Scan again'),
                        ),
                      ),
                    ],
                  ),
                  if (photo != null) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 124,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          VehicleImagePreview(
                              bytes: photo,
                              label: 'Vehicle registration',
                              expandable: true),
                          Positioned(
                            top: 6,
                            right: 6,
                            child: _RoundButton(
                              tooltip: 'Remove vehicle registration',
                              icon: Icons.delete_outline,
                              color: driverError,
                              action: _busy
                                  ? null
                                  : () =>
                                      setState(() => _registrationPhoto = null),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: _PressScale(
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                            textStyle: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(fontSize: 12)),
                        onPressed: _busy
                            ? null
                            : () =>
                                _pick(ImageSource.gallery, registration: true),
                        icon:
                            const Icon(Icons.photo_library_outlined, size: 17),
                        label: Text(photo == null
                            ? 'Choose from gallery'
                            : 'Replace from gallery'),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _vehiclePhotoCard() {
    final photo = _photo;
    final picking = _pickingRegistration == false;
    return _Section(
      title: 'Vehicle photo',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: photo == null ? 80 : 126,
            child: AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 260),
              child: switch (photo) {
                final image? => Stack(
                    key: ObjectKey(image),
                    fit: StackFit.expand,
                    children: [
                      VehicleImagePreview(
                          bytes: image,
                          label: 'Vehicle photo',
                          fit: BoxFit.cover),
                      Positioned(
                        top: 6,
                        right: 6,
                        child: _RoundButton(
                          tooltip: 'Remove vehicle photo',
                          icon: Icons.delete_outline,
                          color: driverError,
                          action: _busy
                              ? null
                              : () => setState(() => _photo = null),
                        ),
                      ),
                    ],
                  ),
                null => VehicleDashedFrame(
                    child: Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.photo_camera_outlined,
                            color: driverAccent),
                        const SizedBox(height: 6),
                        Text(
                            picking ? 'Preparing image…' : 'Add a clear photo'),
                      ]),
                    ),
                  ),
              },
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
                child: _MediaButton(
              icon: Icons.photo_camera_outlined,
              label: 'Take a photo',
              filled: true,
              action: _busy
                  ? null
                  : () => _pick(ImageSource.camera, registration: false),
            )),
            const SizedBox(width: 8),
            Expanded(
                child: _MediaButton(
              icon: Icons.photo_library_outlined,
              label: 'Gallery',
              action: _busy
                  ? null
                  : () => _pick(ImageSource.gallery, registration: false),
            )),
          ]),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.vehicle == null ? 'Add a vehicle' : 'Edit vehicle';
    final saved = _saved;
    return Theme(
      data: driverTheme(),
      child: PopScope(
        canPop: !_busy,
        child: Scaffold(
          drawer: const AppDrawer(),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 350),
                  child: saved == null
                      ? Stack(
                          children: [
                            Column(
                              children: [
                                Expanded(
                                  child: Form(
                                    key: _form,
                                    child: SingleChildScrollView(
                                      padding: const EdgeInsets.fromLTRB(
                                          driverPageMargin,
                                          16,
                                          driverPageMargin,
                                          8),
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Row(
                                              children: [
                                                _RoundButton(
                                                  tooltip: 'Back',
                                                  icon: Icons.chevron_left,
                                                  action: _busy
                                                      ? null
                                                      : () => Navigator.pop(
                                                          context),
                                                ),
                                                Expanded(
                                                    child: Center(
                                                        child:
                                                            DriverSectionHeader(
                                                                title))),
                                                const SizedBox(
                                                    width: 44,
                                                    child: DrawerButton()),
                                              ],
                                            ),
                                            if (widget.documentAccountCheck !=
                                                null) ...[
                                              const SizedBox(height: 8),
                                              Text(
                                                  'Step 1 of 2 · Vehicle details',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .labelLarge),
                                            ],
                                            const SizedBox(height: 14),
                                            if (widget.documentAccountCheck ==
                                                null) ...[
                                              _reveal(2, _registrationCard()),
                                              const SizedBox(height: 10),
                                            ],
                                            _reveal(3, _informationCard()),
                                            const SizedBox(height: 10),
                                            _reveal(4, _vehiclePhotoCard()),
                                          ]),
                                    ),
                                  ),
                                ),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.fromLTRB(
                                      driverPageMargin,
                                      16,
                                      driverPageMargin,
                                      driverSectionGap),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          driverSurface.withValues(alpha: 0),
                                          driverSurface
                                        ],
                                        stops: [
                                          0,
                                          .55
                                        ]),
                                  ),
                                  child: _PressScale(
                                    child: FilledButton(
                                      style: FilledButton.styleFrom(
                                          minimumSize: const Size(
                                              0, driverActionHeight)),
                                      onPressed: _busy ? null : _submit,
                                      child: _saving
                                          ? const SizedBox.square(
                                              dimension: 18,
                                              child: CircularProgressIndicator(
                                                  strokeWidth: 2))
                                          : Text(widget.documentAccountCheck !=
                                                  null
                                              ? 'Continue to documents'
                                              : widget.vehicle == null
                                                  ? 'Add vehicle'
                                                  : 'Save'),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        )
                      : Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const VehicleSaveCheck(),
                                  const SizedBox(height: 14),
                                  Text('Vehicle saved',
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge),
                                  const SizedBox(height: 8),
                                  Text(saved.name, textAlign: TextAlign.center),
                                  const SizedBox(height: 12),
                                  _PressScale(
                                    child: FilledButton(
                                      onPressed: () =>
                                          Navigator.pop(context, saved),
                                      child: const Text('Done'),
                                    ),
                                  ),
                                ]),
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.child, this.title});

  final Widget child;
  final String? title;

  @override
  Widget build(BuildContext context) => DriverCard(
        child: title == null
            ? child
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(title!,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 8),
                  child,
                ],
              ),
      );
}

class _MediaButton extends StatelessWidget {
  const _MediaButton(
      {required this.icon,
      required this.label,
      this.action,
      this.filled = false});

  final IconData icon;
  final String label;
  final VoidCallback? action;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final content = Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 18),
      const SizedBox(height: 3),
      Text(label, textAlign: TextAlign.center),
    ]);
    const padding = EdgeInsets.symmetric(horizontal: 6, vertical: 8);
    return _PressScale(
      child: filled
          ? FilledButton(
              onPressed: action,
              style: FilledButton.styleFrom(padding: padding),
              child: content,
            )
          : OutlinedButton(
              onPressed: action,
              style: OutlinedButton.styleFrom(padding: padding),
              child: content,
            ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton(
      {required this.tooltip,
      required this.icon,
      this.action,
      this.color = driverText});

  final String tooltip;
  final IconData icon;
  final VoidCallback? action;
  final Color color;

  @override
  Widget build(BuildContext context) => _PressScale(
        child: IconButton(
          onPressed: action,
          tooltip: tooltip,
          style: IconButton.styleFrom(
              backgroundColor: driverSurface,
              foregroundColor: color,
              side: const BorderSide(color: driverOutline)),
          icon: Icon(icon),
        ),
      );
}

class _PressScale extends StatefulWidget {
  const _PressScale({required this.child});

  final Widget child;

  @override
  State<_PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<_PressScale> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => setState(() => _pressed = true),
        onPointerUp: (_) => setState(() => _pressed = false),
        onPointerCancel: (_) => setState(() => _pressed = false),
        child: AnimatedScale(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 150),
          scale: _pressed ? .97 : 1,
          child: widget.child,
        ),
      );
}
