import 'dart:convert';

import 'package:dr/teachino/teachino_parsing.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_teachino.dart';

final _registerBase = Uri.parse('https://testschool.digitalesregister.it/v2/');

void main() {
  group('the Teachino link of the register page', () {
    String sidebar(String href) => '''
<ul class="sidebar">
  <li><a href="/v2/#student/dashboard">Dashboard</a></li>
  <li><a href="$href" target="_blank"><img src="teachino.svg" alt="Teachino"> Teachino</a></li>
</ul>''';

    test('is found with any tenant and school name', () {
      expect(findTeachinoLaunchUrl(sidebar(fakeLaunchUrl)), fakeLaunchUrl);
      const other = 'https://api.app.teachino.io/digreg/main'
          '?tenant_id=another-school&school=Another+School';
      expect(findTeachinoLaunchUrl(sidebar(other)), other);
    });

    test('decodes &amp; in the attribute', () {
      final html = sidebar(fakeLaunchUrl.replaceAll('&', '&amp;'));
      expect(findTeachinoLaunchUrl(html), fakeLaunchUrl);
    });

    test('accepts single quotes', () {
      expect(
        findTeachinoLaunchUrl("<a target=_blank href='$fakeLaunchUrl'>T</a>"),
        fakeLaunchUrl,
      );
    });

    test('is absent when the school does not use Teachino', () {
      expect(findTeachinoLaunchUrl(sidebar('/v2/#student/grades')), isNull);
      expect(findTeachinoLaunchUrl(''), isNull);
    });

    test('ignores other hosts, plain http and links without a tenant', () {
      for (final href in [
        'https://api.app.teachino.io.evil.example/digreg/main?tenant_id=x',
        'http://api.app.teachino.io/digreg/main?tenant_id=x',
        'https://api.app.teachino.io/other?tenant_id=x',
        'https://api.app.teachino.io/digreg/main?school=x',
      ]) {
        expect(findTeachinoLaunchUrl(sidebar(href)), isNull, reason: href);
      }
    });
  });

  group('loose query parsing', () {
    test('skips the empty parts of "&&" and "?&"', () {
      expect(parseLooseQuery('a=1&&b=2&'), {'a': '1', 'b': '2'});
      expect(parseLooseQuery('&a=1'), {'a': '1'});
    });

    test('keeps + in raw values and reads it as space elsewhere', () {
      expect(
        parseLooseQuery('t=a+b&s=a+b', rawPlus: {'t'}),
        {'t': 'a+b', 's': 'a b'},
      );
    });

    test('rejects malformed escapes', () {
      expect(parseLooseQuery('a=%zz'), isNull);
      expect(parseLooseQuery('a=%'), isNull);
    });
  });

  group('step 1: the redirect to the register login', () {
    Uri location(String value) =>
        resolveLocation(Uri.parse(fakeLaunchUrl), value)!;

    test('gives client_id and redirect_url despite "&&"', () {
      final login = parseRegisterLoginRedirect(
        location(fakeRegisterLoginLocation(_registerBase.toString())),
        registerBase: _registerBase,
      )!;
      expect(login.clientId, fakeClientId);
      expect(login.redirectUrl,
          'https://api.app.teachino.io/digreg/main?digreg_tenantid=$fakeTenant');
    });

    test('also in another order and with a single "&"', () {
      final login = parseRegisterLoginRedirect(
        location('https://testschool.digitalesregister.it/v2/login'
            '?redirect_url=${Uri.encodeComponent('https://api.app.teachino.io/x')}'
            '&client_id=abc'),
        registerBase: _registerBase,
      )!;
      expect(login.clientId, 'abc');
      expect(login.redirectUrl, 'https://api.app.teachino.io/x');
    });

    test('refuses another host than the register', () {
      expect(
        parseRegisterLoginRedirect(
          location(fakeRegisterLoginLocation(
              'https://other.digitalesregister.it/v2/')),
          registerBase: _registerBase,
        ),
        isNull,
      );
    });

    test('refuses a return address that is not Teachino', () {
      expect(
        parseRegisterLoginRedirect(
          location('https://testschool.digitalesregister.it/v2/login'
              '?client_id=abc&&redirect_url=${Uri.encodeComponent('https://evil.example/x')}'),
          registerBase: _registerBase,
        ),
        isNull,
      );
    });

    test('refuses a redirect without client_id', () {
      expect(
        parseRegisterLoginRedirect(
          location('https://testschool.digitalesregister.it/v2/login'
              '?redirect_url=${Uri.encodeComponent('https://api.app.teachino.io/x')}'),
          registerBase: _registerBase,
        ),
        isNull,
      );
    });

    test('resolves a relative Location', () {
      final resolved = resolveLocation(
          Uri.parse('https://testschool.digitalesregister.it/v2/x'),
          'login?client_id=a');
      expect(resolved.toString(),
          'https://testschool.digitalesregister.it/v2/login?client_id=a');
      expect(resolveLocation(Uri.parse(fakeLaunchUrl), null), isNull);
      expect(resolveLocation(Uri.parse(fakeLaunchUrl), '  '), isNull);
    });
  });

  group('step 2: the code of the register', () {
    test('reads JSON with escaped slashes', () {
      final uri = parseOAuthCodeResponse(fakeOAuthCodeBody)!;
      expect(uri.host, 'api.app.teachino.io');
      expect(uri.queryParameters['code'], fakeCode);
      expect(parseOAuthCodeResponse(jsonDecode(fakeOAuthCodeBody)), uri);
    });

    test('refuses other hosts, missing codes and other shapes', () {
      for (final body in [
        {'redirect_url': 'https://evil.example/digreg/main?code=x'},
        {'redirect_url': 'https://api.app.teachino.io/digreg/main?a=1'},
        {'error': 'no'},
        'not json',
        null,
        <Object?>[],
      ]) {
        expect(parseOAuthCodeResponse(body), isNull, reason: '$body');
      }
    });
  });
}
