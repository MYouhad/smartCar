import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../shared/widgets/smartcar_logo.dart';
import '../../../onboarding/presentation/pages/onboarding_page.dart';
import '../../../authentication/presentation/providers/auth_provider.dart';
import '../../../university_verification/presentation/pages/university_verification_page.dart';
import '../../../driver/presentation/pages/driver_home_page.dart';
import '../../../reservations/presentation/pages/passenger_dashboard_view.dart';
import '../widgets/smartcar_sidebar.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  bool _gateDialogOpen = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      await ref.read(authProvider.notifier).refreshProfile();
      if (mounted) _checkVerificationGate();
    });
  }

  Future<void> _disconnect() async {
    await ref.read(authProvider.notifier).signOut();
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const OnboardingPage()),
      (_) => false,
    );
  }

  Future<void> _checkVerificationGate() async {
    final user = ref.read(authProvider).user;
    if (!mounted || user == null || user.isUniversityVerified || _gateDialogOpen) {
      return;
    }
    _gateDialogOpen = true;
    final status = user.verificationStatus.toUpperCase();
    final isPending = status == 'PENDING';
    final isRejected = status == 'REJECTED' || status == 'DECLINED';

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text(
            isPending
                ? 'Compte en cours de vérification'
                : isRejected
                    ? 'Vérification refusée'
                    : 'Vérification requise',
          ),
          content: Text(
            isPending
                ? 'Votre demande de vérification a été soumise. Notre équipe Support examine actuellement votre dossier. Vous pourrez accéder à SmartCar après approbation.'
                : isRejected
                    ? 'Votre demande de vérification a été refusée. Veuillez corriger vos informations et soumettre une nouvelle demande.'
                    : 'Vous devez vérifier votre identité universitaire avant d\'accéder aux fonctionnalités de SmartCar.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                _disconnect();
              },
              child: const Text('Se déconnecter'),
            ),
            if (isPending)
              FilledButton(
                onPressed: () async {
                  Navigator.of(dialogContext).pop();
                  await ref.read(authProvider.notifier).refreshProfile();
                  _gateDialogOpen = false;
                  if (mounted) _checkVerificationGate();
                },
                child: const Text('Actualiser'),
              )
            else
              FilledButton(
                onPressed: () async {
                  Navigator.of(dialogContext).pop();
                  await _verifyUniversity();
                  await ref.read(authProvider.notifier).refreshProfile();
                  _gateDialogOpen = false;
                  if (mounted) _checkVerificationGate();
                },
                child: Text(isRejected ? 'Corriger mes informations' : 'Vérifier mon compte'),
              ),
          ],
        ),
      ),
    );
    _gateDialogOpen = false;
  }

  Future<void> _verifyUniversity() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const UniversityVerificationPage(),
      ),
    );
  }

  Future<void> _switchMode() async {
    final user = ref.read(authProvider).user;
    if (user == null) return;

    if (user.activeMode == 'DRIVER') {
      final success =
          await ref.read(authProvider.notifier).switchMode('PASSENGER');
      if (!mounted) return;
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Passenger Mode activated')),
        );
      }
      return;
    }

    if (!user.isUniversityVerified) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('University verification required'),
          content: const Text(
            'Verify your university email before activating Driver Mode.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                await _verifyUniversity();
              },
              child: const Text('Verify university'),
            ),
          ],
        ),
      );
      return;
    }

    if (user.role == 'DRIVER' && user.driverProfile != null) {
      final success =
          await ref.read(authProvider.notifier).switchMode('DRIVER');
      if (!mounted) return;
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Driver Mode activated')),
        );
      }
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => _DriverActivationDialog(
        onSubmit: () async {
          Navigator.of(dialogContext).pop();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final user = authState.user;
    final isVerified = user?.isUniversityVerified == true;
    final isDriver = user?.activeMode == 'DRIVER';
    final isWideScreen = MediaQuery.sizeOf(context).width >= 900;
    final bodyContent = !isVerified
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.lock_outline_rounded, size: 48, color: AppColors.primary),
                        const SizedBox(height: 16),
                        Text(
                          user?.verificationStatus == 'PENDING'
                              ? 'Compte en attente de vérification'
                              : 'Vérification universitaire requise',
                          style: AppTypography.headlineSm,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          user?.verificationStatus == 'PENDING'
                              ? 'Votre dossier est en cours d\'examen par notre équipe Support. Aucune fonctionnalité n\'est accessible avant l\'approbation.'
                              : 'Veuillez vérifier votre compte pour accéder aux fonctionnalités de SmartCar.',
                          style: AppTypography.bodyMd,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                        if (user?.verificationStatus != 'PENDING')
                          FilledButton.icon(
                            onPressed: _verifyUniversity,
                            icon: const Icon(Icons.verified_user_outlined),
                            label: const Text('Vérifier mon compte'),
                          ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _disconnect,
                          icon: const Icon(Icons.logout),
                          label: const Text('Se déconnecter'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          )
        : isDriver
            ? DriverHomePage(
                key: ValueKey(user!.id),
                driverName: user.displayName,
                driverPhotoUrl: user.photoUrl,
              )
            : const PassengerDashboardView();

    return Scaffold(
      backgroundColor: AppColors.background,
      drawer: (!isVerified || isWideScreen)
          ? null
          : SmartCarSidebar(
              selectedLabel: 'profile',
              onSwitchMode: _switchMode,
            ),
      appBar: AppBar(
        automaticallyImplyLeading: !isWideScreen,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SmartCarLogo(
              variant: SmartCarLogoVariant.iconOnly,
              symbolSize: 28,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                isDriver ? 'Driver Dashboard' : 'Passenger Dashboard',
                style: AppTypography.headlineSm,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: isWideScreen
          ? Row(
              children: [
                SmartCarSidebar(
                  selectedLabel: 'profile',
                  isPersistent: true,
                  onSwitchMode: _switchMode,
                ),
                Expanded(child: bodyContent),
              ],
            )
          : bodyContent,
    );
  }
}

class _DriverActivationDialog extends ConsumerStatefulWidget {
  const _DriverActivationDialog({required this.onSubmit});

  final VoidCallback onSubmit;

  @override
  ConsumerState<_DriverActivationDialog> createState() =>
      _DriverActivationDialogState();
}

class _DriverActivationDialogState
    extends ConsumerState<_DriverActivationDialog> {
  final _formKey = GlobalKey<FormState>();
  final _licenseController = TextEditingController();
  final _brandController = TextEditingController();
  final _modelController = TextEditingController();
  final _registrationController = TextEditingController();
  final _seatsController = TextEditingController(text: '3');

  @override
  void dispose() {
    _licenseController.dispose();
    _brandController.dispose();
    _modelController.dispose();
    _registrationController.dispose();
    _seatsController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final success =
        await ref.read(authProvider.notifier).activateDriver({
      'drivingLicense': _licenseController.text,
      'vehicleBrand': _brandController.text,
      'vehicleModel': _modelController.text,
      'vehicleRegistration': _registrationController.text,
      'availableSeats': int.parse(_seatsController.text),
    });
    if (!mounted) return;
    if (success) {
      widget.onSubmit();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Driver Mode activated')),
      );
    } else {
      final message = ref.read(authProvider).errorMessage ??
          'Driver information could not be saved.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: AppColors.error),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = ref.watch(authProvider).isLoading;
    return AlertDialog(
      title: const Text('Activate Driver Mode'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _DriverField(
                controller: _licenseController,
                label: 'Driving license',
              ),
              _DriverField(
                controller: _brandController,
                label: 'Vehicle brand',
              ),
              _DriverField(
                controller: _modelController,
                label: 'Vehicle model',
              ),
              _DriverField(
                controller: _registrationController,
                label: 'Vehicle registration',
              ),
              _DriverField(
                controller: _seatsController,
                label: 'Available seats',
                keyboardType: TextInputType.number,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: isLoading ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: isLoading ? null : _submit,
          child: isLoading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Activate'),
        ),
      ],
    );
  }
}

class _DriverField extends StatelessWidget {
  const _DriverField({
    required this.controller,
    required this.label,
    this.keyboardType,
  });

  final TextEditingController controller;
  final String label;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        validator: (value) {
          if (value == null || value.trim().isEmpty) {
            return 'Required';
          }
          if (keyboardType == TextInputType.number) {
            final seats = int.tryParse(value);
            if (seats == null || seats < 1 || seats > 8) {
              return 'Enter 1 to 8 seats';
            }
          }
          return null;
        },
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }
}
