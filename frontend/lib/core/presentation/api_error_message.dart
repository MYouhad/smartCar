String apiErrorMessage(
  Object? responseData, {
  int? statusCode,
  required String fallback,
}) {
  final rawError =
      responseData is Map && responseData['error'] is String
          ? (responseData['error'] as String).trim()
          : null;
  if (rawError == null || rawError.isEmpty) return fallback;

  final normalized = rawError.toLowerCase();
  final knownTranslation = switch (normalized) {
    'authentication token required' || 'invalid authentication token' =>
      'Your session has expired. Sign in again to continue.',
    'verified university membership required' =>
      'Verify your university membership before continuing.',
    'driver mode is required for this operation' =>
      'Switch to Driver mode to complete this action.',
    'administrator or support access required' =>
      'You do not have permission to complete this action.',
    'trip not found' || 'vehicle not found' =>
      'This trip or vehicle is no longer available.',
    'vehicle must be approved' =>
      'The vehicle must be approved before you can do this.',
    'vehicle images must be at most 2 mib each' =>
      'Each vehicle image must be 2 MiB or smaller.',
    'invalid vehicle image upload' || 'invalid vehicle image content' =>
      'The vehicle image could not be uploaded. Choose a valid image and try again.',
    'send each image as one file' =>
      'Upload each image as a separate file.',
    _ => null,
  };
  if (knownTranslation != null) return knownTranslation;

  if (_containsNonEnglishCopy(rawError)) {
    return _fallbackForStatus(statusCode, fallback);
  }
  return rawError;
}

String apiDisplayText(Object? value, {required String fallback}) {
  if (value is! String || value.trim().isEmpty) return fallback;
  final rawText = value.trim();
  final translated = switch (rawText.toLowerCase()) {
    'document non conforme.' || 'document non conforme' =>
      'The document did not meet the requirements.',
    'document illisible' => 'The document could not be read.',
    'photo floue' => 'The photo is blurry. Upload a clearer image.',
    _ => null,
  };
  if (translated != null) return translated;
  return _containsNonEnglishCopy(rawText) ? fallback : rawText;
}

bool _containsNonEnglishCopy(String value) =>
    RegExp(r'[^\u0000-\u024f]|[À-ÖØ-öø-ÿ]').hasMatch(value) ||
    RegExp(
      r'\b(?:veuillez|saisissez|ajoutez|choisissez|impossible|erreur|compte|dossier|demande|vérification|connexion|déconnexion|véhicule|trajet|document|conforme|envoyer|réessayer|merci|votre|vos|pour|avec|les|des|une|un|du|dans|est|pas|doit|peut)\b',
      caseSensitive: false,
    ).hasMatch(value);

String _fallbackForStatus(int? statusCode, String fallback) {
  return switch (statusCode) {
      400 => 'Check the information you entered and try again.',
      401 => 'Your session has expired. Sign in again to continue.',
      403 => 'You do not have permission to complete this action.',
      404 => 'The requested information is no longer available.',
      409 => 'This information has changed. Refresh and try again.',
      413 => 'The selected file is too large.',
      final code? when code >= 500 =>
        'The service is temporarily unavailable. Please try again.',
      _ => fallback,
  };
}
