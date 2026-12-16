/// Pure field validators, shared by the form (inline messages) and the
/// save use case (guard). Each returns null when the value is acceptable.
abstract final class ContactValidators {
  static const maxNameLength = 50;

  static final _email = RegExp(r'^[^\s@]+@[^\s@.]+(\.[^\s@.]+)+$');
  static final _phoneCharacters = RegExp(r'^\+?[0-9 ().-]+$');
  static final _nonDigit = RegExp(r'\D');

  static String? firstName(String? value) {
    final name = value?.trim() ?? '';
    if (name.isEmpty) return 'First name is required';
    return lastName(name);
  }

  static String? lastName(String? value) =>
      (value?.trim().length ?? 0) > maxNameLength
      ? 'Use at most $maxNameLength characters'
      : null;

  static String? email(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Email is required';
    if (!_email.hasMatch(email) || email.contains('..')) {
      return 'Enter a valid email address';
    }
    return null;
  }

  static String? phone(String? value) {
    final phone = value?.trim() ?? '';
    if (phone.isEmpty) return 'Phone number is required';
    final digits = phone.replaceAll(_nonDigit, '').length;
    if (!_phoneCharacters.hasMatch(phone) || digits < 7 || digits > 15) {
      return 'Enter a valid phone number (7 to 15 digits)';
    }
    return null;
  }
}
