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

import 'package:built_collection/built_collection.dart';
import 'package:dr/app_state.dart';
import 'package:dr/container/days_container.dart';
import 'package:dr/data.dart';
import 'package:dr/subject_abbreviation.dart';
import 'package:dr/utc_date_time.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';
import 'support/test_harness.dart';

// #184: the user's own subject abbreviations apply everywhere a subject is
// abbreviated, not only in the calendar.
final _today = UtcDateTime(2026, 10, 20);

void main() {
  final nicks = BuiltMap<String, String>({
    'Italienisch': 'Ita',
    'Mathematik': 'Mathe',
    'Physik': '   ',
  });

  group('customSubjectNick', () {
    test('finds the abbreviation of a subject', () {
      expect(customSubjectNick(nicks, 'Italienisch'), 'Ita');
    });

    test('ignores the case of the subject name', () {
      expect(customSubjectNick(nicks, 'italienisch'), 'Ita');
      expect(customSubjectNick(nicks, 'MATHEMATIK'), 'Mathe');
    });

    test('is null without an abbreviation or with a blank one', () {
      expect(customSubjectNick(nicks, 'Musik'), isNull);
      expect(customSubjectNick(nicks, 'Physik'), isNull);
      expect(customSubjectNick(BuiltMap<String, String>(), 'Musik'), isNull);
    });
  });

  group('subjectAbbreviation', () {
    test('prefers the abbreviation of the user', () {
      expect(subjectAbbreviation('Italienisch', nicks), 'Ita');
      expect(
        subjectAbbreviation('Italienisch', nicks, displayName: 'Italian'),
        'Ita',
      );
    });

    test('falls back to the first two letters of the shown name', () {
      expect(subjectAbbreviation('Musik', nicks), 'Mu');
      expect(subjectAbbreviation('Physik', nicks), 'Ph');
      expect(
        subjectAbbreviation('Deutsch', nicks, displayName: 'German'),
        'Ge',
      );
    });

    test('the built-in abbreviations apply as well', () {
      final defaults = BuiltMap<String, String>(defaultSubjectNicks);
      expect(subjectAbbreviation('Italienisch', defaults), 'Ita');
      expect(subjectAbbreviation('Geschichte', defaults), 'Gesch');
    });
  });

  group('dashboard', () {
    setUp(() async {
      await bootstrapTestEnvironment(fixedNow: _today);
    });

    tearDown(resetTestState);

    testWidgets('shows the abbreviation of the user, as the calendar does',
        (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = createStore(
        initialState: AppState((b) {
          b.dashboardState.allDays = ListBuilder<Day>([
            buildDay(date: _today, homework: [
              buildHomework(
                title: 'Hausaufgabe',
                label: 'Italienisch',
                checkable: true,
              ),
              buildHomework(
                id: 2,
                title: 'Hausaufgabe',
                label: 'Musik',
                checkable: true,
              ),
            ]),
          ]);
          b.settingsState.subjectNicks
            ..clear()
            ..addAll({'Italienisch': 'Ita'});
          b.loginState
            ..loggedIn = true
            ..username = 'anna';
          b.noInternet = true;
        }),
        newDesign: true,
      );
      await pumpApp(tester, store: store, home: DaysContainer());
      await settleFor(tester);

      String shown(int id) => tester
          .widget<Text>(find.byKey(ValueKey('compact-row-subject-$id')))
          .data!;
      expect(shown(1), 'Ita');
      expect(shown(2), 'Mu');
      expect(tester.takeException(), isNull);
    });
  });
}
