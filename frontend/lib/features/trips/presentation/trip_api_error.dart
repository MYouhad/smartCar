import 'package:dio/dio.dart';

import '../../../core/presentation/api_error_message.dart';

String tripApiErrorMessage(Object error, String fallback) {
  if (error is! DioException) {
    return apiErrorMessage(error, fallback: fallback);
  }
  switch (error.response?.statusCode) {
    case 400:
      return 'The trip details were not accepted. Check the information and try again.';
    case 401:
      return 'Your session has expired. Sign in to SmartCar again.';
    case 403:
      return 'Your account cannot complete this action.';
    case 404:
      return 'This trip or its vehicle is no longer available.';
    case 409:
      return apiErrorMessage(
        error.response?.data,
        statusCode: error.response?.statusCode,
        fallback: 'This trip has changed. Refresh and try again.',
      );
  }
  return switch (error.type) {
    DioExceptionType.connectionError ||
    DioExceptionType.connectionTimeout ||
    DioExceptionType.receiveTimeout ||
    DioExceptionType.sendTimeout =>
      'Unable to connect to SmartCar. Check your connection and try again.',
    _ => apiErrorMessage(
        error.response?.data,
        statusCode: error.response?.statusCode,
        fallback: fallback,
      ),
  };
}
