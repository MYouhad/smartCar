import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../shared/widgets/smartcar_logo.dart';
import '../../../../core/validators/email_validator.dart';
import '../../../../core/validators/required_validator.dart';
import '../../../../core/widgets/auth_error_dialog.dart';
import '../../../email_verification/presentation/pages/email_verification_page.dart';
import '../providers/auth_provider.dart';

class RegisterPage extends ConsumerStatefulWidget {
  const RegisterPage({super.key});

  @override
  ConsumerState<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends ConsumerState<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _acceptedTerms = false;
  bool _universityRegistration = false;

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  int get _passwordStrength {
    final password = _passwordController.text;
    if (password.isEmpty) return 0;
    var score = 0;
    if (password.length >= 8) score++;
    if (password.contains(RegExp(r'[A-Z]'))) score++;
    if (password.contains(RegExp(r'[0-9]'))) score++;
    if (password.contains(RegExp(r'[!@#$%^&*(),.?":{}|<>]'))) score++;
    return score;
  }

  String get _strengthLabel {
    if (_passwordStrength <= 1) return 'Weak';
    if (_passwordStrength == 2) return 'Fair';
    if (_passwordStrength == 3) return 'Good';
    return 'Strong';
  }

  Future<void> _handleSignUp() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    if (!_acceptedTerms) {
      await showAuthErrorDialog(
        context,
        'Accept the carpooling guidelines before creating your account.',
        title: 'Action required',
      );
      return;
    }

