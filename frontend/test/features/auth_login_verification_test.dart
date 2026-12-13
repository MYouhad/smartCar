import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/core/services/firebase_auth_service.dart';
import 'package:smartcar/features/authentication/presentation/providers/auth_provider.dart';

class _User extends Fake implements User {
  @override
  String get uid => 'student';
  @override
  String get email => 'student@edu.uiz.ac.ma';
  @override
  bool get emailVerified => true;
  @override
  String? get displayName => null;
  @override
  String? get photoURL => null;
}

class _Credential extends Fake implements UserCredential {
  @override
  final user = _User();
}

class _Auth extends Fake implements FirebaseAuthService {
  @override
  User get currentUser => _User();
  @override
  Future<UserCredential> signIn(
          {required String email, required String password}) async =>
      _Credential();
  @override
  Future<UserCredential> signInWithGoogle() async => _Credential();
  @override
  Future<String> getIdToken({bool forceRefresh = false}) async => 'test';
}

void main() {
  for (final google in [false, true]) {
    for (final verified in [false, true]) {
      test(
          'google=$google keeps server approval=$verified when the next refresh fails',
          () async {
        final dio = Dio();
        var fetched = false;
        dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
          if (request.path == '/auth/resolve-login-email') {
            handler.resolve(Response(
                requestOptions: request, data: {'loginEmail': _User().email}));
          } else if (!fetched) {
            fetched = true;
            handler.resolve(Response(requestOptions: request, data: {
              'user': {
                'firebaseUid': 'student',
                'email': _User().email,
                'universityVerified': verified,
                'verificationStatus': verified ? 'APPROVED' : 'PENDING',
                'universityVerificationStatus': 'NOT_SUBMITTED',
              }
            }));
          } else {
            handler.reject(DioException(
                requestOptions: request,
                type: DioExceptionType.connectionError));
          }
        }));
        final auth = AuthNotifier(firebaseAuth: _Auth(), dio: dio);
        addTearDown(auth.dispose);
        final success = google
            ? await auth.signInWithGoogle()
            : await auth.signInWithEmail(
                email: _User().email, password: 'test');
        expect(success, isTrue);
        expect(auth.state.user?.isUniversityVerified, verified);
        expect(auth.state.user?.verificationStatus,
            verified ? 'APPROVED' : 'PENDING');
        expect(await auth.refreshProfile(), isFalse);
        expect(auth.state.user?.isUniversityVerified, verified);
      });
    }
  }
}
