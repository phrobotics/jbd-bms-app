/// Temporary Pro unlock helper.
///
/// TODO: Replace these test passwords with Firebase / Manual ID verification
/// without changing the Upgrade or password-dialog UI.
class ProAccessConfig {
  ProAccessConfig._();

  static const testPasswords = {'123456', '0000'};

  static bool accepts(String password) {
    return testPasswords.contains(password.trim());
  }
}
