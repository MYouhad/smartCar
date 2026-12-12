import 'package:smartcar/features/home/presentation/widgets/app_drawer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../authentication/presentation/providers/auth_provider.dart';
import '../../../core/presentation/api_error_message.dart';
import '../data/demo_vehicle_repository.dart';
import '../domain/vehicle.dart';
import '../../../app/theme/app_colors.dart';
import 'vehicle_form_page.dart';
import 'vehicle_images.dart';
import 'vehicle_provider.dart';
import 'vehicle_theme.dart';

class VehiclesPage extends ConsumerWidget {
  const VehiclesPage({super.key, this.isDemo = false});

  final bool isDemo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vehicles = ref.watch(vehiclesProvider);
    final showDemoLabel =
        isDemo && ref.watch(vehicleRepositoryProvider) is DemoVehicleRepository;
    return Theme(
      data: driverTheme(),
      child: Builder(
        builder: (context) => Scaffold(
          drawer: const AppDrawer(),
          appBar: AppBar(
            leadingWidth: 96,
            leading: const DrawerNavigation(),
            centerTitle: true,
            title: const Text('My Vehicles'),
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (showDemoLabel)
                      const Padding(
                        padding: EdgeInsets.fromLTRB(
                            driverPageMargin, 0, driverPageMargin, 12),
                        child: Text('Demo · temporary data'),
                      ),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 220),
                        child: vehicles.when(
                          loading: () => const Center(
                            key: ValueKey('loading'),
                            child: CircularProgressIndicator(
                              semanticsLabel: 'Loading vehicles',
                            ),
                          ),
                          error: (error, stackTrace) => _ListMessage(
                            key: const ValueKey('error'),
                            icon: Icons.cloud_off_outlined,
                            title: 'Could not load your vehicles',
                            action: TextButton(
                              onPressed: () => ref.invalidate(vehiclesProvider),
                              child: const Text('Try again'),
                            ),
                          ),
                          data: (items) => items.isEmpty
                              ? const _ListMessage(
                                  key: ValueKey('empty'),
                                  icon: Icons.directions_car_outlined,
                                  title: 'No vehicles yet',
                                  description:
                                      'Add a vehicle to get ready for your next trip.',
                                )
                              : ListView.separated(
                                  key: const ValueKey('vehicles'),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: driverPageMargin),
                                  itemCount: items.length,
                                  separatorBuilder: (context, index) =>
                                      const SizedBox(height: 12),
                                  itemBuilder: (context, index) {
                                    final vehicle = items[index];
                                    void openDetails([_VehicleAction? action]) {
                                      Navigator.of(context)
                                          .push(MaterialPageRoute<void>(
                                        builder: (_) =>
                                            InheritedTheme.captureAll(
                                          context,
                                          _VehicleDetailsPage(
                                              vehicle: vehicle,
                                              initialAction: action),
                                        ),
                                      ));
                                    }

                                    return _VehicleCard(
                                      vehicle: vehicle,
                                      onTap: openDetails,
                                      onAction: openDetails,
                                    );
                                  },
                                ),
                        ),
                      ),
                    ),
                    if (vehicles.hasValue)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(driverPageMargin, 16,
                            driverPageMargin, driverSectionGap),
                        child: FilledButton.icon(
                          onPressed: () {
                            if (showDemoLabel) {
                              _openForm(context);
                              return;
                            }
                            final accountId = ref.read(authProvider).user?.id;
                            if (accountId == null) return;
                            _openForm(context,
                                documentAccountCheck: () =>
                                    ref.read(authProvider).user?.id ==
                                    accountId);
                          },
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Add a vehicle'),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<Vehicle?> _openForm(BuildContext context,
        {Vehicle? vehicle, bool Function()? documentAccountCheck}) =>
    Navigator.of(context).push<Vehicle>(
      MaterialPageRoute(
        builder: (_) => InheritedTheme.captureAll(
          context,
          VehicleFormPage(
              vehicle: vehicle, documentAccountCheck: documentAccountCheck),
        ),
      ),
    );

enum _VehicleAction { edit, delete }

class _VehicleCard extends StatelessWidget {
  const _VehicleCard({required this.vehicle, this.onTap, this.onAction});

  final Vehicle vehicle;
  final VoidCallback? onTap;
  final ValueChanged<_VehicleAction>? onAction;

