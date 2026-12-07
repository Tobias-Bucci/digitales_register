import 'dart:async';

import 'package:built_collection/built_collection.dart';
import 'package:dr/app_state.dart';
import 'package:dr/container/days_container.dart';
import 'package:dr/container/extras_page_container.dart';
import 'package:dr/container/home_page.dart';
import 'package:dr/data.dart';
import 'package:dr/main.dart' show nestedNavKey, scaffoldKey;
import 'package:dr/middleware/middleware.dart';
import 'package:dr/teachino/teachino_api.dart';
import 'package:dr/teachino/teachino_web_data.dart';
import 'package:dr/ui/extras_page.dart';
import 'package:dr/ui/sidebar.dart';
import 'package:dr/ui/teachino/teachino_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import '../support/fake_web_view.dart';
import '../support/test_harness.dart';

const _launchUrl =
    'https://api.app.teachino.io/digreg/main?tenant_id=testschool&school=Test';
final _registerBase = Uri.parse('https://testschool.digitalesregister.it/v2/');
final _signInUrl = Uri.parse(
    'https://api.app.teachino.io/digreg/main?digreg_tenantid=testschool'
    '&code=FAKE-OAUTH-CODE');
const _coursesPage = 'https://app.teachino.io/embed/student/courses/';
const _coursePage = 'https://app.teachino.io/c/acc0de/';

/// The register login Teachino sends the user to when its session ended.
final _registerLogin = '${_registerBase}login?client_id=FAKECLIENTID0001'
    '&&redirect_url='
    '${Uri.encodeComponent('https://api.app.teachino.io/digreg/main?digreg_tenantid=testschool')}';

AppState _state({String? teachinoLaunchUrl}) => AppState((b) {
      b.dashboardState.allDays = ListBuilder<Day>();
      b.loginState
        ..loggedIn = true
        ..username = 'anna';
      b.settingsState.languageCode = 'en';
      b.config = Config((c) => c
        ..userId = 1
        ..autoLogoutSeconds = 300
        ..fullName = 'Anna'
        ..imgSource = ''
        ..isStudentOrParent = true
        ..teachinoLaunchUrl = teachinoLaunchUrl).toBuilder();
    });

/// Signs in as the register would, counting the sign-ins.
class _SignIn {
  int calls = 0;
  Object? error;

  Future<Uri> call() async {
    calls++;
    final error = this.error;
    if (error != null) throw error;
    return _signInUrl;
  }
}

class _Opener {
  final opened = <Uri>[];
  bool succeeds = true;

  Future<bool> call(Uri uri) async {
    opened.add(uri);
    return succeeds;
  }
}

late FakeWebViewPlatform _web;
late _SignIn _signIn;
late _Opener _opener;
late int _clears;

