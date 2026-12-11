import 'dart:io';

/// Restrict camera connections to literal private addresses. No public DNS calls.
/// shortcut: IPv4 only; add scoped IPv6 discovery when testing IPv6-only cameras.
bool isLocalAddress(String host) {
  final address = InternetAddress.tryParse(host);
  if (address == null || address.type != InternetAddressType.IPv4) return false;
  final b = address.rawAddress;
  return b[0] == 10 ||
      (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
      (b[0] == 192 && b[1] == 168) ||
      (b[0] == 169 && b[1] == 254) ||
      b[0] == 127;
}

Uri localCameraUri(String input, {bool allowRtsp = false}) {
  final uri = Uri.tryParse(input.trim());
  if (uri == null ||
      !isLocalAddress(uri.host) ||
      !['http', 'https', if (allowRtsp) 'rtsp'].contains(uri.scheme) ||
      uri.hasFragment ||
      (uri.hasPort && (uri.port < 1 || uri.port > 65535))) {
    throw const FormatException(
      'Use a local IPv4 address, such as 192.168.1.20. Public addresses and hostnames are not allowed.',
    );
  }
  return uri;
}

Uri authenticatedStream(Uri uri, String username, String password) {
  localCameraUri(uri.toString(), allowRtsp: true);
  if (uri.scheme != 'rtsp') {
    throw const FormatException('The camera must provide an RTSP stream.');
  }
  return username.isEmpty
      ? uri
      : uri.replace(
          userInfo:
              '${Uri.encodeComponent(username)}:${Uri.encodeComponent(password)}',
        );
}
