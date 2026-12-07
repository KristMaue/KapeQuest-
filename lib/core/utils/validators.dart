/// Form validators. Each returns null when valid, or a message for the user.
abstract final class Validators {
  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

  static String? email(String? v) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return 'Enter your email address.';
    if (!_email.hasMatch(s)) return 'That email address doesn’t look right.';
    return null;
  }

  static String? password(String? v) {
    final s = v ?? '';
    if (s.isEmpty) return 'Enter a password.';
    if (s.length < 8) return 'Use at least 8 characters.';
    if (!RegExp(r'[A-Za-z]').hasMatch(s) || !RegExp(r'\d').hasMatch(s)) {
      return 'Mix letters and at least one number.';
    }
    return null;
  }

  static String? required(String? v, {String field = 'This field'}) =>
      (v?.trim().isEmpty ?? true) ? '$field is required.' : null;

  static String? displayName(String? v) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return 'Tell us what to call you.';
    if (s.length < 2) return 'Use at least 2 characters.';
    if (s.length > 30) return 'Keep it under 30 characters.';
    return null;
  }

  static String? Function(String?) confirm(String Function() original) =>
      (v) => v != original() ? 'Passwords don’t match.' : null;
}