  @override
  Widget build(BuildContext context) {
    final details = vehicle.details;
    final status = vehicle.verificationStatus;
    return DriverCard(
      onTap: onTap,
      padding: 12,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (onTap != null)
            SizedBox(
              height: details.photo == null ? 72 : 106,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: details.photo != null
                        ? Align(
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: .70,
                              heightFactor: 1,
                              child: VehicleImagePreview(
                                bytes: details.photo!,
                                label: 'Vehicle photo',
                                fit: BoxFit.cover,
                              ),
                            ),
                          )
                        : const ColoredBox(
                            color: driverSurface,
                            child: Center(
                                child: Icon(Icons.directions_car_outlined,
                                    size: 52, color: driverAccent)),
                          ),
                  ),
                  if (status != null)
                    Positioned(
                        top: 0,
                        right: 0,
                        child: _VehicleVerificationBadge(status: status)),
                ],
              ),
            ),
          if (onTap != null) const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(vehicle.name,
                        style: Theme.of(context).textTheme.titleMedium),
                    Text(
                        '${details.registrationNumber} · ${details.passengerCapacity} places',
                        style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
              if (onAction case final handleAction?)
                PopupMenuButton<_VehicleAction>(
                  tooltip: 'Vehicle actions',
                  icon: const Icon(Icons.more_horiz_rounded),
                  onSelected: handleAction,
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                        value: _VehicleAction.edit, child: Text('Edit')),
                    PopupMenuItem(
                        value: _VehicleAction.delete,
                        child: Text('Delete',
                            style: TextStyle(color: driverError))),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VehicleVerificationBadge extends StatelessWidget {
  const _VehicleVerificationBadge({required this.status});

  final VehicleVerificationStatus status;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (label, background, foreground) = switch (status) {
      VehicleVerificationStatus.pending => (
          'Pending review',
          colors.secondaryContainer,
          colors.onSecondaryContainer
        ),
      VehicleVerificationStatus.approved => (
          'Approved',
          Color.alphaBlend(
              AppColors.success.withValues(alpha: .18), Colors.white),
          driverText
        ),
      VehicleVerificationStatus.rejected => (
          'Declined',
          colors.errorContainer,
          colors.onErrorContainer
        ),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(label,
            style: Theme.of(context)
                .textTheme
                .labelSmall
                ?.copyWith(color: foreground)),
      ),
    );
  }
}

class _ListMessage extends StatelessWidget {
  const _ListMessage({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? description;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DriverIconTile(icon, size: 52),
              const SizedBox(height: 12),
              Text(title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge),
              if (description case final description?) ...[
                const SizedBox(height: 6),
                Text(description, textAlign: TextAlign.center),
              ],
              if (action case final action?) ...[
                const SizedBox(height: driverSectionGap),
                action,
              ],
            ],
          ),
        ),
      );
}

class _VehicleDetailsPage extends ConsumerStatefulWidget {
  const _VehicleDetailsPage({required this.vehicle, this.initialAction});

  final _VehicleAction? initialAction;

  final Vehicle vehicle;

  @override
  ConsumerState<_VehicleDetailsPage> createState() =>
      _VehicleDetailsPageState();
}

class _VehicleDetailsPageState extends ConsumerState<_VehicleDetailsPage> {
  late Vehicle _vehicle = widget.vehicle;
  bool _deleting = false;
  VehicleDocumentKind? _readingDocument;
  bool _loading = true;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  Future<void> _loadDetails() async {
    try {
      final vehicle =
          await ref.read(vehicleRepositoryProvider).getById(widget.vehicle.id);
      if (!mounted) return;
      setState(() {
        _vehicle = vehicle;
        _loading = false;
      });
      final action = widget.initialAction;
      if (action == _VehicleAction.edit) await _edit();
      if (action == _VehicleAction.delete) await _confirmDelete();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  Future<void> _openDocument(VehicleDocumentKind kind) async {
    if (_readingDocument != null) return;
    setState(() => _readingDocument = kind);
    try {
      final bytes = await ref
          .read(vehicleRepositoryProvider)
          .readDocument(_vehicle.id, kind);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(kind.label),
          content: SizedBox(
            width: 360,
            height: 320,
            child: VehicleImagePreview(bytes: bytes, label: kind.label),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Fermer'))
          ],
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not load this document.')),
        );
      }
    } finally {
      if (mounted) setState(() => _readingDocument = null);
    }
  }

