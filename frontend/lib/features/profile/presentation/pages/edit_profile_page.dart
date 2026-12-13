import 'package:smartcar/features/home/presentation/widgets/app_drawer.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/presentation/status_labels.dart';
import '../../../authentication/presentation/providers/auth_provider.dart';

class EditProfilePage extends ConsumerStatefulWidget {
  const EditProfilePage({super.key});

  @override
  ConsumerState<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends ConsumerState<EditProfilePage> {
  ImageProvider? _avatarImage(String? photoUrl) {
    if (photoUrl == null || photoUrl.trim().isEmpty) return null;
    final trimmed = photoUrl.trim();
    if (trimmed.startsWith('data:')) {
      return MemoryImage(base64Decode(trimmed.split(',').last));
    }
    return NetworkImage(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final user = authState.user;

    final fullName = user?.displayName?.trim().isNotEmpty == true
        ? user!.displayName!.trim()
        : 'SmartCar Student';
    final email = user?.email ?? '';
    final isVerified = (user?.isUniversityVerified ?? false) ||
        (user?.isVerifiedStudent ?? false);
    final isDriver = user?.activeMode == 'DRIVER';
    final driverProfile = user?.driverProfile;
    final avatar = _avatarImage(user?.photoUrl);
    final initial = fullName.isNotEmpty ? fullName[0].toUpperCase() : 'S';

    return Scaffold(
      backgroundColor: AppColors.surface,
      extendBodyBehindAppBar: true,
      drawer: const AppDrawer(selectedLabel: 'Profile'),
      appBar: AppBar(
        leadingWidth: 96,
        leading: const DrawerNavigation(),
        centerTitle: true,
        foregroundColor: Colors.white,
        title: Text(
          'Profile',
          style: AppTypography.headlineSm.copyWith(color: Colors.white),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              AppColors.surfaceContainerLow,
              AppColors.surface,
              AppColors.surface,
              AppColors.surfaceContainerHigh,
            ],
            stops: [0.0, 0.28, 0.72, 1.0],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  children: [
                    // 1. Top Profile Header
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                      child: Column(
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              CircleAvatar(
                                radius: 44,
                                backgroundColor:
                                    AppColors.primary.withValues(alpha: 0.12),
                                backgroundImage: avatar,
                                child: avatar == null
                                    ? Text(
                                        initial,
                                        style:
                                            AppTypography.headlineLg.copyWith(
                                          color: AppColors.primary,
                                        ),
                                      )
                                    : null,
                              ),
                              if (isVerified)
                                Positioned(
                                  right: -12,
                                  bottom: -4,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.surfaceContainerLow,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: Colors.white
                                            .withValues(alpha: 0.20),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.verified_rounded,
                                          size: 13,
                                          color: Color(0xFF10B981),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Verified',
                                          style: AppTypography.bodySm.copyWith(
                                            color: AppColors.inversePrimary,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 10.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Text(
                            fullName,
                            textAlign: TextAlign.center,
                            style: AppTypography.headlineMd.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (email.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              email,
                              textAlign: TextAlign.center,
                              style: AppTypography.bodySm.copyWith(
                                color: AppColors.inversePrimary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          OutlinedButton.icon(
                            onPressed: () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Profile editing coming soon.'),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            },
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              backgroundColor:
                                  Colors.white.withValues(alpha: 0.10),
                              side: BorderSide(
                                color: Colors.white.withValues(alpha: 0.16),
                              ),
                              shape: const StadiumBorder(),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 10,
                              ),
                            ),
                            icon: const Icon(Icons.edit_outlined, size: 16),
                            label: Text(
                              'Edit Profile',
                              style: AppTypography.bodySm.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),

                    // 2. Academic Verifications Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.school_outlined,
                                size: 20,
                                color: AppColors.inversePrimary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Academic Verifications',
                                  style: AppTypography.headlineSm.copyWith(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: isVerified
                                      ? const Color(0xFF10B981)
                                          .withValues(alpha: 0.16)
                                      : Colors.white.withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  isVerified ? 'Certified' : 'Pending',
                                  style: AppTypography.bodySm.copyWith(
                                    color: isVerified
                                        ? const Color(0xFF10B981)
                                        : AppColors.inversePrimary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _VerificationRow(
                            icon: Icons.alternate_email_rounded,
                            title: 'Verified University Email',
                            value: (user?.universityEmail?.trim().isNotEmpty ==
                                    true)
                                ? user!.universityEmail!.trim()
                                : (email.isNotEmpty ? email : 'Not provided'),
                            verified: isVerified,
                          ),
                          const SizedBox(height: 10),
                          _VerificationRow(
                            icon: Icons.badge_outlined,
                            title: 'University Student ID',
                            value: verificationStatusLabel(
                              user?.verificationStatus,
                            ),
                            verified: isVerified,
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.10),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.verified_user_outlined,
                                  size: 18,
                                  color: AppColors.inversePrimary,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Safe Campus Protocol: Biometric identity and university affiliation confirmed by administration.',
                                    style: AppTypography.bodySm.copyWith(
                                      color: AppColors.inversePrimary,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // 3. Vehicle & Driving Card (only when user is a Driver with vehicle data from DB)
                    if (isDriver && driverProfile != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.directions_car_outlined,
                                  size: 20,
                                  color: AppColors.inversePrimary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Vehicle & Driving',
                                    style: AppTypography.headlineSm.copyWith(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary
                                        .withValues(alpha: 0.25),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    'Active Driver',
                                    style: AppTypography.bodySm.copyWith(
                                      color: AppColors.inversePrimary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            _VerificationRow(
                              icon: Icons.directions_car_filled_outlined,
                              title:
                                  '${driverProfile['vehicleBrand'] ?? ''} ${driverProfile['vehicleModel'] ?? ''}'
                                      .trim(),
                              value:
                                  'Plate: ${driverProfile['vehicleRegistration'] ?? '-'} • ${driverProfile['availableSeats'] ?? '-'} seats',
                              verified: true,
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 20),

                    // 4. Remove Account
                    SizedBox(
                      height: 38,
                      child: FilledButton.icon(
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content:
                                  Text('Account removal is not available yet.'),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.error,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          shape: const StadiumBorder(),
                        ),
                        icon: const Icon(
                          Icons.logout_rounded,
                          size: 16,
                          color: Colors.white,
                        ),
                        label: Text(
                          'Remove Account',
                          style: AppTypography.bodySm.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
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

class _VerificationRow extends StatelessWidget {
  const _VerificationRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.verified,
  });

  final IconData icon;
  final String title;
  final String value;
  final bool verified;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.10),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: AppColors.inversePrimary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.bodySm.copyWith(
                    color: AppColors.inversePrimary,
                    fontSize: 11.5,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    maxLines: 1,
                    style: AppTypography.bodyMd.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Icon(
            verified
                ? Icons.verified_user_outlined
                : Icons.hourglass_empty_rounded,
            size: 18,
            color:
                verified ? const Color(0xFF10B981) : AppColors.inversePrimary,
          ),
        ],
      ),
    );
  }
}
