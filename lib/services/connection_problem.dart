import 'dart:io';

enum ConnectionProblem {
  network,
  permission,
  credentials,
  onvif,
  codec,
  timeout,
  endpoint,
  stream,
}

String problemMessage(ConnectionProblem problem) => switch (problem) {
  ConnectionProblem.network =>
    'Camera is unreachable. Check its power, address, and network connection.',
  ConnectionProblem.permission => 'The device blocked the connection. Allow IPCam in Local Network privacy settings.',
  ConnectionProblem.credentials => 'The camera rejected its credentials. Update the camera username and password.',
  ConnectionProblem.onvif => 'ONVIF is unavailable or disabled at this address. Check the camera service port and path.',
  ConnectionProblem.codec => 'This video format could not be decoded. Try another profile or H.264 in camera settings.',
  ConnectionProblem.timeout => 'The camera did not respond in time. Retrying when the connection recovers.',
  ConnectionProblem.endpoint =>
    'The camera returned an invalid or non-local address.',
  ConnectionProblem.stream => 'The camera did not provide playable video. Check its stream path and settings.',
};
ConnectionProblem socketProblem(Object error) =>
    error is SocketException && [1, 13].contains(error.osError?.errorCode)
    ? ConnectionProblem.permission
    : ConnectionProblem.network;
ConnectionProblem? playbackProblem(String message) {
  if (RegExp(
    r'\b401\b|unauthorized|authentication failed|\b403\b',
    caseSensitive: false,
  ).hasMatch(message)) {
    return ConnectionProblem.credentials;
  }
  if (RegExp(
    r'no decoder|unsupported codec|failed to initialize.*decoder|codec.*not supported',
    caseSensitive: false,
  ).hasMatch(message)) {
    return ConnectionProblem.codec;
  }
  if (RegExp(
    r'no route to host|connection refused|network.*unreachable',
    caseSensitive: false,
  ).hasMatch(message)) {
    return ConnectionProblem.network;
  }
  if (RegExp(r'timed out|timeout', caseSensitive: false).hasMatch(message)) {
    return ConnectionProblem.timeout;
  }
  return null;
}
