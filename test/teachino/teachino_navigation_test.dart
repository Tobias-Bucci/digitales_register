import 'package:dr/teachino/teachino_navigation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_teachino.dart';

final _registerBase = Uri.parse('https://testschool.digitalesregister.it/v2/');

TeachinoNavigation _classify(String url) =>
    classifyTeachinoNavigation(Uri.parse(url), registerBase: _registerBase);

void main() {
  group('Teachino pages', () {
    test('stay in the app', () {
      for (final url in [
        'https://app.teachino.io/embed/student/courses/?token=x',
        'https://app.teachino.io/c/acc0de/',
        'https://api.app.teachino.io/digreg/main?code=x',
        'https://teachino.io/',
        'https://files.teachino.io/abc',
        'https://APP.Teachino.IO/c/x/',
        'https://app.teachino.io:443/c/x/',
        'about:blank',
      ]) {
        expect(_classify(url), TeachinoNavigation.inApp, reason: url);
      }
    });

    test('files of Teachino are told apart', () {
      for (final url in [
        'https://files.teachino.io/a/Worksheet.PDF',
        'https://api.app.teachino.io/file/notes.docx?sig=1',
        'https://app.teachino.io/x/slides.pptx',
      ]) {
        expect(_classify(url), TeachinoNavigation.file, reason: url);
      }
      // A dot alone does not make a file.
      expect(_classify('https://app.teachino.io/c/a.b/'),
          TeachinoNavigation.inApp);
    });

    test('lookalikes are not Teachino', () {
      for (final url in [
        'https://teachino.io.example.org/',
        'https://evilteachino.io/',
        'https://app.teachino.io.evil.org/c/x/',
      ]) {
        expect(_classify(url), TeachinoNavigation.external, reason: url);
      }
      for (final url in [
        'http://app.teachino.io/c/x/',
        'https://app.teachino.io:8443/c/x/',
      ]) {
        expect(isTeachinoWebUri(Uri.parse(url)), isFalse, reason: url);
      }
      // User info hides where a link leads.
      expect(_classify('https://app.teachino.io@example.org/'),
          TeachinoNavigation.blocked);
      expect(_classify('https://user@app.teachino.io/'),
          TeachinoNavigation.blocked);
    });
  });

  test("the register's login means Teachino's session ended", () {
    expect(_classify(fakeRegisterLoginLocation(_registerBase.toString())),
        TeachinoNavigation.reauthenticate);
    // Another page of the register is just another website.
    expect(_classify('${_registerBase}dashboard'), TeachinoNavigation.external);
    // So is the login page of another register.
    expect(
        _classify(fakeRegisterLoginLocation(
            'https://otherschool.digitalesregister.it/v2/')),
        TeachinoNavigation.external);
  });

  test('other websites, mail and phone links leave the app', () {
    for (final url in [
      'https://example.org/page',
      'http://example.org/page',
      'https://www.youtube.com/watch?v=x',
      'mailto:teacher@example.org',
      'tel:+390471000000',
    ]) {
      expect(_classify(url), TeachinoNavigation.external, reason: url);
    }
  });

  test('everything else is refused', () {
    for (final url in [
      'javascript:alert(1)',
      'file:///etc/passwd',
      'intent://scan#Intent;scheme=zxing;end',
      'data:text/html,<p>x</p>',
      'about:config',
      'content://media/external/1',
      'chrome://settings',
    ]) {
      expect(_classify(url), TeachinoNavigation.blocked, reason: url);
    }
  });
}
