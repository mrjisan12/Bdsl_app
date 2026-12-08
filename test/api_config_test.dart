import 'dart:async';

import 'package:bdsl/core/config/api_config.dart';
import 'package:bdsl/core/services/bdsl_api_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ApiConfig.setBaseUrl normalizes bare IP, scheme, and port', () {
    ApiConfig.setBaseUrl('192.168.1.50');
    expect(ApiConfig.baseUrl, 'http://192.168.1.50:8000');

    ApiConfig.setBaseUrl('http://192.168.10.247:8000/');
    expect(ApiConfig.baseUrl, 'http://192.168.10.247:8000');
  });

  test('BdslApiClient.friendlyError formats TimeoutException cleanly', () {
    final msg = BdslApiClient.friendlyError(TimeoutException('timed out'));
    expect(msg, contains('timed out'));
  });
}
