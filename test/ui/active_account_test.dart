// Copyright (C) 2026 Tobias Bucci
//
// This file is part of digitales_register.
//
// digitales_register is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// digitales_register is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with digitales_register.  If not, see <http://www.gnu.org/licenses/>.

// #182: with two children at the same school, the app has to show at a glance
// which account is open. With a single account it stays as it was.

import 'package:built_collection/built_collection.dart';
import 'package:dr/app_state.dart';
import 'package:dr/container/active_account_container.dart';
import 'package:dr/data.dart';
import 'package:dr/ui/app_navigation.dart';
import 'package:dr/ui/dashboard_app_header.dart';
import 'package:dr/ui/profile_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_harness.dart';

const _longName =
    'Maximiliane Theresia Johanna Gruber-Oberhollenzer von Hohenstein';

AppState _signedIn({
  List<String> otherAccounts = const [],
  String? fullName = 'Anna Rossi',
}) =>
    AppState((b) => b
      ..loginState.loggedIn = true
      ..loginState.username = 'anna.rossi'
      ..loginState.otherAccounts = ListBuilder(otherAccounts)
      ..config = fullName == null
          ? null
          : (ConfigBuilder()
            ..autoLogoutSeconds = 300
            ..currentSemesterMaybe = 1
            ..fullName = fullName
            ..imgSource = ''
            ..isStudentOrParent = true
            ..userId = 1));

