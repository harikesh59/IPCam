import 'package:flutter_test/flutter_test.dart';
import 'package:ipcam/services/local_network.dart';

void main() {
  test('only private IPv4, link-local and loopback camera addresses pass', () {
    for (final host in [
      '10.0.0.1',
      '172.16.0.1',
      '172.31.255.254',
      '192.168.1.9',
      '169.254.1.1',
      '127.0.0.1',
    ]) {
      expect(isLocalAddress(host), isTrue, reason: host);
    }
    for (final host in [
      '8.8.8.8',
      '172.15.0.1',
      '172.32.0.1',
      '192.169.1.1',
      '0.0.0.0',
      '239.255.255.250',
      'camera.example.com',
      'localhost',
      '::ffff:8.8.8.8',
    ]) {
      expect(isLocalAddress(host), isFalse, reason: host);
    }
  });
  test('reject public URLs, non-camera schemes and invalid ports', () {
    for (final value in [
      'https://example.com/camera',
      'file:///tmp/video',
      'http://192.168.1.9:65536',
      'rtsp://192.168.1.9/live',
      'http://192.168.1.9/#fragment',
    ]) {
      expect(() => localCameraUri(value), throwsFormatException, reason: value);
    }
    expect(
      localCameraUri('rtsp://192.168.1.9:554/ch01.264', allowRtsp: true).host,
      '192.168.1.9',
    );
  });
  test('escape camera credentials without changing the stream address', () {
    final stream = authenticatedStream(
      Uri.parse('rtsp://192.168.1.9/live'),
      'a@b',
      'x:y/#?%',
    );
    expect(stream.host, '192.168.1.9');
    expect(stream.path, '/live');
    expect(Uri.decodeComponent(stream.userInfo.split(':').first), 'a@b');
    expect(Uri.decodeComponent(stream.userInfo.split(':').last), 'x:y/#?%');
    expect(
      () => authenticatedStream(
        Uri.parse('http://192.168.1.9/video.m3u8'),
        '',
        '',
      ),
      throwsFormatException,
    );
  });
}
