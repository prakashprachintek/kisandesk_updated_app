class KD {
  static const String devApi = 'https://dev.kisandesk.com/api';
  static const String prodApi = 'https://app.kisandesk.com/api';

  /// Dev server by default. Release builds (Play Store) use production
  /// automatically: dev's TLS certificate is only trusted in debug builds
  /// (see DevHttpOverrides), so a release build on dev couldn't connect.
  /// Override either way with --dart-define=KD_API=<url>.
  static const String api = String.fromEnvironment(
    'KD_API',
    defaultValue: bool.fromEnvironment('dart.vm.product') ? prodApi : devApi,
  );
  // Use the API like this
  //'${KD.api}/<rest content>' ---> e.g '${KD.api}/admin/fetch_mandi_rates'
  //bascially KD.api  = http://13.233.103.50:7000/api

  static Map<String, String> get headers => {
        'Content-Type': 'application/json',
      };
}
