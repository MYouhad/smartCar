import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/presentation/api_error_message.dart';
import '../../domain/entities/auth_user.dart';
import '../../../../core/validators/email_validator.dart';
import '../../../../core/services/firebase_auth_service.dart';

class AuthState {
  final bool isLoading;
  final String? errorMessage;
  final AuthUser? user;
  final bool rememberMe;

  const AuthState({
    this.isLoading = false,
    this.errorMessage,
    this.user,
    this.rememberMe = true,
  });

  AuthState copyWith({
    bool? isLoading,
    String? errorMessage,
    AuthUser? user,
    bool? rememberMe,
  }) {
    return AuthState(
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
      user: user ?? this.user,
      rememberMe: rememberMe ?? this.rememberMe,
    );
  }
}

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier({FirebaseAuthService? firebaseAuth, Dio? dio})
      : _firebaseAuth = firebaseAuth ?? FirebaseAuthService(),
        _dio = dio ?? Dio(BaseOptions(
          baseUrl: const String.fromEnvironment(
            'API_BASE_URL',
            defaultValue: kIsWeb
                ? 'http://127.0.0.1:3000/api/v1'
                : 'http://192.168.11.100:3000/api/v1',
          ),
          headers: {'Content-Type': 'application/json'},
        )),
        super(const AuthState());

  final FirebaseAuthService _firebaseAuth;
  final Dio _dio;

  AuthUser _authUserFromResponse(
    Map<String, dynamic> data,
    String fallbackEmail,
  ) {
    final raw = data['user'];
    if (raw is! Map || raw['universityVerified'] is! bool) {
      throw const FormatException('Missing SmartCar verification state');
    }
    final profile = Map<String, dynamic>.from(raw);
    final driverProfile = profile['driverProfile'] is Map
        ? Map<String, dynamic>.from(profile['driverProfile'] as Map)
        : null;
    return AuthUser(
      id: (profile['firebaseUid'] ?? profile['id'] ?? '').toString(),
      email: (profile['email'] ?? fallbackEmail).toString(),
      universityEmail: profile['universityEmail']?.toString(),
      displayName:
          profile['fullName']?.toString() ?? _firebaseAuth.currentUser?.displayName,
      photoUrl: (profile['profilePhotoUrl'] ??
                  profile['photoUrl'] ??
                  profile['profile_photo_url'])
              ?.toString() ??
          _firebaseAuth.currentUser?.photoURL,
      isVerifiedStudent: profile['universityVerified'] == true,
      isUniversityVerified: profile['universityVerified'] == true,
      role: (profile['role'] ?? 'PASSENGER').toString().toUpperCase(),
      activeMode:
          (profile['activeMode'] ?? 'PASSENGER').toString().toUpperCase(),
      driverProfile: driverProfile,
      studentCardUrl: profile['studentCardUrl']?.toString(),
      verificationStatus:
          (profile['verificationStatus'] ?? 'PENDING').toString().toUpperCase(),
    );
  }

  void setRememberMe(bool value) {
    state = state.copyWith(rememberMe: value);
  }

  void clearError() {
    state = state.copyWith(errorMessage: null);
  }

  String _authErrorMessage(Object error) {
    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'invalid-email':
          return 'Enter a valid email address.';
        case 'user-disabled':
          return 'This account has been disabled. Contact support for help.';
        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
        case 'invalid-login-credentials':
          return 'The email address or password is incorrect.';
        case 'email-already-in-use':
          return 'An account already exists for this email address.';
        case 'weak-password':
          return 'Choose a stronger password with at least 8 characters.';
        case 'too-many-requests':
          return 'Too many attempts. Please try again in a few minutes.';
        case 'network-request-failed':
          return 'Unable to reach the service. Check your connection and try again.';
        case 'popup-closed-by-user':
          return 'Google sign-in was cancelled.';
        case 'unauthorized-domain':
          return 'Google sign-in is not enabled for this domain.';
        default:
          return 'Sign-in failed. Please try again.';
      }
    }
    if (error is DioException) {
      if (error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout) {
        return 'Unable to connect to SmartCar. Check your connection and try again.';
      }
      return apiErrorMessage(
        error.response?.data,
        statusCode: error.response?.statusCode,
        fallback: 'We could not complete your request. Please try again.',
      );
    }
    return 'Something went wrong. Please try again.';
  }

  Future<bool> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final emailError = EmailValidator.validateLogin(email);
    if (emailError != null) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: emailError,
      );
      return false;
    }

    state = state.copyWith(isLoading: true, errorMessage: null);

    try {
      final resolution = await _dio.post(
        '/auth/resolve-login-email',
        data: {'email': email.trim()},
      );
      final resolvedEmail = resolution.data is Map
          ? (resolution.data['loginEmail']?.toString() ?? email.trim())
          : email.trim();

      final credential = await _firebaseAuth.signIn(
        email: resolvedEmail,
        password: password,
      );
      final user = credential.user;
      if (user == null) throw Exception('Firebase user unavailable');
      if (!user.emailVerified) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: 'Verify your university email before continuing.',
        );
        return false;
      }

      final idToken = await _firebaseAuth.getIdToken(forceRefresh: true);
      if (idToken == null) throw Exception('Authentication token unavailable');
      final response = await _dio.get(
        '/auth/me',
        options: Options(headers: {'Authorization': 'Bearer $idToken'}),
      );

      final authUser = _authUserFromResponse(
        Map<String, dynamic>.from(response.data as Map),
        user.email ?? email,
      );

      state = state.copyWith(
        isLoading: false,
        user: authUser,
      );
      return true;
    } catch (e) {
      if (e is DioException) {
        final responseData = e.response?.data;
        final message = apiErrorMessage(
          responseData,
          statusCode: e.response?.statusCode,
          fallback: 'Unable to reach SmartCar. Check your connection and try again.',
        );
        state = state.copyWith(
          isLoading: false,
          errorMessage: message,
        );
        return false;
      }
      state = state.copyWith(
        isLoading: false,
        errorMessage: _authErrorMessage(e),
      );
      return false;
    }
  }

  Future<bool> signInWithGoogle({
    Map<String, String>? studentCardPayload,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);

    try {
      final credential = await _firebaseAuth.signInWithGoogle();
      final user = credential.user;
      if (user == null) throw Exception('Firebase user unavailable');
      final googleEmailVerified = user.emailVerified ||
          credential.additionalUserInfo?.providerId == 'google.com';
      if (!googleEmailVerified) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: 'Your Google university email must be verified.',
        );
        return false;
      }

      final idToken = await _firebaseAuth.getIdToken(forceRefresh: true);
      if (idToken == null) throw Exception('Authentication token unavailable');
      final response = await _dio.post(
        '/auth/google',
        data: studentCardPayload ?? const <String, String>{},
        options: Options(headers: {'Authorization': 'Bearer $idToken'}),
      );

      final authUser = _authUserFromResponse(
        Map<String, dynamic>.from(response.data as Map),
        user.email ?? '',
      );

      state = state.copyWith(
        isLoading: false,
        user: authUser,
      );
      return true;
    } catch (e) {
      String message = 'Google sign-in was cancelled or could not be completed.';
      if (e is DioException) {
        if (e.type == DioExceptionType.connectionError ||
            e.type == DioExceptionType.connectionTimeout) {
          message = 'Unable to connect to SmartCar. Check your connection and try again.';
        } else {
          message = apiErrorMessage(
            e.response?.data,
            statusCode: e.response?.statusCode,
            fallback: 'Google sign-in could not be completed. Please try again.',
          );
        }
      } else if (e is FirebaseAuthException) {
        message = _authErrorMessage(e);
      }
      state = state.copyWith(
        isLoading: false,
        errorMessage: message,
      );
      return false;
    }
  }

  Future<bool> signUpWithEmail({
    required String fullName,
    required String university,
    required String email,
    required String password,
    required String accountType,
    String emailType = 'PERSONAL',
    Map<String, String>? studentCardPayload,
    bool isDriver = false,
  }) async {
    final emailError = EmailValidator.validate(email, accountType: accountType);
    if (emailError != null) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: emailError,
      );
      return false;
    }

    state = state.copyWith(isLoading: true, errorMessage: null);

    try {
      final credential = await _firebaseAuth.createUniversityAccount(
        email: email,
        password: password,
      );
      final user = credential.user;
      if (user == null) throw Exception('Firebase user unavailable');
      await user.updateDisplayName(fullName);
      await user.reload();

      final idToken = await _firebaseAuth.getIdToken(forceRefresh: true);
      if (idToken == null) throw Exception('Authentication token unavailable');
      final response = await _dio.post(
        '/auth/register',
        data: {
          'fullName': fullName,
          'university': university,
          'accountType': accountType,
          'emailType': emailType,
          ...?studentCardPayload,
        },
        options: Options(headers: {'Authorization': 'Bearer $idToken'}),
      );

      final authUser = _authUserFromResponse(
        Map<String, dynamic>.from(response.data as Map),
        user.email ?? email,
      );

      state = state.copyWith(
        isLoading: false,
        user: authUser,
      );
      return true;
    } catch (e) {
      String message = _authErrorMessage(e);
      if (e is DioException) {
        final responseData = e.response?.data;
        if (responseData is Map && responseData['error'] is String) {
          message = apiErrorMessage(
            responseData,
            statusCode: e.response?.statusCode,
            fallback: 'Unable to create your account. Please try again.',
          );
        } else if (e.type == DioExceptionType.connectionError) {
          message =
              'Cannot connect to the SmartCar backend. Check API_BASE_URL and backend availability.';
        } else if (e.type == DioExceptionType.connectionTimeout ||
            e.type == DioExceptionType.receiveTimeout) {
          message = 'SmartCar did not respond. Please try again in a moment.';
        } else {
          message = 'Unable to complete your request. Please try again.';
        }
      }
      state = state.copyWith(
        isLoading: false,
        errorMessage: message,
      );
      return false;
    }
  }

  Future<bool> sendPasswordReset(String email) async {
    try {
      await _firebaseAuth.sendPasswordReset(email);
      return true;
    } catch (e) {
      return false;
    }
  }

  Future<bool> refreshProfile() async {
    try {
      final idToken = await _firebaseAuth.getIdToken(forceRefresh: true);
      if (idToken == null) return false;
      final response = await _dio.get(
        '/auth/me',
        options: Options(headers: {'Authorization': 'Bearer $idToken'}),
      );
      final data = Map<String, dynamic>.from(response.data as Map);
      final firebaseUser = _firebaseAuth.currentUser;
      final authUser = _authUserFromResponse(
        data,
        firebaseUser?.email ?? state.user?.email ?? '',
      );
      state = state.copyWith(isLoading: false, errorMessage: null, user: authUser);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('smartcar_active_mode', authUser.activeMode);
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _dioErrorMessage(e, 'Unable to load your profile.'),
      );
      return false;
    }
  }

  Future<bool> verifyUniversity() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final idToken = await _firebaseAuth.getIdToken(forceRefresh: true);
      if (idToken == null) throw Exception('Authentication token unavailable');
      final response = await _dio.post(
        '/auth/verify-university',
        options: Options(headers: {'Authorization': 'Bearer $idToken'}),
      );
      final data = Map<String, dynamic>.from(response.data as Map);
      final authUser = _authUserFromResponse(
        data,
        state.user?.email ?? _firebaseAuth.currentUser?.email ?? '',
      );
      state = state.copyWith(isLoading: false, errorMessage: null, user: authUser);
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _dioErrorMessage(
          e,
          'University verification could not be completed.',
        ),
      );
      return false;
    }
  }

  Future<bool> activateDriver(Map<String, dynamic> driverProfile) async {
    final accountId = state.user?.id;
    if (accountId == null) return false;
    bool sameAccount() => mounted && state.user?.id == accountId;
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final idToken = await _firebaseAuth.getIdToken(forceRefresh: true);
      if (!sameAccount()) return false;
      if (idToken == null) throw Exception('Authentication token unavailable');
      final response = await _dio.post(
        '/auth/driver/activate',
        data: driverProfile,
        options: Options(headers: {'Authorization': 'Bearer $idToken'}),
      );
      if (!sameAccount()) return false;
      final data = Map<String, dynamic>.from(response.data as Map);
      final authUser = _authUserFromResponse(
        data,
        state.user?.email ?? _firebaseAuth.currentUser?.email ?? '',
      );
      state = state.copyWith(isLoading: false, errorMessage: null, user: authUser);

      final prefs = await SharedPreferences.getInstance();
      if (!sameAccount()) return false;
      await prefs.setString('smartcar_active_mode', 'DRIVER');
      return true;
    } catch (e) {
      if (!sameAccount()) return false;
      state = state.copyWith(
        isLoading: false,
        errorMessage: _dioErrorMessage(
          e,
          'Driver Mode could not be activated.',
        ),
      );
      return false;
    }
  }

  Future<bool> switchMode(String activeMode) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final idToken = await _firebaseAuth.getIdToken(forceRefresh: true);
      if (idToken == null) throw Exception('Authentication token unavailable');
      final response = await _dio.put(
        '/auth/mode',
        data: {'activeMode': activeMode},
        options: Options(headers: {'Authorization': 'Bearer $idToken'}),
      );
      final data = Map<String, dynamic>.from(response.data as Map);
      final authUser = _authUserFromResponse(
        data,
        state.user?.email ?? _firebaseAuth.currentUser?.email ?? '',
      );
      state = state.copyWith(isLoading: false, errorMessage: null, user: authUser);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('smartcar_active_mode', authUser.activeMode);
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _dioErrorMessage(e, 'Unable to switch mode.'),
      );
      return false;
    }
  }

  Future<void> signOut() async {
    await _firebaseAuth.signOut();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('smartcar_active_mode');
    state = const AuthState();
  }

  String _dioErrorMessage(Object error, String fallback) {
    if (error is DioException) {
      return apiErrorMessage(
        error.response?.data,
        statusCode: error.response?.statusCode,
        fallback: fallback,
      );
    }
    return fallback;
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier();
});
