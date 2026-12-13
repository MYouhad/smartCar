import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/presentation/api_error_message.dart';
import '../../../../shared/widgets/smartcar_logo.dart';
import '../../../onboarding/presentation/pages/onboarding_page.dart';
import '../../../home/presentation/pages/home_page.dart';

class UniversityVerificationPage extends StatefulWidget {
  const UniversityVerificationPage({super.key});

  @override
  State<UniversityVerificationPage> createState() =>
      _UniversityVerificationPageState();
}

class _UniversityVerificationPageState
    extends State<UniversityVerificationPage> {
  final _formKey = GlobalKey<FormState>();
  final _universityEmailController = TextEditingController();
  final _verificationCodeController = TextEditingController();

  static const List<String> _uizFaculties = [
    'Faculté des Sciences d’Agadir',
    'Faculté des Lettres et des Sciences Humaines d’Agadir',
    'Faculté des Sciences Juridiques, Économiques et Sociales d’Agadir',
    'Faculté de Médecine et de Pharmacie d’Agadir',
    'École Supérieure de Technologie d’Agadir',
    'École Nationale des Sciences Appliquées d’Agadir',
    'École Nationale de Commerce et de Gestion d’Agadir',
    'École Supérieure de l’Éducation et de la Formation d’Agadir',
  ];
  static const Map<String, String> _uizFacultyLabels = {
    'Faculté des Sciences d’Agadir': 'Faculty of Sciences of Agadir',
    'Faculté des Lettres et des Sciences Humaines d’Agadir':
        'Faculty of Arts and Humanities of Agadir',
    'Faculté des Sciences Juridiques, Économiques et Sociales d’Agadir':
        'Faculty of Law, Economics, and Social Sciences of Agadir',
    'Faculté de Médecine et de Pharmacie d’Agadir':
        'Faculty of Medicine and Pharmacy of Agadir',
    'École Supérieure de Technologie d’Agadir':
        'Higher School of Technology of Agadir',
    'École Nationale des Sciences Appliquées d’Agadir':
        'National School of Applied Sciences of Agadir',
    'École Nationale de Commerce et de Gestion d’Agadir':
        'National School of Business and Management of Agadir',
    'École Supérieure de l’Éducation et de la Formation d’Agadir':
        'Higher School of Education and Training of Agadir',
  };

  String _accountType = 'student';
  String _selectedFaculty = _uizFaculties.first;
  XFile? _card;
  Uint8List? _cardBytes;
  XFile? _profilePhoto;
  Uint8List? _profilePhotoBytes;
  bool _loading = false;
  bool _isEditingDeclined = false;
  bool _codeSent = false;
  bool _universityEmailVerified = false;
  int _resendCooldown = 0;
  Timer? _cooldownTimer;
  Timer? _statusPollTimer;
  String? _error;
  Map<String, dynamic>? _status;

  String get _baseUrl => const String.fromEnvironment(
        'API_BASE_URL',
        defaultValue: kIsWeb
            ? 'http://127.0.0.1:3000/api/v1'
            : 'http://192.168.11.100:3000/api/v1',
      );

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _statusPollTimer?.cancel();
    _universityEmailController.dispose();
    _verificationCodeController.dispose();
    super.dispose();
  }

  void _syncPollingTimer(String flowState) {
    if (flowState == 'pending') {
      _statusPollTimer ??= Timer.periodic(const Duration(seconds: 5), (_) {
        if (mounted && !_loading) {
          _loadInitialData(silent: true);
        }
      });
    } else {
      _statusPollTimer?.cancel();
      _statusPollTimer = null;
    }
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _resendCooldown = 60);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCooldown <= 1) {
        timer.cancel();
        setState(() => _resendCooldown = 0);
      } else {
        setState(() => _resendCooldown--);
      }
    });
  }

  Future<Dio> _dio() async {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken(true);
    return Dio(BaseOptions(
      baseUrl: _baseUrl,
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
    ));
  }

  Future<void> _loadInitialData({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final dio = await _dio();
      final res = await dio.get('/verification/status');
      final reqData = res.data['request'];
      if (!mounted) return;
      setState(() {
        _status = reqData is Map ? Map<String, dynamic>.from(reqData) : null;
        final flowState = _flowState();
        _syncPollingTimer(flowState);
        _codeSent = flowState == 'university_email_verification_required';
        _universityEmailVerified = _isUniversityRegistrationEmail() ||
            flowState == 'profile_completion_required' ||
            (_status?['verifiedUniversityEmail'] != null &&
                !_codeSent &&
                flowState != 'university_email_required');
        final existingEmail = _status?['verifiedUniversityEmail']?.toString() ??
            _status?['pendingUniversityEmail']?.toString() ??
            _status?['universityEmail']?.toString();
        if (existingEmail != null && existingEmail.isNotEmpty) {
          _universityEmailController.text = existingEmail;
        }
        _error = null;
      });
    } catch (error) {
      if (!silent && mounted) {
        final responseData =
            error is DioException ? error.response?.data : null;
        setState(() => _error = apiErrorMessage(
              responseData,
              statusCode:
                  error is DioException ? error.response?.statusCode : null,
              fallback: 'Could not load your profile. Please try again.',
            ));
      }
    } finally {
      if (!silent && mounted) setState(() => _loading = false);
    }
  }

  bool _isUniversityRegistrationEmail() {
    return _status?['isUniversityRegistrationEmail'] == true;
  }

  String _flowState() {
    return _status?['flowState']?.toString().toLowerCase() ?? 'not_submitted';
  }

  Future<void> _pickImage({
    required bool isProfilePhoto,
    required ImageSource source,
  }) async {
    final file = await ImagePicker().pickImage(
      source: source,
      imageQuality: 85,
      maxWidth: 1600,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (bytes.lengthInBytes > 5 * 1024 * 1024) {
      setState(() => _error = 'The file must be smaller than 5 MB.');
      return;
    }
    setState(() {
      if (isProfilePhoto) {
        _profilePhoto = file;
        _profilePhotoBytes = bytes;
      } else {
        _card = file;
        _cardBytes = bytes;
      }
      _error = null;
    });
  }

  Future<void> _sendUniversityEmailCode() async {
    final email = _universityEmailController.text.trim();
    if (email.isEmpty || !email.contains('@') || !email.contains('.')) {
      setState(() => _error = 'Enter a valid university email address.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final dio = await _dio();
      await dio.post('/verification/university-email/request', data: {
        'universityEmail': email,
      });
      _startCooldown();
      setState(() => _codeSent = true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Verification code sent to your university email.'),
          ),
        );
      }
    } on DioException catch (e) {
      final data = e.response?.data;
      setState(() {
        _error = apiErrorMessage(
          data,
          statusCode: e.response?.statusCode,
          fallback: 'Could not send the verification code. Please try again.',
        );
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _confirmUniversityEmailCode() async {
    final code = _verificationCodeController.text.trim();
    if (code.isEmpty) {
      setState(() => _error = 'Enter the verification code.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final dio = await _dio();
      await dio
          .post('/verification/university-email/confirm', data: {'code': code});
      setState(() {
        _universityEmailVerified = true;
        _codeSent = false;
      });
      await _loadInitialData();
    } on DioException catch (e) {
      final data = e.response?.data;
      setState(() {
        _error = apiErrorMessage(
          data,
          statusCode: e.response?.statusCode,
          fallback: 'The verification code is invalid. Check it and try again.',
        );
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool get _canSubmit {
    final emailOk =
        _isUniversityRegistrationEmail() || _universityEmailVerified;
    return emailOk && _card != null && _profilePhoto != null && !_loading;
  }

  double get _progressValue {
    final isCaseB = _isUniversityRegistrationEmail();
    if (isCaseB) {
      double p = 0.2;
      if (_card != null) p += 0.4;
      if (_profilePhoto != null) p += 0.4;
      return p;
    }
    double p = 0.1;
    if (_universityEmailVerified) p += 0.3;
    if (_card != null) p += 0.3;
    if (_profilePhoto != null) p += 0.3;
    return p;
  }

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final dio = await _dio();
      final matched = _status?['matchedUniversity'];
      final form = FormData.fromMap({
        'accountType': _accountType,
        'university': matched is Map && matched['name'] != null
            ? matched['name']
            : 'Université Ibn Zohr (UIZ)',
        if (matched is Map && matched['id'] != null)
          'universityId': matched['id'],
        'faculty': _selectedFaculty,
        if (_universityEmailController.text.trim().isNotEmpty)
          'universityEmail': _universityEmailController.text.trim(),
        'studentCard': kIsWeb
            ? MultipartFile.fromBytes(_cardBytes!, filename: _card!.name)
            : await MultipartFile.fromFile(_card!.path, filename: _card!.name),
        'profilePhoto': kIsWeb
            ? MultipartFile.fromBytes(_profilePhotoBytes!,
                filename: _profilePhoto!.name)
            : await MultipartFile.fromFile(_profilePhoto!.path,
                filename: _profilePhoto!.name),
      });
      await dio.post('/verification/request', data: form);
      _isEditingDeclined = false;
      await _loadInitialData();
    } on DioException catch (error) {
      final data = error.response?.data;
      setState(() {
        _error = apiErrorMessage(
          data,
          statusCode: error.response?.statusCode,
          fallback:
              'Could not submit your verification request. Please try again.',
        );
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _logout() async {
    await FirebaseAuth.instance.signOut();
    if (mounted) {
      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const OnboardingPage()),
        (_) => false,
      );
    }
  }

  BoxDecoration get _cardDecoration => BoxDecoration(
        color: AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.outlineVariant),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F1F1FD1),
            blurRadius: 24,
            offset: Offset(0, 12),
          ),
        ],
      );

  InputDecoration _kineticInputDecoration({
    required String hint,
    required IconData icon,
    String? label,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      hintStyle: const TextStyle(color: AppColors.onSurfaceVariant),
      filled: true,
      fillColor: AppColors.surfaceContainerHigh,
      prefixIcon: Icon(icon, color: AppColors.onSurfaceVariant),
      contentPadding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide:
            const BorderSide(color: AppColors.inversePrimary, width: 1.5),
      ),
    );
  }

  ButtonStyle get _primaryPillStyle => FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(54),
        shape: const StadiumBorder(),
        textStyle: AppTypography.labelMd,
        elevation: 0,
      );

  ButtonStyle get _secondaryPillStyle => OutlinedButton.styleFrom(
        backgroundColor: AppColors.surfaceContainerLow,
        foregroundColor: AppColors.onSurface,
        minimumSize: const Size.fromHeight(48),
        side: const BorderSide(color: AppColors.outlineVariant),
        shape: const StadiumBorder(),
        textStyle: AppTypography.labelMd,
      );

  Widget _buildUniversityEmailCard() {
    final isPrimaryUni = _isUniversityRegistrationEmail();
    final isVerified = isPrimaryUni
        ? (FirebaseAuth.instance.currentUser?.emailVerified == true ||
            _flowState() != 'email_verification_required')
        : _universityEmailVerified;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.alternate_email_rounded,
                  color: AppColors.primary),
              const SizedBox(width: 8),
              Expanded(
                  child: Text('University email',
                      style: AppTypography.headlineSm)),
              if (isVerified)
                const Chip(
                  label: Text('Verified',
                      style: TextStyle(color: Colors.white, fontSize: 12)),
                  backgroundColor: Colors.green,
                  padding: EdgeInsets.zero,
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isPrimaryUni
                ? (isVerified
                    ? 'Your university email address has been verified.'
                    : 'Verify your email address using the link sent by Firebase, then refresh.')
                : 'Enter your official university email address. We’ll send you a verification code to confirm your affiliation.',
            style: AppTypography.bodySm
                .copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _universityEmailController,
            enabled: !isPrimaryUni && !_universityEmailVerified,
            keyboardType: TextInputType.emailAddress,
            decoration: _kineticInputDecoration(
              hint: 'first.last@university.edu',
              icon: Icons.school_outlined,
            ),
          ),
          if (isPrimaryUni && !isVerified) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _loading
                  ? null
                  : () async {
                      await FirebaseAuth.instance.currentUser?.reload();
                      await _loadInitialData();
                    },
              style: _primaryPillStyle,
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh verification'),
            ),
          ] else if (!isPrimaryUni && !_universityEmailVerified) ...[
            const SizedBox(height: 12),
            if (_error != null) ...[
              Text(_error!,
                  style: AppTypography.bodySm.copyWith(color: AppColors.error)),
              const SizedBox(height: 8),
            ],
            if (!_codeSent)
              FilledButton.icon(
                onPressed: _loading ? null : _sendUniversityEmailCode,
                style: _primaryPillStyle,
                icon: const Icon(Icons.send_rounded),
                label: const Text('Verify university email'),
              )
            else ...[
              TextFormField(
                controller: _verificationCodeController,
                keyboardType: TextInputType.number,
                decoration: _kineticInputDecoration(
                  label: 'Verification code',
                  hint: '123456',
                  icon: Icons.pin_outlined,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: _loading ? null : _confirmUniversityEmailCode,
                      style: _primaryPillStyle,
                      child: const Text('Confirm code'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: (_loading || _resendCooldown > 0)
                        ? null
                        : _sendUniversityEmailCode,
                    child: Text(
                      _resendCooldown > 0
                          ? 'Renvoyer (${_resendCooldown}s)'
                          : 'Renvoyer',
                    ),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildStudentCardSection() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.badge_outlined, color: AppColors.primary),
              const SizedBox(width: 8),
              Expanded(
                  child: Text('Student ID', style: AppTypography.headlineSm)),
              if (_card != null)
                IconButton(
                  onPressed: () => setState(() {
                    _card = null;
                    _cardBytes = null;
                  }),
                  icon:
                      const Icon(Icons.delete_outline, color: AppColors.error),
                  tooltip: 'Remove',
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Upload a clear photo of your valid student ID (JPG, PNG, or WebP, up to 5 MB).',
            style: AppTypography.bodySm
                .copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          if (_cardBytes != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: kIsWeb
                  ? Image.memory(_cardBytes!, height: 160, fit: BoxFit.cover)
                  : Image.file(File(_card!.path),
                      height: 160, fit: BoxFit.cover),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _loading
                      ? null
                      : () => _pickImage(
                          isProfilePhoto: false, source: ImageSource.gallery),
                  icon: const Icon(Icons.upload_rounded),
                  label: Text(_card == null ? 'Upload ID' : 'Replace'),
                ),
              ),
              if (!kIsWeb) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _loading
                        ? null
                        : () => _pickImage(
                            isProfilePhoto: false, source: ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Camera'),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProfilePhotoSection() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.account_circle_outlined,
                  color: AppColors.primary),
              const SizedBox(width: 8),
              Expanded(
                  child:
                      Text('Profile photo', style: AppTypography.headlineSm)),
              if (_profilePhoto != null)
                IconButton(
                  onPressed: () => setState(() {
                    _profilePhoto = null;
                    _profilePhotoBytes = null;
                  }),
                  icon:
                      const Icon(Icons.delete_outline, color: AppColors.error),
                  tooltip: 'Remove',
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Add a profile photo so other verified university members can recognize you.',
            style: AppTypography.bodySm
                .copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 14),
          Center(
            child: CircleAvatar(
              radius: 48,
              backgroundColor: AppColors.primaryContainer,
              backgroundImage: _profilePhotoBytes != null
                  ? MemoryImage(_profilePhotoBytes!)
                  : null,
              child: _profilePhotoBytes == null
                  ? const Icon(Icons.person_rounded,
                      size: 44, color: AppColors.primary)
                  : null,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _loading
                      ? null
                      : () => _pickImage(
                          isProfilePhoto: true, source: ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(
                      _profilePhoto == null ? 'Choose a photo' : 'Replace'),
                ),
              ),
              if (!kIsWeb) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _loading
                        ? null
                        : () => _pickImage(
                            isProfilePhoto: true, source: ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Camera'),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompletionForm() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Complete Your Profile', style: AppTypography.headlineMd),
          const SizedBox(height: 6),
          Text(
            'Complete a few more steps to verify your university identity and join the SmartCar community.',
            style: AppTypography.bodyMd
                .copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: _progressValue,
              minHeight: 6,
              backgroundColor: AppColors.surfaceContainerHigh,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(9999),
              border: Border.all(color: AppColors.outlineVariant),
            ),
            child: Row(
              children: [
                _buildAccountTypePill(
                  value: 'student',
                  icon: Icons.school_rounded,
                  title: 'Student',
                  subtitle: '(Student)',
                ),
                _buildAccountTypePill(
                  value: 'staff',
                  icon: Icons.badge_rounded,
                  title: 'Staff',
                  subtitle: '(Staff)',
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _buildUniversityEmailCard(),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: _cardDecoration,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.account_balance_outlined,
                        color: AppColors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Institution — Ibn Zohr University',
                        style: AppTypography.headlineSm,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Choose your faculty or school at Ibn Zohr University.',
                  style: AppTypography.bodySm
                      .copyWith(color: AppColors.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _selectedFaculty,
                  isExpanded: true,
                  decoration: _kineticInputDecoration(
                    hint: 'Choose your institution',
                    icon: Icons.school_outlined,
                  ),
                  items: _uizFaculties
                      .map(
                        (f) => DropdownMenuItem<String>(
                          value: f,
                          child: Text(
                            _uizFacultyLabels[f] ?? f,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: _loading
                      ? null
                      : (val) {
                          if (val != null)
                            setState(() => _selectedFaculty = val);
                        },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _buildStudentCardSection(),
          const SizedBox(height: 16),
          _buildProfilePhotoSection(),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.lock_outline_rounded,
                    size: 18, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Your information and university documents are private and will only be reviewed by the SmartCar verification team.',
                    style: AppTypography.bodySm
                        .copyWith(color: AppColors.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!,
                style: AppTypography.bodySm.copyWith(color: AppColors.error)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _canSubmit ? _submit : null,
            style: _primaryPillStyle,
            child: _loading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Submit verification'),
          ),
          const SizedBox(height: 10),
          TextButton.icon(
            onPressed: _logout,
            icon: const Icon(Icons.logout),
            label: const Text('Sign out'),
          ),
        ],
      ),
    );
  }

  Widget _buildAccountTypePill({
    required String value,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final selected = _accountType == value;
    return Expanded(
      child: GestureDetector(
        onTap: _loading ? null : () => setState(() => _accountType = value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(9999),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? Colors.white : AppColors.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: RichText(
                  overflow: TextOverflow.ellipsis,
                  text: TextSpan(
                    style: AppTypography.labelSm.copyWith(
                      color: selected ? Colors.white : AppColors.onSurface,
                    ),
                    children: [
                      TextSpan(
                        text: '$title ',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(
                        text: subtitle,
                        style: TextStyle(
                          fontWeight: FontWeight.w400,
                          color: selected
                              ? Colors.white.withValues(alpha: 0.85)
                              : AppColors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _timelineRow({
    required IconData icon,
    required Color color,
    required String label,
  }) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: AppTypography.bodySm.copyWith(color: AppColors.onSurface),
          ),
        ),
      ],
    );
  }

  Widget _buildStatusBanner(String status) {
    if (status == 'pending') {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: _cardDecoration,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(
                  color: AppColors.inversePrimary,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.hourglass_top_rounded,
                  color: AppColors.primary,
                  size: 34,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.inversePrimary,
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Text(
                  'Awaiting review',
                  style:
                      AppTypography.labelSm.copyWith(color: AppColors.primary),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Verification in progress',
              style:
                  AppTypography.headlineMd.copyWith(color: AppColors.onSurface),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Your profile is complete. Our support team is reviewing your information and university documents.',
              style: AppTypography.bodyMd
                  .copyWith(color: AppColors.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.outlineVariant),
              ),
              child: Column(
                children: [
                  _timelineRow(
                    icon: Icons.check_circle_rounded,
                    color: Colors.green,
                    label: 'University email verified',
                  ),
                  const SizedBox(height: 10),
                  _timelineRow(
                    icon: Icons.check_circle_rounded,
                    color: Colors.green,
                    label: 'Student ID and profile photo submitted',
                  ),
                  const SizedBox(height: 10),
                  _timelineRow(
                    icon: Icons.radio_button_checked_rounded,
                    color: AppColors.inversePrimary,
                    label: 'Manual review by Support',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _loading ? null : _loadInitialData,
              style: _primaryPillStyle,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Refresh status'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _logout,
              style: _secondaryPillStyle,
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Sign out'),
            ),
          ],
        ),
      );
    }

    if (status == 'approved') {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: _cardDecoration,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.verified_rounded,
                    color: Colors.green, size: 30),
                const SizedBox(width: 12),
                Expanded(
                    child: Text('Identity verified',
                        style: AppTypography.headlineSm)),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Congratulations! Your university identity has been verified. You can now access all SmartCar features.',
              style: AppTypography.bodyMd,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () =>
                  Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                MaterialPageRoute<void>(builder: (_) => const HomePage()),
                (_) => false,
              ),
              style: _primaryPillStyle,
              icon: const Icon(Icons.arrow_forward_rounded),
              label: const Text('Continue to SmartCar'),
            ),
          ],
        ),
      );
    }

    final reason = apiDisplayText(
      _status?['rejectionReason'],
      fallback: 'The submitted information did not meet the requirements.',
    );
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.error_outline_rounded,
                  color: AppColors.error, size: 30),
              const SizedBox(width: 12),
              Expanded(
                  child: Text('Request declined',
                      style: AppTypography.headlineSm)),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Your verification request was declined. Review the reason, update your information, and submit a new request.',
            style: AppTypography.bodyMd,
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.errorContainer.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text('Reason: $reason',
                style: AppTypography.bodyMd.copyWith(color: AppColors.error)),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: () => setState(() => _isEditingDeclined = true),
                style: _primaryPillStyle,
                icon: const Icon(Icons.edit),
                label: const Text('Update my information'),
              ),
              TextButton.icon(
                onPressed: _logout,
                icon: const Icon(Icons.logout),
                label: const Text('Sign out'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final flowState = _flowState();
    final isTerminalStatus = flowState == 'pending' ||
        flowState == 'approved' ||
        (flowState == 'declined' && !_isEditingDeclined);

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.surface,
              AppColors.surfaceContainerLow,
              AppColors.surface,
            ],
          ),
        ),
        child: SafeArea(
          child: _loading && _status == null
              ? const Center(child: CircularProgressIndicator())
              : SingleChildScrollView(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const SmartCarLogo(
                                variant: SmartCarLogoVariant.horizontal,
                                symbolSize: 28,
                                wordmarkFontSize: 20,
                              ),
                              IconButton(
                                onPressed: _logout,
                                icon: const Icon(Icons.logout),
                                tooltip: 'Sign out',
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          isTerminalStatus
                              ? _buildStatusBanner(flowState)
                              : _buildCompletionForm(),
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
