class EmailValidator {
  static final RegExp _emailRegExp = RegExp(
    r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
  );

  static String? getAccountType(String? value) {
    if (value == null) return null;
    final trimmed = value.trim().toLowerCase();
    final atIndex = trimmed.lastIndexOf('@');
    if (atIndex == -1) return null;
    final domain = trimmed.substring(atIndex + 1);
    if (domain == 'edu.uiz.ac.ma') return 'STUDENT';
    if (domain == 'uiz.ac.ma') return 'STAFF';
    return null;
  }

  static bool isUniversityEmail(String? value) =>
      getAccountType(value) != null;

  static String? validateStudent(String? value) =>
      validate(value, accountType: 'STUDENT');

  static String? validateStaff(String? value) =>
      validate(value, accountType: 'STAFF');

  static String? validateLogin(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter your campus email';
    }

    final formatError = validate(value);
    if (formatError != null) return formatError;
    if (!isUniversityEmail(value)) {
      return 'Only edu.uiz.ac.ma or uiz.ac.ma are accepted';
    }
    return null;
  }

  static String? validate(String? value, {String? accountType}) {
    if (value == null || value.trim().isEmpty) {
      return 'Enter your email address.';
    }

    final trimmed = value.trim().toLowerCase();

    if (!_emailRegExp.hasMatch(trimmed)) {
      return 'Enter a valid email address.';
    }

    return null;
  }
}