    final fullName =
        '${_firstNameController.text.trim()} ${_lastNameController.text.trim()}'
            .trim();
    final success = await ref.read(authProvider.notifier).signUpWithEmail(
      fullName: fullName,
      university: '',
      email: _emailController.text.trim(),
      password: _passwordController.text,
      emailType: _universityRegistration ? 'UNIVERSITY' : 'PERSONAL',
      accountType:
          EmailValidator.getAccountType(_emailController.text) ?? 'STUDENT',
      studentCardPayload: const <String, String>{},
    );
    if (!mounted) return;
    if (success) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => const EmailVerificationPage(),
        ),
      );
    } else {
      final message =
          ref.read(authProvider).errorMessage ?? 'Account creation failed.';
      await showAuthErrorDialog(
        context,
        message,
        title: 'Account Creation Failed',
      );
    }
  }

  Future<void> _handleGoogleSignUp() async {
    final success = await ref
        .read(authProvider.notifier)
        .signInWithGoogle(studentCardPayload: const <String, String>{});
    if (!mounted) return;
    if (success) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const EmailVerificationPage()),
      );
    } else {
      final message =
          ref.read(authProvider).errorMessage ?? 'Google sign-in failed.';
      await showAuthErrorDialog(
        context,
        message,
        title: 'Google Sign-In Failed',
      );
    }
  }

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: AppTypography.bodyMd.copyWith(
        color: AppColors.outline,
        fontSize: 12.5,
      ),
      filled: true,
      fillColor: AppColors.surfaceContainerHigh,
      prefixIcon: Padding(
        padding: const EdgeInsets.only(left: 12, right: 8),
        child: Icon(icon, size: 18, color: AppColors.outline),
      ),
      prefixIconConstraints: const BoxConstraints(minWidth: 38, minHeight: 24),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide:
            const BorderSide(color: AppColors.inversePrimary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.error, width: 1.5),
      ),
    );
  }

  Widget _fieldLabel(String label, {String? trailing}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: AppTypography.labelSm.copyWith(
            color: AppColors.onSurface,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (trailing != null)
          Text(
            trailing,
            style: AppTypography.caption.copyWith(
              color: AppColors.inversePrimary,
              fontSize: 9,
              fontWeight: FontWeight.w700,
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final authState = ref.watch(authProvider);
    final canPop = Navigator.of(context).canPop();

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: Stack(
        children: [
          // Realistic campus photo + rich purple cinematic overlay (30% header + 36px corner overlap)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: MediaQuery.sizeOf(context).height * 0.30 + 36,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  'assets/images/welcome_background.jpg',
                  fit: BoxFit.cover,
                  alignment: Alignment.center,
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0.0, 0.5, 1.0],
                      colors: [
                        Color(0xE61E1030),
                        Color(0xD9160B24),
                        Color(0xF2160B24),
                      ],
                    ),
                  ),
                ),
                CustomPaint(
                  painter: _RegisterHeaderPatternPainter(),
                ),
              ],
            ),
          ),

          LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // ── Vibrant Purple Header (30% of screen) ──
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: constraints.maxHeight * 0.30,
                        ),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            24,
                            topPadding + 14,
                            24,
                            24,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  if (canPop) ...[
                                    InkWell(
                                      onTap: () => Navigator.of(context).pop(),
                                      borderRadius: BorderRadius.circular(12),
                                      child: Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: Colors.white
                                              .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: const Icon(
                                          Icons.arrow_back_ios_new_rounded,
                                          color: Colors.white,
                                          size: 16,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                  ],
                                  const Expanded(
                                    child: SmartCarLogo(
                                      variant: SmartCarLogoVariant.horizontal,
                                      symbolSize: 42,
                                      wordmarkFontSize: 22,
                                      showTagline: true,
                                      onDarkBackground: true,
                                    ),
                                  ),
                                ],
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Join SmartCar',
                                    style: AppTypography.headlineLg.copyWith(
                                      color: Colors.white,
                                      fontSize: 32,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.7,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Connect with verified classmates for safe, affordable daily rides.',
                                    style: AppTypography.bodyMd.copyWith(
                                      color: const Color(0xFFE6DCFF),
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Shared dark form surface grows with its content.
                      SizedBox(
                        child: Container(
                          width: double.infinity,
                          decoration: const BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(36),
                            ),
                          ),
                          padding: EdgeInsets.fromLTRB(
                            24,
                            28,
                            24,
                            bottomPadding + 24,
                          ),
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _fieldLabel('First name'),
                                const SizedBox(height: 5),
                                Container(
                                  height: 52,
                                  decoration: _fieldBox,
                                  child: TextFormField(
                                    controller: _firstNameController,
                                    style: AppTypography.bodyMd.copyWith(
                                      color: AppColors.onSurface,
                                      fontSize: 14,
                                    ),
                                    validator: (value) =>
                                        value == null || value.trim().isEmpty
                                            ? 'Enter your first name.'
                                            : null,
                                    decoration: _inputDecoration(
                                      hint: 'ex. Youssef',
                                      icon: Icons.person_outline_rounded,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                _fieldLabel('Last name'),
                                const SizedBox(height: 5),
                                Container(
                                  height: 52,
                                  decoration: _fieldBox,
                                  child: TextFormField(
                                    controller: _lastNameController,
                                    style: AppTypography.bodyMd.copyWith(
                                      color: AppColors.onSurface,
                                      fontSize: 14,
                                    ),
                                    validator: (value) =>
                                        value == null || value.trim().isEmpty
                                            ? 'Enter your last name.'
                                            : null,
                                    decoration: _inputDecoration(
                                      hint: 'ex. El Amrani',
                                      icon: Icons.person_outline_rounded,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                _fieldLabel('Registration email type'),
                                const SizedBox(height: 5),
                                SegmentedButton<bool>(
                                  segments: const [
                                    ButtonSegment<bool>(
                                        value: false,
                                        label: Text('Personal'),
                                        icon: Icon(Icons.person_outline)),
                                    ButtonSegment<bool>(
                                        value: true,
                                        label: Text('University'),
                                        icon: Icon(Icons.school_outlined)),
                                  ],
                                  selected: {_universityRegistration},
                                  onSelectionChanged: (selection) {
                                    setState(() => _universityRegistration =
                                        selection.first);
                                  },
                                ),
                                const SizedBox(height: 10),
                                _fieldLabel('Email address',
                                    trailing: 'required'),
                                const SizedBox(height: 5),
                                Container(
                                  height: 52,
                                  decoration: _fieldBox,
                                  child: TextFormField(
                                    controller: _emailController,
                                    style: AppTypography.bodyMd.copyWith(
                                      color: AppColors.onSurface,
                                      fontSize: 14,
                                    ),
                                    validator: (value) {
                                      final v = (value ?? '').trim();
                                      if (v.isEmpty) {
                                        return 'Enter your email address.';
                                      }
                                      final regex =
                                          RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
                                      if (!regex.hasMatch(v)) {
                                        return 'Enter a valid email address.';
                                      }
                                      return null;
                                    },
                                    keyboardType: TextInputType.emailAddress,
                                    decoration: _inputDecoration(
                                      hint: 'name@gmail.com or @univ.ma',
                                      icon: Icons.alternate_email_rounded,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                _fieldLabel('Create Password',
                                    trailing: '8+ chars, 1 number'),
                                const SizedBox(height: 5),
                                Container(
                                  height: 52,
                                  decoration: _fieldBox,
                                  child: TextFormField(
                                    controller: _passwordController,
                                    style: AppTypography.bodyMd.copyWith(
                                      color: AppColors.onSurface,
                                      fontSize: 14,
                                    ),
                                    validator:
                                        RequiredValidator.validatePassword,
                                    obscureText: _obscurePassword,
                                    onChanged: (_) => setState(() {}),
                                    decoration: _inputDecoration(
                                      hint: '••••••••••••',
                                      icon: Icons.lock_outline_rounded,
                                    ).copyWith(
                                      suffixIcon: IconButton(
                                        onPressed: () => setState(() =>
                                            _obscurePassword =
                                                !_obscurePassword),
                                        icon: Icon(
                                          _obscurePassword
                                              ? Icons.visibility_outlined
                                              : Icons.visibility_off_outlined,
                                          size: 18,
                                          color: AppColors.outline,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 7),
                                Row(
                                  children: [
                                    for (var index = 0; index < 4; index++)
                                      Expanded(
                                        child: Container(
                                          height: 3,
                                          margin: EdgeInsets.only(
                                              right: index == 3 ? 0 : 5),
                                          decoration: BoxDecoration(
                                            color: _passwordStrength > index
                                                ? AppColors.brandIndigo
                                                : AppColors.outlineVariant,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                        ),
                                      ),
                                    const SizedBox(width: 8),
                                    if (_passwordStrength > 0)
                                      Text(
                                        _strengthLabel,
                                        style: const TextStyle(
                                          color: AppColors.inversePrimary,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 9),
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceContainerHigh,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: 28,
                                        height: 28,
                                        decoration: const BoxDecoration(
                                          color: AppColors.surfaceContainerHigh,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.verified_user_outlined,
                                          size: 16,
                                          color: AppColors.inversePrimary,
                                        ),
                                      ),
                                      const SizedBox(width: 9),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text('Zero-Stranger Guarantee',
                                                style: AppTypography.labelSm
                                                    .copyWith(
                                                        fontSize: 10.5,
                                                        fontWeight:
                                                            FontWeight.w800)),
                                            const SizedBox(height: 2),
                                            Text(
                                              'Physical Student ID is visually synced before departure. You only share vehicles with verified peers.',
                                              style: AppTypography.caption
                                                  .copyWith(
                                                      fontSize: 9.5,
                                                      height: 1.28),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 10),
                                GestureDetector(
                                  onTap: () => setState(
                                      () => _acceptedTerms = !_acceptedTerms),
                                  behavior: HitTestBehavior.opaque,
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: 18,
                                        height: 18,
                                        margin: const EdgeInsets.only(top: 1),
                                        decoration: BoxDecoration(
                                          color: _acceptedTerms
                                              ? AppColors.brandIndigo
                                              : AppColors.surfaceContainerHigh,
                                          borderRadius:
                                              BorderRadius.circular(5),
                                          border: Border.all(
                                            color: _acceptedTerms
                                                ? AppColors.brandIndigo
                                                : AppColors.outlineVariant,
                                          ),
                                        ),
                                        child: _acceptedTerms
                                            ? const Icon(Icons.check_rounded,
                                                size: 13, color: Colors.white)
                                            : null,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text.rich(
                                          const TextSpan(
                                            children: [
                                              TextSpan(
                                                  text:
                                                      'I agree to the Carpool '),
                                              TextSpan(
                                                text: 'Guidelines',
                                                style: TextStyle(
                                                    color:
                                                        AppColors.brandIndigo,
                                                    fontWeight:
                                                        FontWeight.w700),
                                              ),
                                              TextSpan(
                                                  text:
                                                      ', passenger etiquette code, and safety terms.'),
                                            ],
                                          ),
                                          style: AppTypography.caption.copyWith(
                                              fontSize: 9.5, height: 1.28),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Container(
                                  width: double.infinity,
                                  height: 54,
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      begin: Alignment.centerLeft,
                                      end: Alignment.centerRight,
                                      colors: [
                                        Color(0xFF7D2BE8),
                                        Color(0xFF5B0EEA),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(999),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Color(0x3D5B0EEA),
                                        blurRadius: 16,
                                        offset: Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  child: ElevatedButton(
                                    onPressed: authState.isLoading
                                        ? null
                                        : _handleSignUp,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.transparent,
                                      shadowColor: Colors.transparent,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      shape: const StadiumBorder(),
                                    ),
                                    child: authState.isLoading
                                        ? const SizedBox(
                                            width: 21,
                                            height: 21,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white),
                                          )
                                        : const FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  'Create Account',
                                                  style: TextStyle(
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                SizedBox(width: 8),
                                                Icon(
                                                  Icons.arrow_forward_rounded,
                                                  size: 19,
                                                ),
                                              ],
                                            ),
                                          ),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                const Center(
                                  child: Text(
                                    'OR SIGN UP WITH',
                                    style: TextStyle(
                                        color: AppColors.outline,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                SizedBox(
                                  width: double.infinity,
                                  height: 54,
                                  child: OutlinedButton(
                                    onPressed: authState.isLoading
                                        ? null
                                        : _handleGoogleSignUp,
                                    style: OutlinedButton.styleFrom(
                                      backgroundColor:
                                          AppColors.surfaceContainerLow,
                                      foregroundColor: AppColors.onSurface,
                                      side: const BorderSide(
                                        color: AppColors.outlineVariant,
                                        width: 1.2,
                                      ),
                                      shape: const StadiumBorder(),
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          CustomPaint(
                                            size: const Size(18, 18),
                                            painter: _GoogleIconPainter(),
                                          ),
                                          const SizedBox(width: 10),
                                          const Text(
                                            'Continue with Google',
                                            style: TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w700),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Center(
                                  child: TextButton(
                                    onPressed: () =>
                                        Navigator.of(context).pop(),
                                    child: Text.rich(
                                      const TextSpan(
                                        children: [
                                          TextSpan(
                                              text: 'Already registered? '),
                                          TextSpan(
                                            text: 'Log in',
                                            style: TextStyle(
                                                color: AppColors.inversePrimary,
                                                fontWeight: FontWeight.w700),
                                          ),
                                        ],
                                      ),
                                      style: AppTypography.bodySm.copyWith(
                                          color: AppColors.onSurfaceVariant,
                                          fontSize: 12),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _RegisterHeaderPatternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.05)
      ..style = PaintingStyle.fill;

    canvas.save();
    canvas.translate(size.width * 0.72, 24);
    canvas.rotate(0.72);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-70, -70, 140, 140),
        const Radius.circular(24),
      ),
      paint,
    );
    canvas.restore();

    canvas.save();
    canvas.translate(size.width * 0.25, 110);
    canvas.rotate(0.72);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-60, -60, 120, 120),
        const Radius.circular(22),
      ),
      paint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

const BoxDecoration _fieldBox = BoxDecoration(
  color: AppColors.surfaceContainerHigh,
  borderRadius: BorderRadius.all(Radius.circular(16)),
  boxShadow: [
    BoxShadow(
      color: Color(0x0D000000),
      blurRadius: 8,
      offset: Offset(0, 2),
    ),
  ],
);

class _GoogleIconPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24.0;
    canvas.save();
    canvas.scale(scale);
    canvas.drawPath(
      Path()
        ..moveTo(23.49, 12.275)
        ..cubicTo(23.49, 11.49, 23.415, 10.73, 23.3, 10)
        ..lineTo(12, 10)
        ..lineTo(12, 14.51)
        ..lineTo(18.47, 14.51)
        ..cubicTo(18.18, 15.99, 17.34, 17.25, 16.08, 18.1)
        ..lineTo(19.945, 21.1)
        ..cubicTo(22.2, 19.01, 23.49, 15.92, 23.49, 12.275)
        ..close(),
      Paint()..color = const Color(0xFF4285F4),
    );
    canvas.drawPath(
      Path()
        ..moveTo(12, 24)
        ..cubicTo(15.24, 24, 17.96, 22.92, 19.945, 21.1)
        ..lineTo(16.08, 18.1)
        ..cubicTo(15, 18.82, 13.62, 19.245, 12, 19.245)
        ..cubicTo(8.87, 19.245, 6.22, 17.13, 5.27, 14.29)
        ..lineTo(1.275, 17.38)
        ..cubicTo(3.255, 21.31, 7.31, 24, 12, 24)
        ..close(),
      Paint()..color = const Color(0xFF34A853),
    );
    canvas.drawPath(
      Path()
        ..moveTo(5.27, 14.29)
        ..cubicTo(5.02, 13.57, 4.89, 12.8, 4.89, 12)
        ..cubicTo(4.89, 11.2, 5.02, 10.43, 5.27, 9.71)
        ..lineTo(1.275, 6.62)
        ..cubicTo(0.46, 8.24, 0, 10.06, 0, 12)
        ..cubicTo(0, 13.94, 0.46, 15.76, 1.275, 17.38)
        ..lineTo(5.27, 14.29)
        ..close(),
      Paint()..color = const Color(0xFFFBBC05),
    );
    canvas.drawPath(
      Path()
        ..moveTo(12, 4.755)
        ..cubicTo(13.77, 4.755, 15.35, 5.36, 16.6, 6.555)
        ..lineTo(20.025, 3.13)
        ..cubicTo(17.95, 1.19, 15.23, 0, 12, 0)
        ..cubicTo(7.31, 0, 3.255, 2.69, 1.275, 6.62)
        ..lineTo(5.27, 9.71)
        ..cubicTo(6.22, 6.87, 8.87, 4.755, 12, 4.755)
        ..close(),
      Paint()..color = const Color(0xFFEA4335),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
