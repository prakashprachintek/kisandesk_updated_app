import 'dart:io';

/// Accepts an otherwise-invalid TLS certificate (currently: expired) from
/// the dev/test server only. Installed only in debug builds — see
/// `main.dart` — never for release/profile builds.
class DevHttpOverrides extends HttpOverrides {
  static const _trustedDevHosts = {'dev.kisandesk.com'};

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    client.badCertificateCallback = (cert, host, port) =>
        _trustedDevHosts.contains(host);
    return client;
  }
}
