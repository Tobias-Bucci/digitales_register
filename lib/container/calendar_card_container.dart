// Copyright (C) 2021 Michael Debertol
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

import 'package:dr/actions/app_actions.dart';
import 'package:dr/app_state.dart';
import 'package:dr/data.dart';
import 'package:dr/reminders/local_reminder_assessments.dart';
import 'package:dr/ui/calendar_card.dart';
import 'package:dr/utc_date_time.dart';
import 'package:flutter/material.dart';
import 'package:flutter_built_redux/flutter_built_redux.dart';

class CalendarCardContainer extends StatelessWidget {
  final int hourIndex;
  final UtcDateTime day;

  const CalendarCardContainer({
    super.key,
    required this.hourIndex,
    required this.day,
  });

  @override
  Widget build(BuildContext context) {
    return StoreConnection<AppState, AppActions, CalendarCardViewModel?>(
      builder: (context, state, actions) {
        if (state == null) return const SizedBox.shrink();
        return CalendarCard(
          hour: state.hour,
          subjectNick: state.subjectNick,
          theme: state.theme,
          selected: state.selected,
          onOpenFile: actions.calendarActions.onOpenFile.call,
          noInternet: state.noInternet,
        );
      },
      connect: (state) {
        final CalendarDay? mergedDay =
            calendarDayWithLocalReminderAssessments(state, day) ??
                state.calendarState.days[day];
        // A refresh can remove this row (or the whole day) before the parent
        // list is rebuilt without it; the projection must not index past it.
        if (mergedDay == null || hourIndex >= mergedDay.hours.length) {
          return null;
        }
        final CalendarHour hour = mergedDay.hours[hourIndex];
        final subjectNick = state.settingsState.subjectNicks.entries
            .where((entry) =>
                entry.key.toLowerCase() == hour.subject.toLowerCase())
            .map((entry) => entry.value)
            .firstOrNull;
        final theme = state.settingsState.subjectThemes[hour.subject] ??
            SubjectTheme(
              (SubjectThemeBuilder b) => b
                ..color = Colors.grey.toARGB32()
                ..thick = 1,
            );
        return CalendarCardViewModel(
          hour: hour,
          subjectNick: subjectNick,
          theme: theme,
          selected: state.calendarState.selection?.date == day &&
              state.calendarState.selection?.hour == hour.fromHour,
          noInternet: state.noInternet,
        );
      },
    );
  }
}

class CalendarCardViewModel {
  final CalendarHour hour;
  final String? subjectNick;
  final SubjectTheme theme;
  final bool selected;
  final bool noInternet;

  const CalendarCardViewModel({
    required this.noInternet,
    required this.hour,
    required this.subjectNick,
    required this.theme,
    required this.selected,
  });

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is CalendarCardViewModel &&
            other.hour == hour &&
            other.subjectNick == subjectNick &&
            other.theme == theme &&
            other.selected == selected &&
            other.noInternet == noInternet;
  }

  @override
  int get hashCode => Object.hash(hour, subjectNick, theme, selected, noInternet);
}
