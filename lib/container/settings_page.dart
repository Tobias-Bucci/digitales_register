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

import 'dart:async';

import 'package:built_collection/built_collection.dart';
import 'package:collection/collection.dart';
import 'package:dr/actions/app_actions.dart';
import 'package:dr/actions/calendar_actions.dart';
import 'package:dr/app_clock.dart';
import 'package:dr/app_state.dart';
import 'package:dr/demo.dart';
import 'package:dr/i18n/app_language.dart';
import 'package:dr/middleware/middleware.dart';
import 'package:dr/theme_controller.dart';
import 'package:dr/ui/legacy_study_data_tile.dart';
import 'package:dr/ui/settings_page_widget.dart';
import 'package:dr/util.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_built_redux/flutter_built_redux.dart';

const DeepCollectionEquality _settingsViewModelEquality =
    DeepCollectionEquality();

/// A page of the settings that other pages open directly.
enum SettingsShortcut { grades, subjectNicks, substituteTeachers }

/// The debug menu exists in debug builds only (#161). It used to appear for
/// the user name "debug" in every build.
@visibleForTesting
bool settingsDebugMenuAvailable = kDebugMode;

class SettingsPageContainer extends StatelessWidget {
  const SettingsPageContainer({super.key, this.shortcut});

  /// Shows only this page of the settings instead of all of them.
  final SettingsShortcut? shortcut;

