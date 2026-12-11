import 'package:flutter_test/flutter_test.dart';
import 'package:ipcam/services/discovery.dart';

String response(String addresses, {String name = 'Front%20door'}) =>
    '''
<e:Envelope xmlns:e="http://www.w3.org/2003/05/soap-envelope" xmlns:d="http://schemas.xmlsoap.org/ws/2005/04/discovery"><e:Body><d:ProbeMatches>
<d:ProbeMatch><d:Scopes>onvif://www.onvif.org/name/$name onvif://www.onvif.org/hardware/IPC-1</d:Scopes><d:XAddrs>$addresses</d:XAddrs></d:ProbeMatch>
</d:ProbeMatches></e:Body></e:Envelope>''';

void main() {
  test('parse arbitrary namespace prefixes, names and multiple XAddrs', () {
    final result = parseProbe(
      response('http://8.8.8.8/onvif http://192.168.1.9:8899/device'),
    );
    expect(result.single.endpoint.port, 8899);
    expect(result.single.name, 'Front door');
    expect(result.single.model, 'IPC-1');
  });
  test('ignore public, malformed and credential-bearing endpoints', () {
    for (final address in [
      'https://example.com',
      'not-a-url',
      'http://user:secret@192.168.1.9',
    ]) {
      expect(parseProbe(response(address)), isEmpty);
    }
    expect(() => parseProbe('<bad'), throwsFormatException);
  });
  test('cancelling before scan does not leave active sockets', () async {
    final discovery = CameraDiscovery()..cancel();
    expect(await discovery.scan(duration: Duration.zero), isEmpty);
  });
}
