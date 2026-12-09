/// Build-time configuration: where the live estate comes from.
///
/// `--dart-define=QUANTLAY_ESTATE_URL=/api` (same origin behind the console's nginx) or an
/// absolute `http://host:8710`. Empty = the board's fixtures only.
class EstateConfig {
  const EstateConfig._();
  static const String estateUrl = String.fromEnvironment('QUANTLAY_ESTATE_URL', defaultValue: '');
  static bool get live => estateUrl.isNotEmpty;
}