  Future<void> _edit() async {
    final updated = await _openForm(context, vehicle: _vehicle);
    if (mounted && updated != null) setState(() => _vehicle = updated);
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this vehicle?'),
        content: Text('${_vehicle.name} will be removed from your list.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm deletion'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _deleting = true);
    try {
      await ref.read(vehiclesProvider.notifier).delete(_vehicle.id);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() => _deleting = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Could not delete the vehicle. Please try again.'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final details = _vehicle.details;
    final seats = details.passengerCapacity;
    return PopScope(
      canPop: !_deleting,
      child: Scaffold(
        drawer: const AppDrawer(),
        appBar: AppBar(
          leadingWidth: 96,
          leading: const DrawerNavigation(),
          centerTitle: true,
          title: const Text('Vehicle details'),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: _loading
                  ? const CircularProgressIndicator(
                      semanticsLabel: 'Loading vehicle')
                  : _loadFailed
                      ? _ListMessage(
                          icon: Icons.cloud_off_outlined,
                          title: 'Could not load this vehicle',
                          action: TextButton(
                            onPressed: () {
                              setState(() {
                                _loading = true;
                                _loadFailed = false;
                              });
                              _loadDetails();
                            },
                            child: const Text('Try again'),
                          ),
                        )
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(
                              driverPageMargin, 16, driverPageMargin, 24),
                          children: [
                            if (details.photo case final photo?) ...[
                              SizedBox(
                                height: 156,
                                child: VehicleImagePreview(
                                  bytes: photo,
                                  label: 'Vehicle photo',
                                  fit: BoxFit.cover,
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                            _VehicleCard(vehicle: _vehicle),
                            if (_vehicle.verificationStatus
                                case final status?) ...[
                              const SizedBox(height: driverSectionGap),
                              DriverCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Vehicle verification',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium),
                                    const SizedBox(height: 8),
                                    _VehicleVerificationBadge(status: status),
                                    if (status ==
                                            VehicleVerificationStatus
                                                .rejected &&
                                        _vehicle.rejectionReason
                                                ?.trim()
                                                .isNotEmpty ==
                                            true) ...[
                                      const SizedBox(height: 8),
                                      Text('Reason for decline',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelLarge),
                                      Text(
                                        apiDisplayText(
                                          _vehicle.rejectionReason,
                                          fallback:
                                              'The vehicle was not approved. Review the details and update your submission.',
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: driverSectionGap),
                            DriverCard(
                              padding: 12,
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final color = _VehicleCharacteristic(
                                    icon: Icons.palette_outlined,
                                    label: 'Color',
                                    value: details.color,
                                  );
                                  final capacity = _VehicleCharacteristic(
                                    icon: Icons.event_seat_outlined,
                                    label: 'Passenger capacity',
                                    value: seats == 1
                                        ? '1 place'
                                        : '$seats places',
                                  );
                                  if (constraints.maxWidth < 250 ||
                                      MediaQuery.textScalerOf(context)
                                              .scale(14) >
                                          18) {
                                    return Column(children: [
                                      color,
                                      const Divider(height: 16),
                                      capacity
                                    ]);
                                  }
                                  return Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(child: color),
                                      const SizedBox(width: 12),
                                      Expanded(child: capacity),
                                    ],
                                  );
                                },
                              ),
                            ),
                            if (_vehicle.documentKinds.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Text('Justificatifs',
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                            ],
                            for (final kind in _vehicle.documentKinds)
                              ListTile(
                                leading: const Icon(Icons.description_outlined),
                                title: Text(kind.label),
                                trailing: _readingDocument == kind
                                    ? const SizedBox.square(
                                        dimension: 20,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2))
                                    : const Icon(Icons.chevron_right),
                                onTap: _readingDocument == null
                                    ? () => _openDocument(kind)
                                    : null,
                              ),
                            if (details.registrationPhoto
                                case final registration?) ...[
                              const SizedBox(height: 12),
                              Padding(
                                padding:
                                    const EdgeInsets.only(left: 16, bottom: 8),
                                child: Text('Vehicle registration',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium),
                              ),
                              SizedBox(
                                height: 148,
                                child: VehicleImagePreview(
                                  bytes: registration,
                                  label: 'Vehicle registration',
                                  expandable: true,
                                ),
                              ),
                            ],
                            const SizedBox(height: 20),
                            FilledButton.icon(
                              onPressed: _deleting ? null : _edit,
                              icon: const Icon(Icons.edit_outlined),
                              label: const Text('Edit'),
                            ),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                  foregroundColor: driverError,
                                  side: const BorderSide(color: driverError)),
                              onPressed: _deleting ? null : _confirmDelete,
                              icon: const Icon(Icons.delete_outline),
                              label: Text(_deleting ? 'Deleting…' : 'Delete'),
                            ),
                          ],
                        ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VehicleCharacteristic extends StatelessWidget {
  const _VehicleCharacteristic(
      {required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        DriverIconTile(icon, size: 32),
        const SizedBox(width: 8),
        Expanded(
            child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: textTheme.bodySmall),
            Text(value, style: textTheme.labelLarge),
          ],
        )),
      ],
    );
  }
}
