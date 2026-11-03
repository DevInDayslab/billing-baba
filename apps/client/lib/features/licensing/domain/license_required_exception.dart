/// Thrown when a local or sync mutation is attempted without an active subscription.
class LicenseRequiredException implements Exception {
  LicenseRequiredException([this.message = _defaultMessage]);

  static const _defaultMessage =
      'An active subscription is required to save or change data.';

  final String message;

  @override
  String toString() => message;
}