  @override
  Widget build(BuildContext context) {
    return StoreConnection<AppState, AppActions, SettingsViewModel>(
      builder: (context, vm, actions) {
        return AnimatedBuilder(
          animation: Listenable.merge([themeController, appClock]),
          builder: (context, _) => SettingsPageWidget(
            shortcut: shortcut,
            vm: vm,
            currentThemePreference: themeController.themePreference,
            onSetThemePreference: themeController.setThemePreference,
            onSetLanguage: (language) =>
                actions.settingsActions.setLanguage(language.code),
            onSetNoPassSaving: actions.settingsActions.saveNoPass.call,
            onSetNoDataSaving: actions.settingsActions.saveNoData.call,
            onSetAskWhenDelete:
                actions.settingsActions.askWhenDeleteReminder.call,
            onSetDeleteDataOnLogout:
                actions.settingsActions.deleteDataOnLogout.call,
            onSetSubjectNicks: (map) =>
                actions.settingsActions.subjectNicks(BuiltMap(map)),
            onSetShowCalendarEditNicksBar:
                actions.settingsActions.showCalendarSubjectNicksBar.call,
            onSetShowGradesDiagram:
                actions.settingsActions.showGradesDiagram.call,
            onSetShowAllSubjectsAverage:
                actions.settingsActions.showAllSubjectsAverage.call,
            onSetDashboardMarkNewOrChangedEntries:
                actions.settingsActions.markNotSeenDashboardEntries.call,
            onSetDashboardDeduplicateEntries:
                actions.settingsActions.deduplicateDashboardEntries.call,
            onSetShowDashboardWidgets:
                actions.settingsActions.showDashboardWidgets.call,
            onShowProfile: actions.routingActions.showProfile.call,
            onShowDebug: settingsDebugMenuAvailable
                ? actions.routingActions.showDebug.call
                : null,
            onSetIgnoreForGradesAverage: (list) => actions.settingsActions
                .ignoreSubjectsForAverage(BuiltList(list)),
            onSetFavoriteSubjects: (list) =>
                actions.settingsActions.favoriteSubjects(BuiltList(list)),
            onSetDashboardColorBorders:
                actions.settingsActions.dashboardColorBorders.call,
            onSetCalenderColorBackground:
                actions.settingsActions.calendarColorBackground.call,
            onSetDashboardColorTestsInRed:
                actions.settingsActions.dashboardColorTestsInRed.call,
            onSetSubstituteDetectionEnabled: (enabled) async {
              await actions.settingsActions.substituteDetectionEnabled(enabled);
              await actions.calendarActions.recalculateSubstitutes(
                _substituteDetectionConfig(
                  enabled: enabled,
                  primaryTeachers: vm.substitutePrimaryTeachers,
                  lockedSubjects: vm.substitutePrimaryTeachersLockedSubjects,
                ),
              );
            },
            onSetSubstitutePrimaryTeachers: (map) async {
              final normalized = _normalizedSubstitutePrimaryTeachers(
                vm.allSubjects,
                map,
              );
              await actions.settingsActions.substitutePrimaryTeachers(
                BuiltMap(
                  normalized.map(
                    (key, value) =>
                        MapEntry(key, BuiltList<String>.from(value)),
                  ),
                ),
              );
              await actions.calendarActions.recalculateSubstitutes(
                _substituteDetectionConfig(
                  enabled: vm.substituteDetectionEnabled,
                  primaryTeachers: normalized,
                  lockedSubjects: vm.substitutePrimaryTeachersLockedSubjects,
                ),
              );
            },
            onSetSubstituteKnownTeachers: (teachers) => actions.settingsActions
                .substituteKnownTeachers(BuiltList<String>.from(teachers)),
            onSetSubstitutePrimaryTeachersLockedSubjects: (subjects) =>
                actions.settingsActions.substitutePrimaryTeachersLockedSubjects(
              BuiltList<String>.from(subjects),
            ),
            onSetCalendarSyncEnabled:
                actions.settingsActions.calendarSyncEnabled.call,
            onSetCalendarSyncCalendarId:
                actions.settingsActions.calendarSyncCalendarId.call,
            onRemoveCalendarSyncEvents:
                actions.settingsActions.removeCalendarSyncEvents.call,
            onRecreateMissingCalendarSyncEvents:
                actions.settingsActions.recreateMissingCalendarSyncEvents.call,
            onSetMensaReminderEnabled:
                actions.settingsActions.mensaReminderEnabled.call,
            onSetMensaReminderMinuteOfDay:
                actions.settingsActions.mensaReminderMinuteOfDay.call,
            onSetMensaReminderUrl:
                actions.settingsActions.mensaReminderUrl.call,
            onSetMensaReminderWeekdays: (weekdays) => actions.settingsActions
                .mensaReminderWeekdays(BuiltList<int>.from(weekdays)),
            onSetAssessmentRemindersEnabled:
                actions.settingsActions.assessmentRemindersEnabled.call,
            onSetExamRemindersEnabled:
                actions.settingsActions.examRemindersEnabled.call,
            onSetTestRemindersEnabled:
                actions.settingsActions.testRemindersEnabled.call,
            onSetHomeworkRemindersEnabled:
                actions.settingsActions.homeworkRemindersEnabled.call,
            onSetAssessmentReminderDays: (days) => actions.settingsActions
                .assessmentReminderDays(BuiltList<int>.from(days)),
            onSetAssessmentReminderMinuteOfDay:
                actions.settingsActions.assessmentReminderMinuteOfDay.call,
            onSetAmoledMode: actions.settingsActions.amoledMode.call,
            onSetLegacyDesign: actions.settingsActions.legacyDesign.call,
            onSetAccent: (accent) =>
                unawaited(themeController.setAccent(accent)),
            onSetSubjectTheme: actions.settingsActions.setSubjectTheme.call,
            onSetSimulatedDate: (date) async {
              if (date == null) {
                await appClock.resetSimulatedDate();
              } else {
                await appClock.setSimulatedDate(date);
              }
              final monday = toMonday(now);
              await actions.calendarActions.setCurrentMonday(monday);
              await Future.wait([
                actions.calendarActions.load(monday),
                actions.dashboardActions.refresh(),
              ]);
            },
            onSetDemoAssessmentSettings: (settings) async {
              if (!vm.demoMode) return;
              await setDemoAssessmentSettings(settings);
              clearRuntimeCaches();
              final monday = toMonday(now);
              await Future.wait([
                actions.calendarActions.load(monday),
                actions.dashboardActions.refresh(),
              ]);
            },
            onClearDemoCache: () async {
              if (!vm.demoMode) return;
              await clearDemoCache();
              clearRuntimeCaches();
              final monday = toMonday(now);
              await Future.wait([
                actions.calendarActions.load(monday),
                actions.dashboardActions.refresh(),
              ]);
            },
            onTriggerDemoNotifications: () async {
              if (!vm.demoMode) return;
              await triggerDemoNotifications();
              clearRuntimeCaches();
              // Loads the dashboard and the feed again, as pulling to refresh.
              await actions.dashboardActions.refresh();
            },
            legacyStudyData:
                vm.demoMode ? null : LegacyStudyDataTile(actions: actions),
          ),
        );
      },
      connect: (state) {
        return SettingsViewModel(state);
      },
    );
  }
}

