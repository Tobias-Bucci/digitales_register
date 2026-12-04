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
import 'package:dr/app_selectors.dart';
import 'package:dr/app_state.dart';
import 'package:dr/data.dart';
import 'package:dr/utc_date_time.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';
import 'support/test_harness.dart';

/// The dashboard shows copies of the stored days: the selector resolves the
/// labels of own assessment reminders and leaves out blacklisted types, and
/// the favourite subject filters them further. Marking what the user saw as
/// seen has to reach the stored entries from such a copy, or the new entries
/// never go away.
void main() {
  final today = UtcDateTime(2026, 10, 20);

  setUp(() async {
    await bootstrapTestEnvironment(fixedNow: today);
  });
  tearDown(resetTestState);

  Homework grade({bool isChanged = false, bool deleted = false}) =>
      buildHomework(
        id: 7,
        title: 'Schularbeit',
        subtitle: 'Kapitel 3',
        label: 'Mathematik',
        type: HomeworkType.gradeGroup,
        isChanged: isChanged,
        deleted: deleted,
      );

  Homework reminder({bool isChanged = true}) => buildHomework(
        id: 8,
        title: 'Erinnerung',
        subtitle: '/test Mathematik Kapitel 4',
        type: HomeworkType.homework,
        isChanged: isChanged,
      );

  Homework observation() => buildHomework(
        id: 9,
        title: 'Beobachtung',
        label: 'Deutsch',
        type: HomeworkType.observation,
      );

  test('an own assessment reminder, whose label the dashboard resolves', () {
    final store = createStore(
      initialState: AppState((b) => b
        ..dashboardState.allDays = ListBuilder<Day>([
          buildDay(date: today, homework: [grade(), reminder()]),
        ])),
    );
    final shown = appSelectors
        .dashboardDays(store.state)
        .single
        .homework
        .singleWhere((homework) => homework.id == 8);
    expect(shown.label, 'Mathematik',
        reason: 'the dashboard shows a copy with the resolved subject');

    store.actions.dashboardActions.markAsSeen(shown);

    final stored = store.state.dashboardState.allDays!.single.homework
        .singleWhere((homework) => homework.id == 8);
    expect(stored.isChanged, isFalse);
  });

  test('deleted entries of a day with a blacklisted entry', () {
    final store = createStore(
      initialState: AppState((b) => b
        ..dashboardState.blacklist =
            ListBuilder<HomeworkType>([HomeworkType.observation])
        ..dashboardState.allDays = ListBuilder<Day>([
          buildDay(
            date: today,
            homework: [observation()],
            deletedHomework: [
              grade(isChanged: true, deleted: true),
              observation().rebuild((b) => b
                ..id = 10
                ..deleted = true
                ..isChanged = true),
            ],
          ),
        ])),
    );
    final shown = appSelectors.dashboardDays(store.state).single;
    expect(shown.homework, isEmpty, reason: 'the observation is hidden');

    store.actions.dashboardActions.markDeletedHomeworkAsSeen(shown);

    final deleted = store.state.dashboardState.allDays!.single.deletedHomework;
    expect(deleted.first.isChanged, isFalse);
    expect(deleted.last.isChanged, isTrue,
        reason: 'the user never saw the hidden one');
  });

  test('deleted entries of a day filtered by the favourite subject', () {
    final store = createStore(
      initialState: AppState((b) => b
        ..dashboardState.allDays = ListBuilder<Day>([
          buildDay(
            date: today,
            homework: [observation()],
            deletedHomework: [grade(isChanged: true, deleted: true)],
          ),
        ])),
    );
    final day = appSelectors.dashboardDays(store.state).single;
    // As the dashboard filters a day for the subject "Mathematik".
    final filtered = day.rebuild((b) => b..homework.clear());

    store.actions.dashboardActions.markDeletedHomeworkAsSeen(filtered);

    expect(
      store.state.dashboardState.allDays!.single.deletedHomework.single
          .isChanged,
      isFalse,
    );
  });

  test('an entry that a refresh changed in the meantime', () {
    final seenBeforeTheRefresh = grade(isChanged: true);
    // Since the list was built, a field changed that the server does not
    // compare, as the done state.
    final store = createStore(
      initialState: AppState((b) => b
        ..dashboardState.allDays = ListBuilder<Day>([
          buildDay(date: today, homework: [
            seenBeforeTheRefresh.rebuild((b) => b..checked = true),
          ]),
        ])),
    );

    store.actions.dashboardActions.markAsSeen(seenBeforeTheRefresh);

    expect(store.state.dashboardState.allDays!.single.homework.single.isChanged,
        isFalse);
  });

  test('marking twice is harmless and touches nothing else', () {
    final other = buildHomework(id: 70, label: 'Deutsch', isNew: true);
    final store = createStore(
      initialState: AppState((b) => b
        ..dashboardState.allDays = ListBuilder<Day>([
          buildDay(date: today, homework: [grade(isChanged: true), other]),
          buildDay(
            date: today.add(const Duration(days: 1)),
            deletedHomework: [grade(isChanged: true, deleted: true)],
          ),
        ])),
    );
    final day = store.state.dashboardState.allDays!.first;

    store.actions.dashboardActions.markAsSeen(day.homework.first);
    final once = store.state;
    store.actions.dashboardActions.markAsSeen(day.homework.first);

    expect(store.state, once);
    final days = store.state.dashboardState.allDays!;
    expect(days.first.homework.first.isChanged, isFalse);
    expect(days.first.homework.last.isNew, isTrue);
    expect(days.last.deletedHomework.single.isChanged, isTrue);
  });
}
