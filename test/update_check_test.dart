import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ai_quota/core/app_version.dart';
import 'package:ai_quota/services/update_check.dart';

class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.body, {this.status = 200});
  final Object body;
  final int status;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) =>
      Future.value(ResponseBody.fromString(
        jsonEncode(body),
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType]
        },
      ));

  @override
  void close({bool force = false}) {}
}

void main() {
  group('版本比较', () {
    test('更高版本', () {
      expect(isNewer('0.6.0', '0.5.0'), isTrue);
      expect(isNewer('1.0.0', '0.9.9'), isTrue);
      expect(isNewer('0.6.1', '0.6.0'), isTrue);
    });

    test('相同或更低', () {
      expect(isNewer('0.5.0', '0.5.0'), isFalse);
      expect(isNewer('0.5.9', '0.6.0'), isFalse);
    });

    test('带后缀也能比', () {
      expect(isNewer('0.6.0-rc.1', '0.5.0'), isTrue);
      expect(isNewer('0.6.0-beta', '0.6.0'), isFalse);
    });

    test('解析不了就保守返回 false', () {
      expect(isNewer('abc', '0.5.0'), isFalse);
      expect(isNewer('0.6.0', 'x'), isFalse);
    });
  });

  test('appVersion 与 pubspec 一致', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final m = RegExp(r'^version:\s*(\S+)', multiLine: true).firstMatch(pubspec);
    expect(m, isNotNull);
    expect(appVersion, m!.group(1)!.split('+').first,
        reason: '改版本时两处都要改，否则更新提示会错');
  });

  group('解析 Release', () {
    test('取 tag、说明与 APK 直链', () async {
      final dio = Dio()
        ..httpClientAdapter = FakeAdapter({
          'tag_name': 'v0.7.0',
          'name': '聚核 v0.7.0',
          'body': '更新说明',
          'html_url': 'https://github.com/x/y/releases/tag/v0.7.0',
          'assets': [
            {'name': 'juhe-0.7.0.apk', 'browser_download_url': 'https://x/a.apk'}
          ],
        });
      final r = await fetchLatestRelease(dio);
      expect(r, isNotNull);
      expect(r!.version, '0.7.0');
      expect(r.apkUrl, 'https://x/a.apk');
      expect(r.body, '更新说明');
    });

    test('没有 apk 附件时退回页面链接', () async {
      final dio = Dio()
        ..httpClientAdapter = FakeAdapter({
          'tag_name': 'v0.7.0',
          'html_url': 'https://x/page',
          'assets': [],
        });
      final r = await fetchLatestRelease(dio);
      expect(r!.apkUrl, isNull);
      expect(r.pageUrl, 'https://x/page');
    });

    test('接口报错返回 null，不炸', () async {
      final dio = Dio()
        ..httpClientAdapter = FakeAdapter({'message': 'rate limited'}, status: 403);
      expect(await fetchLatestRelease(dio), isNull);
    });
  });
}