void main() {
  setUp(bootstrapTestEnvironment);
  tearDown(resetTestState);

  group('activeAccountNameOf', () {
    test('is null with a single account, so nothing new shows', () {
      expect(activeAccountNameOf(_signedIn()), isNull);
    });

    test('is null while nobody is signed in', () {
      expect(
        activeAccountNameOf(AppState((b) => b
          ..loginState.username = 'anna.rossi'
          ..loginState.otherAccounts = ListBuilder(['marco.rossi']))),
        isNull,
      );
    });

    test('names the child with several accounts', () {
      expect(
        activeAccountNameOf(_signedIn(otherAccounts: ['marco.rossi'])),
        'Anna Rossi',
      );
    });

    test('falls back to the user name until the name has loaded', () {
      expect(
        activeAccountNameOf(
            _signedIn(otherAccounts: ['marco.rossi'], fullName: null)),
        'anna.rossi',
      );
    });
  });

  group('dashboard header', () {
    Future<void> pumpHeader(
      WidgetTester tester,
      AppState state, {
      ThemeMode themeMode = ThemeMode.light,
    }) =>
        pumpApp(
          tester,
          store: createStore(initialState: state, newDesign: true),
          themeMode: themeMode,
          home: Scaffold(
            appBar: DashboardAppHeader(
              schoolName: 'WFO Bruneck',
              noInternet: false,
              onRetry: () {},
            ),
          ),
        );

    testWidgets('keeps school and app name with a single account',
        (tester) async {
      await pumpHeader(tester, _signedIn());
      expect(find.byKey(const Key('dashboard-header-account')), findsNothing);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('dashboard-header-school')))
            .data,
        'WFO Bruneck',
      );
      expect(find.text('Digitales Register'), findsOneWidget);
    });

    testWidgets('puts the child first and the school below it', (tester) async {
      await pumpHeader(tester, _signedIn(otherAccounts: ['marco.rossi']));
      final account = find.byKey(const Key('dashboard-header-account'));
      final school = find.byKey(const Key('dashboard-header-school'));
      expect(tester.widget<Text>(account).data, 'Anna Rossi');
      expect(tester.widget<Text>(school).data, 'WFO Bruneck');
      expect(
        tester.getTopLeft(account).dy,
        lessThan(tester.getTopLeft(school).dy),
      );
      // Screen readers say that it is the open account, not just a name.
      // The header reads both lines as one node.
      expect(
        tester.getSemantics(account).label,
        'Aktives Konto: Anna Rossi\nWFO Bruneck',
      );
    });

    for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('cuts off a long name in $themeMode at a large text size',
          (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpHeader(
          tester,
          _signedIn(otherAccounts: ['marco.rossi'], fullName: _longName),
          themeMode: themeMode,
        );
        expect(tester.takeException(), isNull);
        final text = tester
            .widget<Text>(find.byKey(const Key('dashboard-header-account')));
        expect(text.maxLines, 1);
        expect(text.overflow, TextOverflow.ellipsis);
      });
    }
  });

  group('navigation', () {
    Future<void> pumpBar(WidgetTester tester, {String? accountName}) => pumpApp(
          tester,
          store: createStore(newDesign: true),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: FloatingNavigationBar(
                selected: AppDestination.dashboard,
                onSelected: (_) {},
                unreadMessages: 0,
                userIcon: null,
                accountName: accountName,
              ),
            ),
          ),
        );

    String profileLabel(WidgetTester tester) => tester
        .widget<Tooltip>(find.descendant(
          of: find.byKey(const ValueKey('app-navigation-profile')),
          matching: find.byType(Tooltip),
        ))
        .message!;

    testWidgets('the avatar on every page names the open account',
        (tester) async {
      await pumpBar(tester, accountName: 'Anna Rossi');
      expect(profileLabel(tester), 'Profil von Anna Rossi');
    });

    testWidgets('a single account keeps the plain label', (tester) async {
      await pumpBar(tester);
      expect(profileLabel(tester), 'Profil');
    });
  });

  group('profile menu', () {
    Future<void> pumpMenu(
      WidgetTester tester, {
      String name = 'Anna Rossi',
      List<String> otherAccounts = const [],
      ThemeMode themeMode = ThemeMode.light,
    }) =>
        pumpApp(
          tester,
          store: createStore(newDesign: true),
          themeMode: themeMode,
          home: Scaffold(
            body: SingleChildScrollView(
              child: ProfileMenu(
                name: name,
                username: 'anna.rossi',
                account: 'anna.rossi · WFO Bruneck',
                userIcon: null,
                otherAccounts: otherAccounts,
                showProfile: () {},
                showSettings: () {},
                selectAccount: (_) {},
                addAccount: () {},
                removeCurrentAccount: () {},
                logout: () {},
              ),
            ),
          ),
        );

    testWidgets('marks the open account in words, not by colour alone',
        (tester) async {
      await pumpMenu(tester, otherAccounts: ['marco.rossi']);
      final badge = find.byKey(const Key('profile-menu-active-badge'));
      expect(badge, findsOneWidget);
      expect(
        find.descendant(of: badge, matching: find.text('Aktiv')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: badge, matching: find.byIcon(Icons.check_rounded)),
        findsOneWidget,
      );
      // Read out with the rest of the header it is part of.
      expect(
        find.bySemanticsLabel(RegExp(r'^Aktives Konto$', multiLine: true)),
        findsOneWidget,
      );
      // The user name and school below the name tell equal names apart.
      expect(find.text('anna.rossi · WFO Bruneck'), findsOneWidget);
    });

    testWidgets('heads the other accounts as the ones to switch to',
        (tester) async {
      await pumpMenu(tester, otherAccounts: ['marco.rossi']);
      final heading = find.byKey(const Key('profile-menu-switch-heading'));
      expect(tester.widget<Text>(heading).data, 'Konto wechseln');
      expect(
        tester.getTopLeft(heading).dy,
        lessThan(tester
            .getTopLeft(find.byKey(const ValueKey('profile-menu-account-0')))
            .dy),
      );
    });

    testWidgets('stays as it was with a single account', (tester) async {
      await pumpMenu(tester);
      expect(find.byKey(const Key('profile-menu-active-badge')), findsNothing);
      expect(
          find.byKey(const Key('profile-menu-switch-heading')), findsNothing);
    });

    for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('keeps the badge in view beside a long name in $themeMode',
          (tester) async {
        tester.view.physicalSize = const Size(320, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await pumpMenu(
          tester,
          name: _longName,
          otherAccounts: ['marco.rossi'],
          themeMode: themeMode,
        );
        expect(tester.takeException(), isNull);
        final badge =
            tester.getRect(find.byKey(const Key('profile-menu-active-badge')));
        expect(badge.right, lessThanOrEqualTo(320));
        expect(badge.width, greaterThan(0));
      });
    }
  });
}
