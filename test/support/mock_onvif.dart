import 'dart:convert';
import 'dart:io';

import 'package:xml/xml.dart';

/// A deterministic local camera, shared by protocol tests and manual UI QA.
class MockOnvifCamera {
  HttpServer? _server;
  final requests = <String>[];
  final paths = <String>[];
  final requestedProfiles = <String>[];
  String streamHost = '127.0.0.1';
  bool redirect = false;
  bool requireBasicAuth = false;
  bool rejectWsSecurity = false;
  bool media2Only = false;
  bool ptz = false;
  final movementRequests = <String>[];
  bool dualService = false;
  String get endpoint => 'http://127.0.0.1:${_server!.port}/custom/device';

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen((request) async {
      final xml = await utf8.decoder.bind(request).join();
      final body = XmlDocument.parse(xml).descendants
          .whereType<XmlElement>()
          .firstWhere((e) => e.name.local == 'Body');
      final operation = body.childElements.first.name.local;
      requests.add(operation);
      if (operation == 'ContinuousMove') movementRequests.add(xml);
      if (operation == 'GetStreamUri') {
        requestedProfiles.add(
          body.descendants
              .whereType<XmlElement>()
              .firstWhere((element) => element.name.local == 'ProfileToken')
              .innerText,
        );
      }
      paths.add(request.uri.path);
      if (rejectWsSecurity) {
        request.response.statusCode = HttpStatus.internalServerError;
        request.response.write(
          '<s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope"><s:Body><s:Fault><s:Code><s:Value>s:Sender</s:Value><s:Subcode><s:Value>ter:NotAuthorized</s:Value></s:Subcode></s:Code><s:Reason><s:Text>Camera rejected authentication</s:Text></s:Reason></s:Fault></s:Body></s:Envelope>',
        );
      } else if (redirect) {
        request.response.statusCode = HttpStatus.temporaryRedirect;
        request.response.headers.set(
          'location',
          'https://example.com/should-never-be-contacted',
        );
      } else if (requireBasicAuth &&
          request.headers.value('authorization') !=
              'Basic ${base64Encode(utf8.encode('viewer:secret'))}') {
        request.response.statusCode = HttpStatus.unauthorized;
        request.response.headers.set(
          'www-authenticate',
          'Basic realm="camera"',
        );
      } else {
        request.response.headers.contentType = ContentType(
          'application',
          'soap+xml',
          charset: 'utf-8',
        );
        final port = _server!.port;
        final response = switch (operation) {
          'GetSystemDateAndTime' => '<tds:GetSystemDateAndTimeResponse><tds:SystemDateAndTime><tt:DateTimeType>NTP</tt:DateTimeType><tt:DaylightSavings>false</tt:DaylightSavings></tds:SystemDateAndTime></tds:GetSystemDateAndTimeResponse>',
          'GetServices' =>
            '<tds:GetServicesResponse>${ifMedia1(port)}${ifMedia2(port)}${ptz ? _ptzService(port) : ''}</tds:GetServicesResponse>',
          'GetProfiles' =>
            '<trt:GetProfilesResponse>${media2Only ? _profile2() : _profile('low', 640, 360) + _profile('high', 1280, 720)}</trt:GetProfilesResponse>',
          'GetStreamUri' =>
            '<trt:GetStreamUriResponse><trt:MediaUri><tt:Uri>rtsp://$streamHost:8554/test</tt:Uri><tt:InvalidAfterConnect>false</tt:InvalidAfterConnect><tt:InvalidAfterReboot>false</tt:InvalidAfterReboot><tt:Timeout>PT60S</tt:Timeout></trt:MediaUri></trt:GetStreamUriResponse>',
          'GetConfigurationOptions' => '<tptz:GetConfigurationOptionsResponse><tptz:PTZConfigurationOptions><tt:Spaces><tt:ContinuousPanTiltVelocitySpace><tt:URI>http://www.onvif.org/ver10/tptz/PanTiltSpaces/VelocityGenericSpace</tt:URI><tt:XRange><tt:Min>-1</tt:Min><tt:Max>1</tt:Max></tt:XRange><tt:YRange><tt:Min>-1</tt:Min><tt:Max>1</tt:Max></tt:YRange></tt:ContinuousPanTiltVelocitySpace></tt:Spaces><tt:PTZTimeout><tt:Min>PT1S</tt:Min><tt:Max>PT10S</tt:Max></tt:PTZTimeout></tptz:PTZConfigurationOptions></tptz:GetConfigurationOptionsResponse>',
          'GetPresets' => '<tptz:GetPresetsResponse><tptz:Preset token="home"><tt:Name>Front door</tt:Name></tptz:Preset></tptz:GetPresetsResponse>',
          'ContinuousMove' => '<tptz:ContinuousMoveResponse/>',
          'GotoPreset' => '<tptz:GotoPresetResponse/>',
          _ => throw StateError('Unexpected ONVIF call: $operation'),
        };
        request.response.write(
          '''<s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope" xmlns:tds="http://www.onvif.org/ver10/device/wsdl" xmlns:tt="http://www.onvif.org/ver10/schema" xmlns:trt="http://www.onvif.org/ver10/media/wsdl" xmlns:tptz="http://www.onvif.org/ver20/ptz/wsdl"><s:Body>$response</s:Body></s:Envelope>''',
        );
      }
      await request.response.close();
    });
  }

  String _ptzService(int port) =>
      '<tds:Service><tds:Namespace>http://www.onvif.org/ver20/ptz/wsdl</tds:Namespace><tds:XAddr>http://127.0.0.1:$port/ptz</tds:XAddr><tds:Version><tt:Major>2</tt:Major><tt:Minor>0</tt:Minor></tds:Version></tds:Service>';
  String ifMedia1(int port) => media2Only ? '' : _service(10, port, 'media');
  String ifMedia2(int port) =>
      media2Only || dualService ? _service(20, port, 'media2') : '';
  String _service(int version, int port, String path) =>
      '<tds:Service><tds:Namespace>http://www.onvif.org/ver$version/media/wsdl</tds:Namespace><tds:XAddr>http://127.0.0.1:$port/$path</tds:XAddr><tds:Version><tt:Major>2</tt:Major><tt:Minor>0</tt:Minor></tds:Version></tds:Service>';
  String _profile2() =>
      '<trt:Profiles token="media2-high" fixed="true"><tt:Name>High</tt:Name><tt:Configurations><tt:VideoEncoder token="encoder"><tt:Encoding>H265</tt:Encoding><tt:Resolution><tt:Width>2560</tt:Width><tt:Height>1440</tt:Height></tt:Resolution></tt:VideoEncoder></tt:Configurations></trt:Profiles>';

  String _profile(String token, int width, int height) =>
      '''
<trt:Profiles token="$token" fixed="true"><tt:Name>$token stream</tt:Name>
<tt:VideoEncoderConfiguration token="encoder-$token"><tt:Name>$token</tt:Name><tt:UseCount>1</tt:UseCount><tt:Encoding>H264</tt:Encoding><tt:Resolution><tt:Width>$width</tt:Width><tt:Height>$height</tt:Height></tt:Resolution></tt:VideoEncoderConfiguration></trt:Profiles>''';

  Future<void> close() async => _server?.close(force: true);
}