typedef OnSettingChanged<T> = void Function(T newValue);

class SettingsViewModel {
  final String username;
  final Map<String, String> subjectNicks;
  final bool noPassSaving;
  final AppLanguage language;
  final bool noDataSaving;
  final bool askWhenDelete;
  final bool deleteDataOnLogout;
  final bool showCalendarEditNicksBar;
  final bool showGradesDiagram;
  final bool showAllSubjectsAverage;
  final bool dashboardMarkNewOrChangedEntries;
  final bool dashboardDeduplicateEntries;
  final bool showDashboardWidgets;
  final bool showSubjectNicks;
  final bool showGradesSettings;
  final bool showCalendarSubstituteSettings;
  final bool dashboardColorBorders;
  final bool calendarColorBackground;
  final bool dashboardColorTestsInRed;
  final bool substituteDetectionEnabled;
  final bool calendarSyncEnabled;
  final bool mensaReminderEnabled;
  final int mensaReminderMinuteOfDay;
  final String mensaReminderUrl;
  final List<int> mensaReminderWeekdays;
  final bool assessmentRemindersEnabled;
  final bool examRemindersEnabled;
  final bool testRemindersEnabled;
  final bool homeworkRemindersEnabled;
  final List<int> assessmentReminderDays;
  final int assessmentReminderMinuteOfDay;
  final int? calendarSyncCalendarId;
  final bool amoledMode;
  final bool legacyDesign;
  final bool demoMode;
  final List<String> allSubjects;
  final List<String> ignoreForGradesAverage;
  final List<String> favoriteSubjects;
  final Map<String, List<String>> substitutePrimaryTeachers;
  final List<String> substitutePrimaryTeachersLockedSubjects;
  final List<String> allTeachers;
  final BuiltMap<String, SubjectTheme> subjectThemes;
  SettingsViewModel(AppState state)
      : username = state.loginState.username ?? '',
        language = AppLanguage.fromCode(state.settingsState.languageCode),
        noPassSaving = state.settingsState.noPasswordSaving,
        noDataSaving = state.settingsState.noDataSaving,
        askWhenDelete = state.settingsState.askWhenDelete,
        deleteDataOnLogout = state.settingsState.deleteDataOnLogout,
        subjectNicks = state.settingsState.subjectNicks.toMap(),
        showSubjectNicks = state.settingsState.scrollToSubjectNicks,
        showGradesSettings = state.settingsState.scrollToGrades,
        showCalendarSubstituteSettings =
            state.settingsState.scrollToCalendarSubstituteSettings,
        showCalendarEditNicksBar = state.settingsState.showCalendarNicksBar,
        showGradesDiagram = state.settingsState.showGradesDiagram,
        showAllSubjectsAverage = state.settingsState.showAllSubjectsAverage,
        dashboardMarkNewOrChangedEntries =
            state.settingsState.dashboardMarkNewOrChangedEntries,
        dashboardDeduplicateEntries =
            state.settingsState.dashboardDeduplicateEntries,
        showDashboardWidgets = state.settingsState.showDashboardWidgets,
        dashboardColorBorders = state.settingsState.dashboardColorBorders,
        calendarColorBackground = state.settingsState.calendarColorBackground,
        dashboardColorTestsInRed = state.settingsState.dashboardColorTestsInRed,
        substituteDetectionEnabled =
            state.settingsState.substituteDetectionEnabled,
        calendarSyncEnabled = state.settingsState.calendarSyncEnabled,
        mensaReminderEnabled = state.settingsState.mensaReminderEnabled,
        mensaReminderMinuteOfDay = state.settingsState.mensaReminderMinuteOfDay,
        mensaReminderUrl = state.settingsState.mensaReminderUrl,
        mensaReminderWeekdays =
            state.settingsState.mensaReminderWeekdays.toList(),
        assessmentRemindersEnabled =
            state.settingsState.assessmentRemindersEnabled,
        examRemindersEnabled = state.settingsState.examRemindersEnabled,
        testRemindersEnabled = state.settingsState.testRemindersEnabled,
        homeworkRemindersEnabled = state.settingsState.homeworkRemindersEnabled,
        assessmentReminderDays =
            state.settingsState.assessmentReminderDays.toList(),
        assessmentReminderMinuteOfDay =
            state.settingsState.assessmentReminderMinuteOfDay,
        calendarSyncCalendarId = state.settingsState.calendarSyncCalendarId,
        amoledMode = state.settingsState.amoledMode,
        legacyDesign = state.settingsState.legacyDesign,
        allSubjects = _sortedIgnoreCase(state.extractAllSubjects()),
        allTeachers = _mergedTeachers(
          state.extractAllTeachers(),
          state.settingsState.substituteKnownTeachers.toList(),
        ),
        ignoreForGradesAverage =
            state.settingsState.ignoreForGradesAverage.toList(),
        favoriteSubjects = state.settingsState.favoriteSubjects.toList(),
        substitutePrimaryTeachers =
            _normalizedSubstitutePrimaryTeachers(state.extractAllSubjects(), {
          for (final entry
              in state.settingsState.substitutePrimaryTeachers.entries)
            entry.key: entry.value.toList(),
        }),
        substitutePrimaryTeachersLockedSubjects = state
            .settingsState.substitutePrimaryTeachersLockedSubjects
            .toList(),
        subjectThemes = state.settingsState.subjectThemes,
        demoMode = state.isDemo;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is SettingsViewModel &&
            other.username == username &&
            _settingsViewModelEquality.equals(
              other.subjectNicks,
              subjectNicks,
            ) &&
            other.noPassSaving == noPassSaving &&
            other.language == language &&
            other.noDataSaving == noDataSaving &&
            other.askWhenDelete == askWhenDelete &&
            other.deleteDataOnLogout == deleteDataOnLogout &&
            other.showCalendarEditNicksBar == showCalendarEditNicksBar &&
            other.showGradesDiagram == showGradesDiagram &&
            other.showAllSubjectsAverage == showAllSubjectsAverage &&
            other.dashboardMarkNewOrChangedEntries ==
                dashboardMarkNewOrChangedEntries &&
            other.dashboardDeduplicateEntries == dashboardDeduplicateEntries &&
            other.showDashboardWidgets == showDashboardWidgets &&
            other.showSubjectNicks == showSubjectNicks &&
            other.showGradesSettings == showGradesSettings &&
            other.showCalendarSubstituteSettings ==
                showCalendarSubstituteSettings &&
            other.dashboardColorBorders == dashboardColorBorders &&
            other.calendarColorBackground == calendarColorBackground &&
            other.dashboardColorTestsInRed == dashboardColorTestsInRed &&
            other.substituteDetectionEnabled == substituteDetectionEnabled &&
            other.calendarSyncEnabled == calendarSyncEnabled &&
            other.mensaReminderEnabled == mensaReminderEnabled &&
            other.mensaReminderMinuteOfDay == mensaReminderMinuteOfDay &&
            other.mensaReminderUrl == mensaReminderUrl &&
            _settingsViewModelEquality.equals(
              other.mensaReminderWeekdays,
              mensaReminderWeekdays,
            ) &&
            other.assessmentRemindersEnabled == assessmentRemindersEnabled &&
            other.examRemindersEnabled == examRemindersEnabled &&
            other.testRemindersEnabled == testRemindersEnabled &&
            other.homeworkRemindersEnabled == homeworkRemindersEnabled &&
            other.assessmentReminderMinuteOfDay ==
                assessmentReminderMinuteOfDay &&
            _settingsViewModelEquality.equals(
              other.assessmentReminderDays,
              assessmentReminderDays,
            ) &&
            other.calendarSyncCalendarId == calendarSyncCalendarId &&
            other.amoledMode == amoledMode &&
            other.legacyDesign == legacyDesign &&
            other.demoMode == demoMode &&
            _settingsViewModelEquality.equals(other.allSubjects, allSubjects) &&
            _settingsViewModelEquality.equals(
              other.ignoreForGradesAverage,
              ignoreForGradesAverage,
            ) &&
            _settingsViewModelEquality.equals(
              other.favoriteSubjects,
              favoriteSubjects,
            ) &&
            _settingsViewModelEquality.equals(
              other.substitutePrimaryTeachers,
              substitutePrimaryTeachers,
            ) &&
            _settingsViewModelEquality.equals(
              other.substitutePrimaryTeachersLockedSubjects,
              substitutePrimaryTeachersLockedSubjects,
            ) &&
            _settingsViewModelEquality.equals(other.allTeachers, allTeachers) &&
            other.subjectThemes == subjectThemes;
  }

  @override
  int get hashCode => Object.hashAll(<Object?>[
        username,
        _settingsViewModelEquality.hash(subjectNicks),
        noPassSaving,
        language,
        noDataSaving,
        askWhenDelete,
        deleteDataOnLogout,
        showCalendarEditNicksBar,
        showGradesDiagram,
        showAllSubjectsAverage,
        dashboardMarkNewOrChangedEntries,
        dashboardDeduplicateEntries,
        showDashboardWidgets,
        showSubjectNicks,
        showGradesSettings,
        showCalendarSubstituteSettings,
        dashboardColorBorders,
        calendarColorBackground,
        dashboardColorTestsInRed,
        substituteDetectionEnabled,
        calendarSyncEnabled,
        mensaReminderEnabled,
        mensaReminderMinuteOfDay,
        mensaReminderUrl,
        _settingsViewModelEquality.hash(mensaReminderWeekdays),
        assessmentRemindersEnabled,
        examRemindersEnabled,
        testRemindersEnabled,
        homeworkRemindersEnabled,
        _settingsViewModelEquality.hash(assessmentReminderDays),
        assessmentReminderMinuteOfDay,
        calendarSyncCalendarId,
        amoledMode,
        legacyDesign,
        demoMode,
        _settingsViewModelEquality.hash(allSubjects),
        _settingsViewModelEquality.hash(ignoreForGradesAverage),
        _settingsViewModelEquality.hash(favoriteSubjects),
        _settingsViewModelEquality.hash(substitutePrimaryTeachers),
        _settingsViewModelEquality
            .hash(substitutePrimaryTeachersLockedSubjects),
        _settingsViewModelEquality.hash(allTeachers),
        subjectThemes,
      ]);
}