Future<void> _pumpShell(
  WidgetTester tester, {
  required bool newDesign,
  String? teachinoLaunchUrl,
  Widget? home,
  Size size = const Size(412, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = createStore(
    initialState: _state(teachinoLaunchUrl: teachinoLaunchUrl),
    newDesign: newDesign,
  );
  await pumpApp(tester, store: store, home: home ?? DaysContainer());
  await settleFor(tester, duration: const Duration(seconds: 1));
}

Future<void> _open(WidgetTester tester, {bool? inApp}) async {
  scaffoldKey!.currentState!.selectContentWidget(
    TeachinoPage(
      key: UniqueKey(),
      signIn: _signIn.call,
      registerBase: _registerBase,
      openExternal: _opener.call,
      inApp: inApp,
    ),
    Pages.teachino,
  );
  await settleFor(tester, duration: const Duration(seconds: 1));
}

/// The website opens with its list of courses, then the student opens one.
Future<void> _browseToCourse(WidgetTester tester) async {
  await _web.controller.show(_coursesPage);
  expect(await _web.controller.navigate(_coursePage), isTrue);
  await _web.controller.show(_coursePage);
  await tester.pumpAndSettle();
}

bool get _teachinoShown =>
    find.byType(TeachinoWebPage).evaluate().isNotEmpty ||
    find.byType(TeachinoBrowserPage).evaluate().isNotEmpty;

void main() {
  setUp(() async {
    await bootstrapTestEnvironment();
    _web = FakeWebViewPlatform();
    WebViewPlatform.instance = _web;
    _signIn = _SignIn();
    _opener = _Opener();
    _clears = 0;
    teachinoWebDataClearOverride = ({controller}) async => _clears++;
  });

  tearDown(() async {
    teachinoWebDataClearOverride = null;
    await resetTestState();
  });

  group('the entries', () {
    testWidgets('Extras lists Teachino only for a school that has it',
        (tester) async {
      await _pumpShell(tester, newDesign: true);
      scaffoldKey!.currentState!
          .selectContentWidget(const ExtrasPageContainer(), Pages.extras);
      await settleFor(tester, duration: const Duration(seconds: 1));
      expect(find.byType(ExtrasPage), findsOneWidget);
      expect(find.byKey(const Key('extras-teachino')), findsNothing);
    });

    testWidgets('Extras shows Teachino for a school that has it',
        (tester) async {
      await _pumpShell(tester, newDesign: true, teachinoLaunchUrl: _launchUrl);
      scaffoldKey!.currentState!
          .selectContentWidget(const ExtrasPageContainer(), Pages.extras);
      await settleFor(tester, duration: const Duration(seconds: 1));
      expect(find.byKey(const Key('extras-teachino')), findsOneWidget);
    });

    testWidgets('the legacy sidebar lists Teachino for a school that has it',
        (tester) async {
      // Wide enough for the sidebar to stay open beside the page.
      await _pumpShell(tester,
          newDesign: false,
          teachinoLaunchUrl: _launchUrl,
          size: const Size(1280, 900));
      final sidebar = tester.widget<Sidebar>(find.byType(Sidebar));
      expect(sidebar.showTeachino, isNotNull);
      expect(find.text('Teachino'), findsOneWidget);
    });

    testWidgets('the legacy sidebar has no Teachino without the link',
        (tester) async {
      await _pumpShell(tester, newDesign: false, size: const Size(1280, 900));
      final sidebar = tester.widget<Sidebar>(find.byType(Sidebar));
      expect(sidebar.showTeachino, isNull);
    });
  });

  for (final newDesign in [true, false]) {
    final design = newDesign ? 'new design' : 'legacy design';

    group('the website ($design)', () {
      testWidgets('loads the sign-in address in a wiped web view',
          (tester) async {
        await _pumpShell(tester, newDesign: newDesign);
        await _open(tester);

        expect(_signIn.calls, 1);
        // Wiped before anything was loaded.
        expect(_clears, 1);
        expect(_web.controller.loaded, [_signInUrl]);
        expect(_web.controller.javaScriptMode, JavaScriptMode.unrestricted);
        expect(find.byKey(const Key('teachino-web-view')), findsOneWidget);
        // The web view fills the page below its header.
        final webView = tester.getRect(find.byKey(const Key('fake-web-view')));
        final header =
            tester.getRect(find.byKey(const Key('teachino-header-title')));
        expect(webView.top, greaterThanOrEqualTo(header.bottom));
        expect(webView.height, greaterThan(500));
        expect(webView.width, 412);
        expect(find.byKey(const Key('teachino-close')), findsOneWidget);
        expect(find.byKey(const Key('teachino-reload')), findsOneWidget);
        expect(
            find.byKey(const Key('teachino-open-in-browser')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('the close button leaves at once, history or not',
          (tester) async {
        await _pumpShell(tester, newDesign: newDesign);
        await _open(tester);
        await _browseToCourse(tester);

        await tester.tap(find.byKey(const Key('teachino-close')));
        await settleFor(tester, duration: const Duration(seconds: 1));

        expect(_teachinoShown, isFalse);
        expect(_web.controller.goBacks, 0);
        // The session of the visit goes with the page.
        expect(_clears, 2);
        expect(nestedNavKey.currentState!.canPop(), isFalse);
      });

      testWidgets('back goes back in the website first, then leaves',
          (tester) async {
        await _pumpShell(tester, newDesign: newDesign);
        await _open(tester);
        await _browseToCourse(tester);

        // As the system's back button reaches the page (HomePageContent).
        await nestedNavKey.currentState!.maybePop();
        await settleFor(tester, duration: const Duration(seconds: 1));
        expect(_web.controller.goBacks, 1);
        expect(_teachinoShown, isTrue);

        await nestedNavKey.currentState!.maybePop();
        await settleFor(tester, duration: const Duration(seconds: 1));
        expect(_teachinoShown, isFalse);
      });

      testWidgets('Escape goes back like the back button', (tester) async {
        await _pumpShell(tester, newDesign: newDesign);
        await _open(tester);
        await _browseToCourse(tester);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await settleFor(tester, duration: const Duration(seconds: 1));
        expect(_web.controller.goBacks, 1);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await settleFor(tester, duration: const Duration(seconds: 1));
        expect(_teachinoShown, isFalse);
      });
    });
  }

  group('the system back button', () {
    testWidgets('reaches the website through the home page', (tester) async {
      await _pumpShell(tester, newDesign: true, home: HomePage());
      await _open(tester);
      await _browseToCourse(tester);

      await tester.binding.handlePopRoute();
      await settleFor(tester, duration: const Duration(seconds: 1));
      expect(_web.controller.goBacks, 1);
      expect(_teachinoShown, isTrue);

      await tester.binding.handlePopRoute();
      await settleFor(tester, duration: const Duration(seconds: 1));
      expect(_teachinoShown, isFalse);
    });
  });

  group('navigation', () {
    testWidgets('keeps Teachino in the app and sends the rest outside',
        (tester) async {
      await _pumpShell(tester, newDesign: true);
      await _open(tester);
      final web = _web.controller;

      expect(await web.navigate(_coursePage), isTrue);
      expect(await web.navigate('https://files.teachino.io/a/b'), isTrue);
      expect(await web.navigate('https://example.org/page'), isFalse);
      expect(await web.navigate('mailto:teacher@example.org'), isFalse);
      expect(await web.navigate('javascript:alert(1)'), isFalse);
      expect(await web.navigate('intent://scan#Intent;end'), isFalse);
      // Frames of a page are the page's business.
      expect(
          await web.navigate('https://video.example.org/embed',
              isMainFrame: false),
          isTrue);
      await tester.pump();

      expect(_opener.opened, [
        Uri.parse('https://example.org/page'),
        Uri.parse('mailto:teacher@example.org'),
      ]);
      expect(_signIn.calls, 1);
    });

    testWidgets('a link that cannot be opened is reported', (tester) async {
      await _pumpShell(tester, newDesign: true);
      await _open(tester);
      _opener.succeeds = false;

      await _web.controller.navigate('https://example.org/page');
      await tester.pump();
      await tester.pump();
      expect(find.text('The link could not be opened.'), findsOneWidget);
    });

    testWidgets('the register login signs in again once', (tester) async {
      await _pumpShell(tester, newDesign: true);
      await _open(tester);
      await _browseToCourse(tester);

      expect(await _web.controller.navigate(_registerLogin), isFalse);
      await settleFor(tester, duration: const Duration(seconds: 1));
      expect(_signIn.calls, 2);
      expect(_web.controller.loaded, [_signInUrl, _signInUrl]);
      // A session that ends while the page is open is no reason to wipe.
      expect(_clears, 1);
      await _web.controller.show(_coursesPage);
      await tester.pump();

      // Refused again right away: no loop, but a message.
      expect(await _web.controller.navigate(_registerLogin), isFalse);
      await settleFor(tester, duration: const Duration(seconds: 1));
      expect(_signIn.calls, 2);
      expect(find.byKey(const Key('teachino-error')), findsOneWidget);
      expect(find.text('Teachino rejected the sign-in. Try again later.'),
          findsOneWidget);
    });
  });

  group('failures', () {
    testWidgets('a failed sign-in shows a message and tries again',
        (tester) async {
      _signIn.error = const TeachinoNetworkException(TeachinoStep.launch);
      await _pumpShell(tester, newDesign: true);
      await _open(tester);

      expect(find.byKey(const Key('teachino-error')), findsOneWidget);
      expect(
          find.text(
              'Teachino cannot be reached right now. Check your internet connection.'),
          findsOneWidget);
      expect(_web.controller.loaded, isEmpty);

      _signIn.error = null;
      await tester.tap(find.text('Try again'));
      await settleFor(tester, duration: const Duration(seconds: 1));
      expect(_web.controller.loaded, [_signInUrl]);
      expect(find.byKey(const Key('teachino-error')), findsNothing);
    });

    testWidgets('a school without Teachino offers no retry', (tester) async {
      _signIn.error = const TeachinoNotAvailableException();
      await _pumpShell(tester, newDesign: true);
      await _open(tester);

      expect(find.text('Your school does not use Teachino.'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      // Still a way out.
      await tester.tap(find.byKey(const Key('teachino-close')));
      await settleFor(tester, duration: const Duration(seconds: 1));
      expect(_teachinoShown, isFalse);
    });

    testWidgets('a page that does not load shows a message', (tester) async {
      await _pumpShell(tester, newDesign: true);
      await _open(tester);

      _web.controller.fail(WebResourceErrorType.hostLookup);
      await tester.pump();
      expect(find.byKey(const Key('teachino-error')), findsOneWidget);
      expect(find.text('No connection'), findsOneWidget);
    });

    testWidgets('a failed frame inside the page is not the page',
        (tester) async {
      await _pumpShell(tester, newDesign: true);
      await _open(tester);
      await _web.controller.show(_coursesPage);

      _web.controller
          .fail(WebResourceErrorType.hostLookup, isForMainFrame: false);
      await tester.pump();
      expect(find.byKey(const Key('teachino-error')), findsNothing);
    });

    testWidgets('a page that takes too long counts as failed', (tester) async {
      await _pumpShell(tester, newDesign: true);
      await _open(tester);

      await tester.pump(const Duration(seconds: 31));
      expect(find.byKey(const Key('teachino-error')), findsOneWidget);
      expect(
          find.text(
              'Teachino is taking too long to respond. Check your internet connection.'),
          findsOneWidget);
    });

    testWidgets('a session the app has left stays silent', (tester) async {
      _signIn.error = const StaleSessionException();
      await _pumpShell(tester, newDesign: true);
      await _open(tester);

      expect(find.byKey(const Key('teachino-error')), findsNothing);
      expect(_web.controller.loaded, isEmpty);
    });
  });

  group('the header', () {
    testWidgets('opens Teachino in the browser with a new sign-in',
        (tester) async {
      await _pumpShell(tester, newDesign: true);
      await _open(tester);
      await _browseToCourse(tester);

      await tester.tap(find.byKey(const Key('teachino-open-in-browser')));
      await settleFor(tester, duration: const Duration(seconds: 1));
      expect(_signIn.calls, 2);
      expect(_opener.opened, [_signInUrl]);
    });

    testWidgets('reloads the page', (tester) async {
      await _pumpShell(tester, newDesign: true);
      await _open(tester);
      await _web.controller.show(_coursesPage);
      await tester.pump();

      await tester.tap(find.byKey(const Key('teachino-reload')));
      await tester.pump();
      expect(_web.controller.reloads, 1);
    });
  });

  group('without a web view', () {
    for (final newDesign in [true, false]) {
      testWidgets(
          'explains the browser, then opens it signed in '
          '(${newDesign ? 'new' : 'legacy'} design)', (tester) async {
        await _pumpShell(tester, newDesign: newDesign);
        await _open(tester, inApp: false);

        expect(find.byKey(const Key('teachino-browser')), findsOneWidget);
        expect(find.textContaining('also after you sign out of the app'),
            findsOneWidget);
        expect(_signIn.calls, 0);

        await tester.tap(find.text('Open Teachino'));
        await settleFor(tester, duration: const Duration(seconds: 1));
        expect(_signIn.calls, 1);
        expect(_opener.opened, [_signInUrl]);

        await tester.tap(find.byKey(const Key('teachino-close')));
        await settleFor(tester, duration: const Duration(seconds: 1));
        expect(_teachinoShown, isFalse);
      });
    }

    testWidgets('says so when the browser cannot be opened', (tester) async {
      _opener.succeeds = false;
      await _pumpShell(tester, newDesign: true);
      await _open(tester, inApp: false);

      await tester.tap(find.text('Open Teachino'));
      await settleFor(tester, duration: const Duration(seconds: 1));
      expect(find.text('The link could not be opened.'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });
  });
}
