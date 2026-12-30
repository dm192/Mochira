import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mochira/links.dart';
import 'package:mochira/marketplace.dart';

void main() {
  String link(String store) =>
      'mochira://install?store=${Uri.encodeComponent(store)}&work=demo.sakura&version=42';
  final valid = link('https://example.org:8443');
  test('bind to one store, work and exact revision', () {
    final request = InstallLink.parse(valid);
    expect(request.store, 'https://example.org:8443');
    expect(request.version, 42);
    expect(request.work, 'demo.sakura');
    expect(InstallLink.parse(link('http://localhost:8080')).version, 42);
    for (final invalid in [
      for (final s in [
        'https://example.org/a',
        'http://example.org',
        'https://u@example.org',
        'file:///tmp',
        'https://example.org?x=1',
        'http://localhost.example.org',
        'https://example.org#s',
      ])
        link(s),
      '$valid&version=1',
      '$valid&path=/tmp/foo',
      '$valid#x',
      valid.replaceFirst('42', '0'),
      valid.replaceFirst('demo.sakura', '../a'),
      valid.replaceFirst('install', 'apply'),
    ]) {
      expect(
        () => InstallLink.parse(invalid),
        throwsFormatException,
        reason: invalid,
      );
    }
  });
  test(
    'anonymous client rejects redirects, removed or mismatched records and wrong bytes',
    () async {
      Marketplace.token = 'must not leave the configured store';
      addTearDown(() => Marketplace.token = null);
      for (final mode in ['redirect', 'removed', 'work', 'id', 'digest']) {
        var calls = 0;
        final client = MockClient((r) async {
          calls++;
          expect(r.headers.containsKey('Authorization'), isFalse);
          expect(r.followRedirects, isFalse);
          expect(r.url.origin, 'https://example.org:8443');
          if (mode == 'redirect') return http.Response('', 302);
          if (calls == 2) return http.Response('bad data', 200);
          return http.Response(
            jsonEncode({
              'id': mode == 'id' ? 43 : 42,
              'work': mode == 'work' ? 'demo.other' : 'demo.sakura',
              'state': mode == 'removed' ? 'removed' : 'published',
              'sha256': '0' * 64,
            }),
            200,
          );
        });
        await expectLater(
          InstallLink.parse(valid).preview(client, (a, b, c) async {
            fail('unexpected import');
          }),
          throwsA(
            mode == 'redirect' ? isA<HttpException>() : isA<FormatException>(),
          ),
        );
        expect(calls, mode == 'digest' ? 2 : 1);
        client.close();
      }
    },
  );
}
