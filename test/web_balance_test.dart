import 'dart:convert';

import 'package:ai_quota/core/credential_endpoint.dart';
import 'package:ai_quota/features/balance/web_balance_summary.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const origin = 'https://site.example';
  const path = '/api/user/self';
  const private = 'fixture-personal-data';

  test('base must be HTTPS and contain no embedded authentication or query', () {
    expect(credentialEndpoint('$origin/subpath')?.origin, origin);
    for (final invalid in ['http://site.example', 'https://user:pass@site.example',
      '$origin?key=$private', '$origin#$private', 'https:///empty',
      'https://site.example\\@other.example', 'https://site.example:99999']) {
      expect(credentialEndpoint(invalid), isNull);
    }
  });

  test('login redirects may return but other origins cannot read a balance', () {
    expect(isBalanceOrigin(origin, '$origin:443/account?login=1'), isTrue);
    for (final invalid in [null, 'about:blank', 'http://site.example',
      '$origin:444/account', '$origin.other.example', 'https://id.example',
      'https://other.example@site.example']) {
      expect(isBalanceOrigin(origin, invalid), isFalse);
    }
  });

  test('only finite numbers under local field names reach the result', () {
    final summary = formatWebBalance(path, jsonEncode({
      'path': private, 'status': 200, 'body': private, 'error': private,
      'values': {'data.quota': 12.5, 'data.used_quota': private, 'email': private},
    }));
    expect(summary, contains('12.5'));
    expect(summary, isNot(contains(private)));
  });

  test('no raw-data fallback for bad JSON, status, errors or unlisted paths', () {
    for (final raw in [null, private, {'error': private},
      jsonEncode({'status': private, 'body': private}),
      jsonEncode({'status': 403, 'values': {'data.quota': private}}),
      jsonEncode({'status': 200, 'body': private})]) {
      expect(formatWebBalance(path, raw), isNot(contains(private)));
    }
    expect(formatWebBalance(private, '{"status":200}'), isNot(contains(private)));
  });
}