List<String> _mergedTeachers(
  List<String> extractedTeachers,
  List<String> storedTeachers,
) {
  final merged = <String>[];
  for (final teacher in [...extractedTeachers, ...storedTeachers]) {
    if (!merged.any((existing) => equalsIgnoreCase(existing, teacher))) {
      merged.add(teacher);
    }
  }
  return _sortedIgnoreCase(merged);
}

Map<String, List<String>> _normalizedSubstitutePrimaryTeachers(
  Iterable<String> allSubjects,
  Map<String, List<String>> primaryTeachers,
) {
  final normalized = <String, List<String>>{};
  final orderedSubjects = _sortedIgnoreCase({
    ...allSubjects,
    ...primaryTeachers.keys,
  });
  for (final subject in orderedSubjects) {
    final resolvedKey = findStringIgnoreCase(primaryTeachers.keys, subject);
    final teachers = resolvedKey == null
        ? const <String>[]
        : _normalizeTeacherList(primaryTeachers[resolvedKey] ?? const []);
    normalized[resolvedKey ?? subject] = teachers;
  }
  return normalized;
}

List<String> _normalizeTeacherList(Iterable<String> teachers) {
  final normalized = <String>[];
  for (final teacher in teachers) {
    if (teacher.trim().isEmpty) {
      continue;
    }
    if (!containsStringIgnoreCase(normalized, teacher)) {
      normalized.add(teacher);
    }
  }
  return normalized;
}

List<String> _sortedIgnoreCase(Iterable<String> values) {
  final result = values.toList();
  result.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return result;
}

SubstituteDetectionConfig _substituteDetectionConfig({
  required bool enabled,
  required Map<String, List<String>> primaryTeachers,
  required List<String> lockedSubjects,
}) {
  return SubstituteDetectionConfig(
    (b) => b
      ..enabled = enabled
      ..primaryTeachers = MapBuilder<String, BuiltList<String>>(
        primaryTeachers.map(
          (key, value) => MapEntry(key, BuiltList<String>.from(value)),
        ),
      )
      ..lockedSubjects = ListBuilder<String>(lockedSubjects),
  );
}
