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

import 'package:built_collection/built_collection.dart';
import 'package:dr/analytics_service.dart';
import 'package:dr/app_clock.dart';
import 'package:dr/app_state.dart';
import 'package:dr/app_subject_translation_controller.dart';
import 'package:dr/calendar_sync_service.dart';
import 'package:dr/container/dashboard_overview.dart';
import 'package:dr/container/export_container.dart';
import 'package:dr/container/settings_page.dart';
import 'package:dr/demo.dart';
import 'package:dr/external_links.dart';
import 'package:dr/i18n/app_language.dart';
import 'package:dr/i18n/app_localizations.dart';
import 'package:dr/legal_links.dart';
import 'package:dr/platform_adapter.dart';
import 'package:dr/theme/app_palette.dart';
import 'package:dr/theme_controller.dart';
import 'package:dr/tutorial/tutorial_service.dart';
import 'package:dr/ui/about_app_dialog.dart';
import 'package:dr/ui/accent_picker.dart';
import 'package:dr/ui/autocomplete_options.dart';
import 'package:dr/ui/committed_deleteable.dart';
import 'package:dr/ui/credits_page.dart';
import 'package:dr/ui/dialog.dart';
import 'package:dr/ui/glass_page.dart' show GlassPanel;
import 'package:dr/ui/glass_segmented_control.dart';
import 'package:dr/ui/glass_surface.dart' show DesignTokens, showGlassSheet;
import 'package:dr/ui/network_protocol_page.dart';
import 'package:dr/ui/privacy_consent_dialog.dart';
import 'package:dr/ui/privacy_data_details_page.dart';
import 'package:dr/ui/readable_content.dart';
import 'package:dr/ui/reminder_settings.dart';
import 'package:dr/ui/school_notification_settings.dart';
import 'package:dr/ui/settings_page_new.dart';
import 'package:dr/ui/subject_swatch_picker.dart';
import 'package:dr/util.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:responsive_scaffold/responsive_scaffold.dart';

part 'settings/calendar_sync_page.dart';
part 'settings/favorite_subjects_page.dart';
part 'settings/grades_settings_page.dart';
part 'settings/subject_colors_page.dart';
part 'settings/subject_entry.dart';
part 'settings/subject_nicks_page.dart';
part 'settings/substitute_settings_page.dart';

enum _Theme {
  light,
  dark,
  amoled,
  followDevice,
}

class SettingsPageWidget extends StatefulWidget {
  final OnSettingChanged<bool> onSetNoPassSaving;
  final OnSettingChanged<bool> onSetNoDataSaving;
  final OnSettingChanged<bool> onSetAskWhenDelete;
  final OnSettingChanged<bool> onSetDeleteDataOnLogout;
  final OnSettingChanged<bool> onSetShowCalendarEditNicksBar;
  final OnSettingChanged<bool> onSetShowGradesDiagram;
  final OnSettingChanged<bool> onSetShowAllSubjectsAverage;
  final OnSettingChanged<bool> onSetDashboardMarkNewOrChangedEntries;
  final OnSettingChanged<bool> onSetDashboardDeduplicateEntries;
  final OnSettingChanged<bool> onSetShowDashboardWidgets;
  final OnSettingChanged<AppThemePreference> onSetThemePreference;
  final OnSettingChanged<AppLanguage> onSetLanguage;
  final OnSettingChanged<bool> onSetDashboardColorBorders;
  final OnSettingChanged<bool> onSetCalenderColorBackground;
  final OnSettingChanged<bool> onSetDashboardColorTestsInRed;
  final OnSettingChanged<bool> onSetSubstituteDetectionEnabled;
  final OnSettingChanged<Map<String, List<String>>>
      onSetSubstitutePrimaryTeachers;
  final OnSettingChanged<List<String>> onSetSubstituteKnownTeachers;
  final OnSettingChanged<List<String>>
      onSetSubstitutePrimaryTeachersLockedSubjects;
  final Future<void> Function(bool enabled) onSetCalendarSyncEnabled;
  final Future<void> Function(int? calendarId) onSetCalendarSyncCalendarId;
  final Future<void> Function() onRemoveCalendarSyncEvents;
  final Future<void> Function() onRecreateMissingCalendarSyncEvents;
  final OnSettingChanged<bool> onSetMensaReminderEnabled;
  final OnSettingChanged<int> onSetMensaReminderMinuteOfDay;
  final OnSettingChanged<String> onSetMensaReminderUrl;
  final OnSettingChanged<List<int>> onSetMensaReminderWeekdays;
  final OnSettingChanged<bool> onSetAssessmentRemindersEnabled;
  final OnSettingChanged<bool> onSetExamRemindersEnabled;
  final OnSettingChanged<bool> onSetTestRemindersEnabled;
  final OnSettingChanged<bool> onSetHomeworkRemindersEnabled;
  final OnSettingChanged<List<int>> onSetAssessmentReminderDays;
  final OnSettingChanged<int> onSetAssessmentReminderMinuteOfDay;
  final OnSettingChanged<bool> onSetAmoledMode;
  final OnSettingChanged<bool> onSetLegacyDesign;
  final OnSettingChanged<AppAccent> onSetAccent;
  final OnSettingChanged<MapEntry<String, SubjectTheme>> onSetSubjectTheme;
  final OnSettingChanged<Map<String, String>> onSetSubjectNicks;
  final OnSettingChanged<List<String>> onSetIgnoreForGradesAverage;
  final OnSettingChanged<List<String>> onSetFavoriteSubjects;
  final VoidCallback onShowProfile;

  /// Null hides the button to the debug menu.
  final VoidCallback? onShowDebug;
  final SettingsViewModel vm;
  final AppThemePreference currentThemePreference;
  final Future<void> Function(DateTime? date) onSetSimulatedDate;
  final Future<void> Function(DemoAssessmentSettings settings)
      onSetDemoAssessmentSettings;
  final Future<void> Function() onClearDemoCache;
  final Future<void> Function() onTriggerDemoNotifications;

  /// A line about older learning notes that belong to no account, if any.
  final Widget? legacyStudyData;

  /// Shows only this page of the settings, opened directly by another page.
  final SettingsShortcut? shortcut;

  const SettingsPageWidget({
    super.key,
    this.shortcut,
    required this.onSetNoPassSaving,
    required this.onSetNoDataSaving,
    required this.onSetAskWhenDelete,
    required this.onSetDeleteDataOnLogout,
    required this.onSetShowCalendarEditNicksBar,
    required this.onSetShowGradesDiagram,
    required this.onSetShowAllSubjectsAverage,
    required this.onSetDashboardMarkNewOrChangedEntries,
    required this.onSetDashboardDeduplicateEntries,
    required this.onSetShowDashboardWidgets,
    required this.onSetThemePreference,
    required this.onSetLanguage,
    required this.onSetSubjectNicks,
    required this.vm,
    required this.onShowProfile,
    required this.onShowDebug,
    required this.onSetIgnoreForGradesAverage,
    required this.onSetDashboardColorBorders,
    required this.onSetCalenderColorBackground,
    required this.onSetSubjectTheme,
    required this.onSetDashboardColorTestsInRed,
    required this.onSetSubstituteDetectionEnabled,
    required this.onSetSubstitutePrimaryTeachers,
    required this.onSetSubstituteKnownTeachers,
    required this.onSetSubstitutePrimaryTeachersLockedSubjects,
    required this.onSetCalendarSyncEnabled,
    required this.onSetCalendarSyncCalendarId,
    required this.onRemoveCalendarSyncEvents,
    required this.onRecreateMissingCalendarSyncEvents,
    required this.onSetMensaReminderEnabled,
    required this.onSetMensaReminderMinuteOfDay,
    required this.onSetMensaReminderUrl,
    required this.onSetMensaReminderWeekdays,
    required this.onSetAssessmentRemindersEnabled,
    required this.onSetExamRemindersEnabled,
    required this.onSetTestRemindersEnabled,
    required this.onSetHomeworkRemindersEnabled,
    required this.onSetAssessmentReminderDays,
    required this.onSetAssessmentReminderMinuteOfDay,
    required this.onSetAmoledMode,
    required this.onSetLegacyDesign,
    required this.onSetAccent,
    required this.onSetFavoriteSubjects,
    required this.currentThemePreference,
    required this.onSetSimulatedDate,
    required this.onSetDemoAssessmentSettings,
    required this.onClearDemoCache,
    required this.onTriggerDemoNotifications,
    this.legacyStudyData,
  });

  @override
  _SettingsPageWidgetState createState() => _SettingsPageWidgetState();
}

class _SettingsPageWidgetState extends State<SettingsPageWidget> {
  late bool _translateSubjectsEnabled;
  late Future<List<CalendarSyncCalendar>> _calendarSyncCalendarsFuture;
  bool _handledSubjectNicksIntent = false;
  bool _handledGradesIntent = false;
  bool _handledCalendarSubstituteIntent = false;
  DemoAssessmentSettings _demoAssessmentSettings = const DemoAssessmentSettings(
    range: DemoAssessmentRange.fullYear,
    customCount: 8,
  );

  List<String> get subjectsWithoutNick => widget.vm.allSubjects
      .where((element) => !widget.vm.subjectNicks.keys.contains(element))
      .toList();
  List<String> get notYetIgnoredForAverageSubjects => widget.vm.allSubjects
      .where((element) => !widget.vm.ignoreForGradesAverage.contains(element))
      .toList();
  List<String> get notYetFavoriteSubjects => widget.vm.allSubjects
      .where(
        (element) =>
            !containsSubjectIgnoreCase(widget.vm.favoriteSubjects, element),
      )
      .toList();

  @override
  void initState() {
    _translateSubjectsEnabled = appSubjectTranslationController.enabled;
    _calendarSyncCalendarsFuture = _loadCalendarSyncCalendars();
    if (widget.vm.demoMode) {
      getDemoAssessmentSettings().then((settings) {
        if (mounted) setState(() => _demoAssessmentSettings = settings);
      });
    }
    super.initState();
    _handleScrollIntents();
  }

  @override
  void didUpdateWidget(covariant SettingsPageWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.vm.showSubjectNicks) {
      _handledSubjectNicksIntent = false;
    }
    if (!widget.vm.showGradesSettings) {
      _handledGradesIntent = false;
    }
    if (!widget.vm.showCalendarSubstituteSettings) {
      _handledCalendarSubstituteIntent = false;
    }
    if (oldWidget.vm.calendarSyncEnabled != widget.vm.calendarSyncEnabled ||
        oldWidget.vm.calendarSyncCalendarId !=
            widget.vm.calendarSyncCalendarId) {
      // The open details page shows the new target instead of the old one.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _calendarSyncDetailsRoute?.changedExternalState();
      });
    }
    _handleScrollIntents();
  }

  void _handleScrollIntents() {
    // The page asked for is already shown, see [SettingsPageWidget.shortcut].
    if (widget.shortcut != null) return;
    if (widget.vm.showSubjectNicks && !_handledSubjectNicksIntent) {
      _handledSubjectNicksIntent = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await _openSubjectNicksPage(showAddDialogOnStart: true);
      });
    }
    if (widget.vm.showGradesSettings && !_handledGradesIntent) {
      _handledGradesIntent = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await _openGradesSettingsPage();
      });
    }
    if (widget.vm.showCalendarSubstituteSettings &&
        !_handledCalendarSubstituteIntent) {
      _handledCalendarSubstituteIntent = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await _openSubstituteSettingsPage();
      });
    }
  }

  Future<List<CalendarSyncCalendar>> _loadCalendarSyncCalendars() {
    return CalendarSyncService.loadWritableCalendars();
  }

  void _refreshCalendarSyncCalendars() {
    setState(() {
      _calendarSyncCalendarsFuture = _loadCalendarSyncCalendars();
    });
    _calendarSyncDetailsRoute?.changedExternalState();
  }

  void _showCalendarSyncError(String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger
      ?..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _calendarSyncMessageForResult(
    AppLocalizations l10n,
    CalendarSyncEnableResult result,
  ) {
    return switch (result) {
      CalendarSyncEnableResult.permissionDenied => l10n.text(
          'calendarSync.permissionDenied',
        ),
      CalendarSyncEnableResult.noWritableCalendar => l10n.text(
          'calendarSync.noWritableCalendar',
        ),
      _ => l10n.text('calendarSync.unavailable'),
    };
  }

  Future<CalendarSyncCalendar?> _showCalendarSyncCalendarDialog(
    List<CalendarSyncCalendar> calendars,
  ) {
    final defaultCalendar = calendars.firstWhere(
      (calendar) => calendar.isPrimary,
      orElse: () => calendars.first,
    );
    final savedId = widget.vm.calendarSyncCalendarId;
    final savedMissing =
        savedId != null && !calendars.any((calendar) => calendar.id == savedId);
    // A saved calendar that disappeared must not preselect another one: the
    // user has to choose the new target explicitly.
    int? selectedId = savedMissing ? null : savedId ?? defaultCalendar.id;
    final l10n = context.l10n;
    Widget choices(BuildContext context, StateSetter setDialogState) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.text('settings.calendarSync.select.subtitle'),
            ),
            if (savedMissing) ...[
              const SizedBox(height: 12),
              Text(
                l10n.text('settings.calendarSync.select.missing'),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 12),
            RadioGroup<int>(
              groupValue: selectedId,
              onChanged: (value) {
                if (value == null) {
                  return;
                }
                setDialogState(() {
                  selectedId = value;
                });
              },
              child: Column(
                children: [
                  for (final calendar in calendars)
                    RadioListTile<int>(
                      value: calendar.id,
                      contentPadding: EdgeInsets.zero,
                      title: Text(calendar.displayName),
                      subtitle: Text(calendar.accountLabel),
                    ),
                ],
              ),
            ),
          ],
        );
    if (ResponsiveNavigationScope.isActive(context)) {
      return showGlassSheet<CalendarSyncCalendar>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, setSheetState) => GlassPanel(
            title: l10n.text('settings.calendarSync.select.title'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                choices(context, setSheetState),
                const SizedBox(height: 12),
                SettingsSheetActions(
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(l10n.text('common.cancel')),
                    ),
                    FilledButton(
                      onPressed: selectedId == null
                          ? null
                          : () => Navigator.of(context).pop(
                                calendars.firstWhere(
                                  (calendar) => calendar.id == selectedId,
                                ),
                              ),
                      child: Text(l10n.text('common.select')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }
    return showDialog<CalendarSyncCalendar>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => InfoDialog(
          title: Text(l10n.text('settings.calendarSync.select.title')),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: choices(context, setDialogState),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.text('common.cancel')),
            ),
            ElevatedButton(
              onPressed: selectedId == null
                  ? null
                  : () => Navigator.of(context).pop(
                        calendars.firstWhere(
                          (calendar) => calendar.id == selectedId,
                        ),
                      ),
              child: Text(l10n.text('common.select')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _enableCalendarSync() async {
    final l10n = context.l10n;
    final enableResult = await CalendarSyncService.prepareForEnable();
    if (!mounted) {
      return;
    }
    if (enableResult != CalendarSyncEnableResult.ready) {
      _showCalendarSyncError(_calendarSyncMessageForResult(l10n, enableResult));
      return;
    }

    final calendars = await CalendarSyncService.loadWritableCalendars();
    if (!mounted) {
      return;
    }
    if (calendars.isEmpty) {
      _showCalendarSyncError(
        l10n.text('calendarSync.noWritableCalendar'),
      );
      return;
    }

    final selectedCalendar = await _showCalendarSyncCalendarDialog(calendars);
    if (!mounted || selectedCalendar == null) {
      return;
    }

    await widget.onSetCalendarSyncCalendarId(selectedCalendar.id);
    await widget.onSetCalendarSyncEnabled(true);
    _refreshCalendarSyncCalendars();
  }

  Future<void> _changeCalendarSyncCalendar() async {
    final calendars = await _calendarSyncCalendarsFuture;
    if (!mounted || calendars.isEmpty) {
      return;
    }
    final selectedCalendar = await _showCalendarSyncCalendarDialog(calendars);
    if (!mounted || selectedCalendar == null) {
      return;
    }
    await widget.onSetCalendarSyncCalendarId(selectedCalendar.id);
    _refreshCalendarSyncCalendars();
  }

  void _selectTheme(_Theme? theme) {
    switch (theme!) {
      case _Theme.light:
        widget.onSetThemePreference(AppThemePreference.light);
        widget.onSetAmoledMode(false);
      case _Theme.dark:
        widget.onSetThemePreference(AppThemePreference.dark);
        widget.onSetAmoledMode(false);
      case _Theme.amoled:
        widget.onSetThemePreference(AppThemePreference.dark);
        widget.onSetAmoledMode(true);
      case _Theme.followDevice:
        widget.onSetThemePreference(AppThemePreference.system);
        widget.onSetAmoledMode(false);
    }
  }

  Future<void> _openSubjectColorsPage() {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => _SubjectColorsSettingsPage(
          subjectThemes: widget.vm.subjectThemes,
          dashboardColorBorders: widget.vm.dashboardColorBorders,
          calendarColorBackground: widget.vm.calendarColorBackground,
          dashboardColorTestsInRed: widget.vm.dashboardColorTestsInRed,
          onSetSubjectTheme: widget.onSetSubjectTheme,
          onSetDashboardColorBorders: widget.onSetDashboardColorBorders,
          onSetCalenderColorBackground: widget.onSetCalenderColorBackground,
          onSetDashboardColorTestsInRed: widget.onSetDashboardColorTestsInRed,
        ),
      ),
    );
  }

  Widget _gradesSettingsPage() => _GradesSettingsPage(
        showGradesDiagram: widget.vm.showGradesDiagram,
        showAllSubjectsAverage: widget.vm.showAllSubjectsAverage,
        allSubjects: widget.vm.allSubjects,
        ignoreForGradesAverage: widget.vm.ignoreForGradesAverage,
        onSetShowGradesDiagram: widget.onSetShowGradesDiagram,
        onSetShowAllSubjectsAverage: widget.onSetShowAllSubjectsAverage,
        onSetIgnoreForGradesAverage: widget.onSetIgnoreForGradesAverage,
      );

  Future<void> _openGradesSettingsPage() {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => _gradesSettingsPage(),
      ),
    );
  }

  Widget _subjectNicksPage({bool showAddDialogOnStart = false}) =>
      _SubjectNicksSettingsPage(
        subjectNicks: widget.vm.subjectNicks,
        allSubjects: widget.vm.allSubjects,
        showCalendarEditNicksBar: widget.vm.showCalendarEditNicksBar,
        onSetSubjectNicks: widget.onSetSubjectNicks,
        onSetShowCalendarEditNicksBar: widget.onSetShowCalendarEditNicksBar,
        showAddDialogOnStart: showAddDialogOnStart,
      );

  Future<void> _openSubjectNicksPage({
    bool showAddDialogOnStart = false,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) =>
            _subjectNicksPage(showAddDialogOnStart: showAddDialogOnStart),
      ),
    );
  }

  Widget _substituteSettingsPage() => _SubstituteSettingsPage(
        substituteDetectionEnabled: widget.vm.substituteDetectionEnabled,
        substitutePrimaryTeachers: widget.vm.substitutePrimaryTeachers,
        lockedSubjects: widget.vm.substitutePrimaryTeachersLockedSubjects,
        allSubjects: widget.vm.allSubjects,
        allTeachers: widget.vm.allTeachers,
        onSetSubstituteDetectionEnabled: widget.onSetSubstituteDetectionEnabled,
        onSetSubstitutePrimaryTeachers: widget.onSetSubstitutePrimaryTeachers,
        onSetSubstituteKnownTeachers: widget.onSetSubstituteKnownTeachers,
        onSetSubstitutePrimaryTeachersLockedSubjects:
            widget.onSetSubstitutePrimaryTeachersLockedSubjects,
      );

  Future<void> _openSubstituteSettingsPage() {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => _substituteSettingsPage(),
      ),
    );
  }

  Future<void> _openFavoriteSubjectsPage() {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => _FavoriteSubjectsSettingsPage(
          favoriteSubjects: widget.vm.favoriteSubjects,
          allSubjects: widget.vm.allSubjects,
          onSetFavoriteSubjects: widget.onSetFavoriteSubjects,
        ),
      ),
    );
  }

  /// The open calendar synchronization details page, rebuilt when the
  /// selection or the available calendars change.
  ModalRoute<void>? _calendarSyncDetailsRoute;

  Future<void> _openCalendarSyncDetailsPage() async {
    final route = MaterialPageRoute<void>(
      builder: (context) => _CalendarSyncSettingsDetailPage(
        calendarSyncEnabled: widget.vm.calendarSyncEnabled,
        calendarSyncCalendarId: widget.vm.calendarSyncCalendarId,
        calendarsFuture: _calendarSyncCalendarsFuture,
        onChangeCalendar: _changeCalendarSyncCalendar,
        onRemoveCalendarSyncEvents: widget.onRemoveCalendarSyncEvents,
        onRecreateMissingEvents: widget.onRecreateMissingCalendarSyncEvents,
      ),
    );
    _calendarSyncDetailsRoute = route;
    try {
      await Navigator.of(context).push(route);
    } finally {
      if (identical(_calendarSyncDetailsRoute, route)) {
        _calendarSyncDetailsRoute = null;
      }
    }
  }

  static String _rateStoreKey(AppStore store) => switch (store) {
        AppStore.googlePlay => 'settings.advanced.ratePlayStore',
        AppStore.appStore => 'settings.advanced.rateAppStore',
        AppStore.microsoftStore => 'settings.advanced.rateMicrosoftStore',
        AppStore.flathub => 'settings.advanced.rateFlathub',
      };

  String _favoriteSubjectsSummary(AppLocalizations l10n) {
    if (widget.vm.favoriteSubjects.isEmpty) {
      return l10n.text('settings.calendar.noFavoriteSubject');
    }
    return widget.vm.favoriteSubjects.join(', ');
  }

  String _gradesSummary(AppLocalizations l10n) {
    return [
      if (widget.vm.showGradesDiagram)
        l10n.text('settings.grades.summary.diagram'),
      if (widget.vm.showAllSubjectsAverage)
        l10n.text('settings.grades.summary.average'),
      if (widget.vm.ignoreForGradesAverage.isNotEmpty)
        l10n.hiddenSubjectsLabel(widget.vm.ignoreForGradesAverage.length),
    ].join(' | ');
  }

  /// Turning saving off also deletes what is saved, so the user is asked first.
  Future<void> _confirmStopSavingData() async {
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => InfoDialog(
        title: Text(l10n.text('settings.storeData.confirm.title')),
        content: Text(l10n.text('settings.storeData.confirm.body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.text('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.text('settings.storeData.confirm.confirm')),
          ),
        ],
      ),
    );
    if (confirmed == true) widget.onSetNoDataSaving(true);
  }

  Widget _buildAccountSection(AppLocalizations l10n) {
    return _SettingsSectionCard(
      title: l10n.text('settings.section.auth'),
      children: [
        if (!widget.vm.demoMode)
          ListTile(
            title: Text(l10n.text('settings.section.profile')),
            trailing: const Icon(Icons.chevron_right),
            onTap: widget.onShowProfile,
          ),
        SwitchListTile.adaptive(
          title: Text(l10n.text('settings.keepLoggedIn.title')),
          subtitle: Text(l10n.text('settings.keepLoggedIn.subtitle')),
          onChanged: (bool value) {
            widget.onSetNoPassSaving(!value);
          },
          value: !widget.vm.noPassSaving,
        ),
        SwitchListTile.adaptive(
          title: Text(l10n.text('settings.storeData.title')),
          subtitle: Text(l10n.text('settings.storeData.subtitle')),
          onChanged: (bool value) {
            if (value) {
              widget.onSetNoDataSaving(false);
            } else {
              _confirmStopSavingData();
            }
          },
          value: !widget.vm.noDataSaving,
        ),
        SwitchListTile.adaptive(
          title: Text(l10n.text('settings.deleteDataOnLogout.title')),
          subtitle: Text(l10n.text('settings.deleteDataOnLogout.subtitle')),
          onChanged: !widget.vm.noPassSaving && !widget.vm.noDataSaving
              ? (bool value) {
                  widget.onSetDeleteDataOnLogout(value);
                }
              : null,
          value: widget.vm.deleteDataOnLogout,
        ),
        if (widget.legacyStudyData != null) widget.legacyStudyData!,
      ],
    );
  }

  Future<void> _pickSimulatedDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: appClock.simulatedDate,
      firstDate: AppClock.demoSchoolYearStart,
      lastDate: AppClock.demoSchoolYearEnd,
    );
    if (picked != null && mounted) {
      await widget.onSetSimulatedDate(picked);
    }
  }

  Widget _buildDemoDateSection(AppLocalizations l10n) {
    final localizations = MaterialLocalizations.of(context);
    final selectedDate = appClock.simulatedDate;
    return _SettingsSectionCard(
      title: l10n.text('settings.demoDate.section'),
      children: [
        ListTile(
          key: const Key('settings-demo-date-picker'),
          leading: const Icon(Icons.today_outlined),
          title: Text(l10n.text('settings.demoDate.title')),
          subtitle: Text(localizations.formatFullDate(selectedDate)),
          trailing: const Icon(Icons.chevron_right),
          onTap: _pickSimulatedDate,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                key: const Key('settings-demo-date-start'),
                avatar: const Icon(Icons.first_page, size: 18),
                label: Text(l10n.text('settings.demoDate.start')),
                onPressed: () => widget.onSetSimulatedDate(
                  AppClock.demoSchoolYearStart,
                ),
              ),
              ActionChip(
                key: const Key('settings-demo-date-end'),
                avatar: const Icon(Icons.last_page, size: 18),
                label: Text(l10n.text('settings.demoDate.end')),
                onPressed: () => widget.onSetSimulatedDate(
                  AppClock.demoSchoolYearEnd,
                ),
              ),
              ActionChip(
                key: const Key('settings-demo-date-reset'),
                avatar: const Icon(Icons.restart_alt, size: 18),
                label: Text(l10n.text('settings.demoDate.reset')),
                onPressed: appClock.selectedDemoDate == null
                    ? null
                    : () => widget.onSetSimulatedDate(null),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _changeDemoAssessmentRange(DemoAssessmentRange range) async {
    final next = DemoAssessmentSettings(
      range: range,
      customCount: _demoAssessmentSettings.customCount,
    );
    setState(() => _demoAssessmentSettings = next);
    await widget.onSetDemoAssessmentSettings(next);
  }

  Future<void> _changeDemoAssessmentCount(int count) async {
    final next = DemoAssessmentSettings(
      range: DemoAssessmentRange.custom,
      customCount: count,
    );
    setState(() => _demoAssessmentSettings = next);
    await widget.onSetDemoAssessmentSettings(next);
  }

  String _demoAssessmentRangeLabel(
    AppLocalizations l10n,
    DemoAssessmentRange range,
  ) =>
      switch (range) {
        DemoAssessmentRange.random => l10n.text('settings.demo.random'),
        DemoAssessmentRange.fullYear => l10n.text('settings.demo.fullYear'),
        DemoAssessmentRange.firstSemester => l10n.text('semester.first'),
        DemoAssessmentRange.secondSemester => l10n.text('semester.second'),
        DemoAssessmentRange.custom => l10n.text('settings.demo.custom'),
      };

  Widget _buildDemoSection(AppLocalizations l10n) {
    return _SettingsSectionCard(
      title: l10n.text('settings.demo.section'),
      children: [
        ListTile(
          key: const Key('settings-demo-trigger-notifications'),
          leading: const Icon(Icons.notifications_active_outlined),
          title: Text(l10n.text('settings.demo.triggerNotifications')),
          subtitle:
              Text(l10n.text('settings.demo.triggerNotificationsSubtitle')),
          onTap: () async {
            await widget.onTriggerDemoNotifications();
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content:
                    Text(l10n.text('settings.demo.notificationsTriggered')),
              ),
            );
          },
        ),
        ListTile(
          leading: const Icon(Icons.assignment_outlined),
          title: Text(l10n.text('settings.demo.assessments')),
          subtitle: Text(l10n.text('settings.demo.assessmentsSubtitle')),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: DropdownButtonFormField<DemoAssessmentRange>(
            key: const Key('settings-demo-assessment-range'),
            initialValue: _demoAssessmentSettings.range,
            isExpanded: true,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            items: DemoAssessmentRange.values
                .map(
                  (range) => DropdownMenuItem(
                    value: range,
                    child: Text(_demoAssessmentRangeLabel(l10n, range)),
                  ),
                )
                .toList(),
            onChanged: (range) {
              if (range != null) _changeDemoAssessmentRange(range);
            },
          ),
        ),
        if (_demoAssessmentSettings.range == DemoAssessmentRange.custom)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.text(
                  'settings.demo.count',
                  args: {
                    'count': _demoAssessmentSettings.customCount.toString()
                  },
                )),
                Slider(
                  key: const Key('settings-demo-assessment-count'),
                  value: _demoAssessmentSettings.customCount.toDouble(),
                  min: 1,
                  max: 20,
                  divisions: 19,
                  label: _demoAssessmentSettings.customCount.toString(),
                  onChanged: (value) =>
                      _changeDemoAssessmentCount(value.round()),
                ),
              ],
            ),
          ),
        _buildDemoDateSection(l10n),
        ListTile(
          key: const Key('settings-demo-clear-cache'),
          leading: const Icon(Icons.delete_sweep_outlined),
          title: Text(l10n.text('settings.demo.clearCache')),
          subtitle: Text(l10n.text('settings.demo.clearCacheSubtitle')),
          onTap: () async {
            await widget.onClearDemoCache();
            if (!mounted) return;
            final settings = await getDemoAssessmentSettings();
            if (mounted) setState(() => _demoAssessmentSettings = settings);
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                    content: Text(l10n.text('settings.demo.cacheCleared'))),
              );
            }
          },
        ),
      ],
    );
  }

  /// The theme and the design as glass segments, in the new design.
  List<Widget> _newAppearanceControls(
    AppLocalizations l10n,
    _Theme currentTheme,
  ) =>
      [
        SettingsSegmentedRow(
          child: GlassSegmentedControl<_Theme>(
            key: const Key('settings-theme-switch'),
            segments: [
              GlassSegment(
                value: _Theme.followDevice,
                label: l10n.text('settings.theme.system'),
                fullLabel: l10n.text('settings.theme.followDevice'),
              ),
              for (final (theme, key) in [
                (_Theme.light, 'settings.theme.light'),
                (_Theme.dark, 'settings.theme.dark'),
                (_Theme.amoled, 'settings.theme.amoled'),
              ])
                GlassSegment(
                  value: theme,
                  label: l10n.text(key),
                  fullLabel: l10n.text(key),
                ),
            ],
            selected: currentTheme,
            onChanged: _selectTheme,
          ),
        ),
        // The web app has the new design only.
        if (!kIsWeb) ...[
          ListTile(
            key: const Key('settings-design-tile'),
            title: Text(l10n.text('settings.design.title')),
            subtitle: Text(l10n.text(widget.vm.legacyDesign
                ? 'settings.design.legacyHint'
                : 'settings.design.newHint')),
          ),
          SettingsSegmentedRow(
            child: GlassSegmentedControl<bool>(
              key: const Key('settings-design-switch'),
              segments: [
                for (final (legacy, key) in [
                  (false, 'settings.design.new'),
                  (true, 'settings.design.legacy'),
                ])
                  GlassSegment(
                    value: legacy,
                    label: l10n.text(key),
                    fullLabel: l10n.text(key),
                  ),
              ],
              selected: widget.vm.legacyDesign,
              onChanged: widget.onSetLegacyDesign,
            ),
          ),
        ],
      ];

  Widget _buildAppearanceSection(AppLocalizations l10n, _Theme currentTheme) {
    final newDesign = ResponsiveNavigationScope.isActive(context);
    return _SettingsSectionCard(
      title: l10n.text('settings.section.appearance'),
      children: [
        if (newDesign) ..._newAppearanceControls(l10n, currentTheme),
        if (!newDesign) ...[
          RadioGroup<_Theme>(
            groupValue: currentTheme,
            onChanged: _selectTheme,
            child: Column(
              children: [
                RadioListTile(
                  value: _Theme.followDevice,
                  title: Text(l10n.text('settings.theme.followDevice')),
                ),
                RadioListTile(
                  value: _Theme.light,
                  title: Text(l10n.text('settings.theme.light')),
                ),
                RadioListTile(
                  value: _Theme.dark,
                  title: Text(l10n.text('settings.theme.dark')),
                ),
                RadioListTile(
                  value: _Theme.amoled,
                  title: Text(l10n.text('settings.theme.amoled')),
                ),
              ],
            ),
          ),
          ListTile(
            key: const Key('settings-design-tile'),
            title: Text(l10n.text('settings.design.title')),
            subtitle: Text(l10n.text(widget.vm.legacyDesign
                ? 'settings.design.legacyHint'
                : 'settings.design.newHint')),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                key: const Key('settings-design-switch'),
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: false,
                    icon: const Icon(Icons.auto_awesome_outlined),
                    label: Text(l10n.text('settings.design.new')),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: const Icon(Icons.history_rounded),
                    label: Text(l10n.text('settings.design.legacy')),
                  ),
                ],
                selected: {widget.vm.legacyDesign},
                onSelectionChanged: (selection) =>
                    widget.onSetLegacyDesign(selection.first),
              ),
            ),
          ),
        ],
        ListTile(
          key: const Key('settings-language-tile'),
          title: Text(l10n.text('settings.language.label')),
          trailing: SizedBox(
            width: 160,
            child: DropdownButton<AppLanguage>(
              key: const Key('settings-language-dropdown'),
              isExpanded: true,
              value: widget.vm.language,
              onChanged: (language) {
                if (language != null) {
                  widget.onSetLanguage(language);
                }
              },
              // Every language in its own name, as in the intro (#171).
              items: [
                for (final language in AppLanguage.values)
                  DropdownMenuItem(
                    value: language,
                    child: Text(language.nativeName),
                  ),
              ],
            ),
          ),
        ),
        SwitchListTile.adaptive(
          title: Text(l10n.text('settings.subjectTranslation.title')),
          subtitle: Text(l10n.text('settings.subjectTranslation.subtitle')),
          value: _translateSubjectsEnabled,
          onChanged: (enabled) async {
            setState(() {
              _translateSubjectsEnabled = enabled;
            });
            await appSubjectTranslationController.setEnabled(enabled);
            if (enabled) {
              widget.onSetSubjectNicks({});
            } else {
              widget.onSetSubjectNicks(Map.of(defaultSubjectNicks));
            }
          },
        ),
        ListTile(
          key: const Key('settings-accent-tile'),
          title: Text(l10n.text('settings.accent.title')),
          subtitle: Text(l10n.text('settings.accent.subtitle')),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: AccentPicker(
            selected: themeController.accent,
            onSelected: widget.onSetAccent,
          ),
        ),
        ListTile(
          key: const Key('settings-subject-colors-tile'),
          title: Text(l10n.text('settings.subjectColors.title')),
          subtitle: Text(l10n.text('settings.subjectColors.subtitle')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            await _openSubjectColorsPage();
          },
        ),
      ],
    );
  }

  Widget _buildDashboardSection(AppLocalizations l10n) {
    return _SettingsSectionCard(
      title: l10n.text('settings.section.dashboard'),
      children: [
        SwitchListTile.adaptive(
          title: Text(l10n.text('settings.dashboard.markChanged')),
          onChanged: widget.onSetDashboardMarkNewOrChangedEntries,
          value: widget.vm.dashboardMarkNewOrChangedEntries,
        ),
        SwitchListTile.adaptive(
          title: Text(l10n.text('settings.dashboard.deduplicate')),
          onChanged: widget.onSetDashboardDeduplicateEntries,
          value: widget.vm.dashboardDeduplicateEntries,
        ),
        SwitchListTile.adaptive(
          title: Text(l10n.text('settings.dashboard.askDeleteReminder')),
          onChanged: widget.onSetAskWhenDelete,
          value: widget.vm.askWhenDelete,
        ),
        SwitchListTile.adaptive(
          key: const Key('settings-dashboard-show-widgets'),
          title: Text(l10n.text('settings.dashboard.showWidgets')),
          subtitle: Text(l10n.text('settings.dashboard.showWidgetsSubtitle')),
          onChanged: widget.onSetShowDashboardWidgets,
          value: widget.vm.showDashboardWidgets,
        ),
        // Legacy has the same dialog in its app bar.
        if (!widget.vm.legacyDesign && widget.vm.showDashboardWidgets)
          const DashboardCustomizeTile(),
        ListTile(
          key: const Key('settings-grades-tile'),
          title: Text(l10n.text('settings.section.grades')),
          subtitle: Text(
            _gradesSummary(l10n).isEmpty
                ? l10n.text('settings.grades.noExcludedSubject')
                : _gradesSummary(l10n),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            await _openGradesSettingsPage();
          },
        ),
      ],
    );
  }

  Widget _buildCalendarSection(AppLocalizations l10n) {
    return _SettingsSectionCard(
      title: l10n.text('settings.section.calendar'),
      children: [
        if (isAndroidPlatform)
          SwitchListTile.adaptive(
            key: const Key('calendar-sync-toggle'),
            title: Text(l10n.text('settings.calendarSync.title')),
            subtitle: Text(l10n.text('settings.calendarSync.subtitle')),
            value: widget.vm.calendarSyncEnabled,
            onChanged: (enabled) async {
              if (enabled) {
                await _enableCalendarSync();
                return;
              }

              final disableAction = await _showCalendarSyncDisableDialog(
                context,
              );
              if (disableAction == null) {
                return;
              }

              await widget.onSetCalendarSyncEnabled(false);
              if (disableAction == _CalendarSyncDisableAction.remove) {
                await widget.onRemoveCalendarSyncEvents();
              }
            },
          ),
        if (isAndroidPlatform)
          FutureBuilder<List<CalendarSyncCalendar>>(
            future: _calendarSyncCalendarsFuture,
            builder: (context, snapshot) {
              final calendars = snapshot.data ?? <CalendarSyncCalendar>[];
              final selectedCalendar = _selectedSyncCalendar(
                calendars,
                widget.vm.calendarSyncCalendarId,
              );
              final missing = _isSyncCalendarMissing(
                snapshot,
                widget.vm.calendarSyncCalendarId,
              );
              return ListTile(
                key: const Key('settings-calendar-sync-details-tile'),
                enabled: widget.vm.calendarSyncEnabled,
                title: Text(l10n.text('settings.calendarSync.select.title')),
                subtitle: Text(
                  !widget.vm.calendarSyncEnabled
                      ? l10n.text('settings.calendarSync.subtitle')
                      : missing
                          ? l10n.text('settings.calendarSync.select.missing')
                          : selectedCalendar == null
                              ? l10n.text('settings.calendarSync.select.none')
                              : '${selectedCalendar.displayName}\n${selectedCalendar.accountLabel}',
                ),
                isThreeLine:
                    widget.vm.calendarSyncEnabled && selectedCalendar != null,
                trailing: snapshot.connectionState == ConnectionState.waiting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.chevron_right),
                onTap: widget.vm.calendarSyncEnabled
                    ? () async {
                        await _openCalendarSyncDetailsPage();
                      }
                    : null,
              );
            },
          ),
        if (isAndroidPlatform && widget.vm.calendarSyncEnabled)
          ValueListenableBuilder<int>(
            valueListenable: CalendarSyncService.missingEventCount,
            builder: (context, missing, _) => missing == 0
                ? const SizedBox.shrink()
                : ListTile(
                    key: const Key('settings-calendar-sync-missing-tile'),
                    leading: const Icon(Icons.event_busy_outlined),
                    title: Text(l10n.missingCalendarEventsLabel(missing)),
                    subtitle:
                        Text(l10n.text('settings.calendarSync.missing.body')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      await _openCalendarSyncDetailsPage();
                    },
                  ),
          ),
        ListTile(
          key: const Key('settings-subject-nicks-tile'),
          title: Text(l10n.text('settings.calendar.subjectNicks')),
          subtitle: Text(
            widget.vm.subjectNicks.isEmpty
                ? l10n.text('settings.calendar.subjectNicksHintBody')
                : '${widget.vm.subjectNicks.length}',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            await _openSubjectNicksPage();
          },
        ),
        ListTile(
          key: const Key('settings-substitute-tile'),
          title: Text(l10n.text('settings.calendar.substituteTeachers.title')),
          subtitle: Text(
            widget.vm.substituteDetectionEnabled
                ? l10n.text('settings.calendar.substituteTeachers.subtitle')
                : l10n.text('settings.calendar.substituteDetection.subtitle'),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            await _openSubstituteSettingsPage();
          },
        ),
        ListTile(
          key: const Key('settings-favorite-subjects-tile'),
          title: Text(l10n.text('settings.calendar.favoriteSubjects')),
          subtitle: Text(_favoriteSubjectsSummary(l10n)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            await _openFavoriteSubjectsPage();
          },
        ),
      ],
    );
  }

  Widget _buildPrivacySection(AppLocalizations l10n) => _SettingsSectionCard(
        title: l10n.text('privacySettings.title'),
        children: [
          // The web app has no optional purposes (no Firebase): only the links.
          if (!kIsWeb) ..._buildPrivacyChoices(l10n),
          ListTile(
            key: const Key('settings-privacy-policy'),
            leading: const Icon(Icons.privacy_tip_outlined),
            title: Text(l10n.text('legal.privacyPolicy')),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => openExternalLink(privacyPolicyUrl),
          ),
          ListTile(
            key: const Key('settings-delete-account'),
            leading: const Icon(Icons.person_remove_outlined),
            title: Text(l10n.text('legal.deleteAccount')),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => openExternalLink(deleteAccountUrl),
          ),
        ],
      );

  List<Widget> _buildPrivacyChoices(AppLocalizations l10n) => [
        const _TechnicalIdTile(),
        for (final category in ['diagnostics', 'usage', 'academic'])
          ListTile(
              title: Text(l10n.text('privacyCategory.$category.title')),
              subtitle: Text(
                  '${l10n.text('privacyCategory.$category.body')}\n${l10n.text((category == 'diagnostics' ? AnalyticsService.privacy.decision.diagnosticsAllowed : category == 'usage' ? AnalyticsService.privacy.decision.analyticsAllowed : AnalyticsService.privacy.decision.academicStatsAllowed) ? 'privacySettings.enabled' : 'privacySettings.disabled')}')),
        ListTile(
            title: Text(l10n.text('privacySettings.change')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await showPrivacyOptionsForm(context);
              if (mounted) setState(() {});
            }),
        ListTile(
            title: Text(l10n.text('privacyDetails.title')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                settings: const RouteSettings(name: '/privacy_details'),
                builder: (_) => const PrivacyDataDetailsPage()))),
      ];

  Widget _buildAdvancedSection(AppLocalizations l10n) {
    return _SettingsSectionCard(
      title: l10n.text('settings.section.advanced'),
      children: [
        ListTile(
          title: Text(l10n.text('settings.advanced.networkProtocol')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (context) {
                  return const NetworkProtocolPage();
                },
              ),
            );
          },
        ),
        ListTile(
          leading: const Icon(Icons.feedback),
          title: Text(l10n.text('settings.advanced.feedback')),
          trailing: const Icon(Icons.open_in_new),
          onTap: () => openExternalLink(
            "https://docs.google.com/forms/d/e/1FAIpQLSdvhDufKHMVh4FzAUj5FiaGUjc8ma1DbD3NkRRHdWr4eE16hg/viewform?usp=pp_url&entry.804572866=${Uri.encodeQueryComponent(appVersion)}",
          ),
        ),
        if (currentAppStore case final store?)
          ListTile(
            leading: const Icon(Icons.star_rate_outlined),
            title: Text(l10n.text(_rateStoreKey(store))),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => openStoreReviews(store),
          ),
        ListTile(
          leading: const Icon(Icons.code),
          trailing: const Icon(Icons.open_in_new),
          title: Text(l10n.text('settings.advanced.sourceFork')),
          onTap: () => openExternalLink(
            "https://github.com/Tobias-Bucci/digitales_register",
          ),
        ),
        ListTile(
          leading: const Icon(Icons.code),
          trailing: const Icon(Icons.open_in_new),
          title: Text(l10n.text('settings.advanced.sourceOriginal')),
          onTap: () => openExternalLink(
            "https://github.com/miDeb/digitales_register",
          ),
        ),
        ListTile(
          leading: const Icon(Icons.info_outline),
          trailing: const Icon(Icons.chevron_right),
          title: Text(l10n.text('settings.advanced.about')),
          onTap: () => _showAboutAppDialog(context),
        ),
        ListTile(
          leading: const Icon(Icons.gavel_outlined),
          trailing: const Icon(Icons.chevron_right),
          title: Text(l10n.text('settings.advanced.licenses')),
          onTap: () {
            showLicensePage(
              context: context,
              applicationName: l10n.text('settings.about.title'),
              applicationVersion: appVersion,
            );
          },
        ),
      ],
    );
  }

  Widget _buildTutorialSection(AppLocalizations l10n) => _SettingsSectionCard(
        title: l10n.text('tutorial.settings.title'),
        children: [
          ListTile(
            leading: const Icon(Icons.explore_outlined),
            title: Text(l10n.text('tutorial.settings.open')),
            subtitle: Text(l10n.text('tutorial.settings.openBody')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => tutorialService.start(context),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    switch (widget.shortcut) {
      case SettingsShortcut.grades:
        return _gradesSettingsPage();
      case SettingsShortcut.subjectNicks:
        return _subjectNicksPage(showAddDialogOnStart: true);
      case SettingsShortcut.substituteTeachers:
        return _substituteSettingsPage();
      case null:
        break;
    }
    final l10n = context.l10n;
    final currentTheme = switch (widget.currentThemePreference) {
      AppThemePreference.light => _Theme.light,
      AppThemePreference.dark =>
        widget.vm.amoledMode ? _Theme.amoled : _Theme.dark,
      AppThemePreference.system => _Theme.followDevice,
    };
    final sections = _sections(l10n, currentTheme);
    if (ResponsiveNavigationScope.isActive(context)) {
      return SettingsPageNew(
        sections: sections,
        onShowDebug: widget.onShowDebug,
      );
    }
    return Scaffold(
      appBar: ResponsiveAppBar(
        title: Text(l10n.text('settings.title')),
      ),
      body: NewDesignReadable(
          child: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          24 + ResponsiveNavigationScope.bottomInsetOf(context),
        ),
        children: <Widget>[
          for (final (index, section) in sections.indexed) ...[
            if (index > 0) const SizedBox(height: 16),
            section,
          ],
          if (widget.onShowDebug != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: ElevatedButton(
                onPressed: widget.onShowDebug,
                child: Text(context.l10n.text('ui.debug')),
              ),
            ),
        ],
      )),
    );
  }

  /// The sections of the main page, the same in both designs.
  List<Widget> _sections(AppLocalizations l10n, _Theme currentTheme) => [
        if (widget.vm.demoMode) _buildDemoSection(l10n),
        _buildAccountSection(l10n),
        _buildAppearanceSection(l10n, currentTheme),
        _buildDashboardSection(l10n),
        _buildCalendarSection(l10n),
        _buildTutorialSection(l10n),
        // The web app has no Firebase, no notifications and no reminders.
        _buildPrivacySection(l10n),
        if (!kIsWeb) SchoolNotificationSettings(demoMode: widget.vm.demoMode),
        if (!kIsWeb)
          ReminderSettings(
            mensaEnabled: widget.vm.mensaReminderEnabled,
            mensaMinuteOfDay: widget.vm.mensaReminderMinuteOfDay,
            mensaUrl: widget.vm.mensaReminderUrl,
            onSetMensaEnabled: widget.onSetMensaReminderEnabled,
            onSetMensaMinuteOfDay: widget.onSetMensaReminderMinuteOfDay,
            onSetMensaUrl: widget.onSetMensaReminderUrl,
            mensaWeekdays: widget.vm.mensaReminderWeekdays,
            onSetMensaWeekdays: widget.onSetMensaReminderWeekdays,
            assessmentsEnabled: widget.vm.assessmentRemindersEnabled,
            assessmentDays: widget.vm.assessmentReminderDays,
            onSetAssessmentsEnabled: widget.onSetAssessmentRemindersEnabled,
            examsEnabled: widget.vm.examRemindersEnabled,
            onSetExamsEnabled: widget.onSetExamRemindersEnabled,
            testsEnabled: widget.vm.testRemindersEnabled,
            onSetTestsEnabled: widget.onSetTestRemindersEnabled,
            homeworkEnabled: widget.vm.homeworkRemindersEnabled,
            onSetHomeworkEnabled: widget.onSetHomeworkRemindersEnabled,
            onSetAssessmentDays: widget.onSetAssessmentReminderDays,
            assessmentMinuteOfDay: widget.vm.assessmentReminderMinuteOfDay,
            onSetAssessmentMinuteOfDay:
                widget.onSetAssessmentReminderMinuteOfDay,
          ),
        _SettingsSectionCard(
          title: l10n.text('export.title'),
          children: [
            ListTile(
              leading: const Icon(Icons.file_download_outlined),
              title: Text(l10n.text('export.title')),
              subtitle: Text(l10n.text('export.settingsHint')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openExportPage(context),
            )
          ],
        ),
        _buildAdvancedSection(l10n),
        _SettingsSectionCard(
          title: l10n.text('settings.section.credits'),
          children: [
            ListTile(
              key: const Key('settings-credits-tile'),
              leading: const Icon(Icons.favorite_outline_rounded),
              title: Text(l10n.text('credits.title')),
              subtitle: Text(l10n.text('credits.settings.subtitle')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const CreditsPage(),
                  settings: const RouteSettings(name: '/credits'),
                ),
              ),
            ),
          ],
        ),
      ];

  Future<void> _showAboutAppDialog(BuildContext context) => showDialog<void>(
        context: context,
        builder: (_) => AboutAppDialog(version: appVersion),
      );
  Future<_CalendarSyncDisableAction?> _showCalendarSyncDisableDialog(
    BuildContext context,
  ) {
    final l10n = context.l10n;
    if (ResponsiveNavigationScope.isActive(context)) {
      return showSettingsChoiceSheet<_CalendarSyncDisableAction>(
        context: context,
        title: l10n.text('settings.calendarSync.disable.title'),
        body: l10n.text('settings.calendarSync.disable.body'),
        choices: [
          SettingsChoice(
            key: const Key('calendar-sync-keep-events'),
            value: _CalendarSyncDisableAction.keep,
            label: l10n.text('settings.calendarSync.disable.keep'),
          ),
          SettingsChoice(
            key: const Key('calendar-sync-remove-events'),
            value: _CalendarSyncDisableAction.remove,
            label: l10n.text('settings.calendarSync.disable.remove'),
            primary: true,
          ),
        ],
      );
    }
    return showDialog<_CalendarSyncDisableAction>(
      context: context,
      builder: (context) => InfoDialog(
        title: Text(l10n.text('settings.calendarSync.disable.title')),
        content: Text(l10n.text('settings.calendarSync.disable.body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.text('common.cancel')),
          ),
          TextButton(
            key: const Key('calendar-sync-keep-events'),
            onPressed: () => Navigator.of(context).pop(
              _CalendarSyncDisableAction.keep,
            ),
            child: Text(l10n.text('settings.calendarSync.disable.keep')),
          ),
          ElevatedButton(
            key: const Key('calendar-sync-remove-events'),
            onPressed: () => Navigator.of(context).pop(
              _CalendarSyncDisableAction.remove,
            ),
            child: Text(l10n.text('settings.calendarSync.disable.remove')),
          ),
        ],
      ),
    );
  }

  Future<MapEntry<String, String>?> showEditSubjectNick(BuildContext context,
      String key, String? value, List<String> suggestions) {
    return showDialog(
      context: context,
      builder: (context) => EditSubjectsNicks(
        subjectName: key,
        subjectNick: value,
        suggestions: suggestions,
      ),
    );
  }
}

class _SettingsSectionCard extends StatelessWidget {
  const _SettingsSectionCard({
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (ResponsiveNavigationScope.isActive(context)) {
      return SettingsSectionNew(title: title, children: children);
    }
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Text(
                title,
                style: theme.textTheme.headlineSmall,
              ),
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _SettingsDetailPage extends StatelessWidget {
  const _SettingsDetailPage({
    super.key,
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (ResponsiveNavigationScope.isActive(context)) {
      return SettingsDetailPageNew(title: title, children: children);
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
      ),
      body: NewDesignReadable(
          child: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          24 + ResponsiveNavigationScope.bottomInsetOf(context),
        ),
        children: children,
      )),
    );
  }
}

enum _CalendarSyncDisableAction {
  keep,
  remove,
}

/// The calendar synchronization writes to: the explicitly selected one or,
/// without a selection, the primary calendar. A selected calendar that is no
/// longer available has no replacement.
CalendarSyncCalendar? _selectedSyncCalendar(
  List<CalendarSyncCalendar> calendars,
  int? selectedId,
) {
  if (selectedId != null) {
    return calendars.where((calendar) => calendar.id == selectedId).firstOrNull;
  }
  return calendars.isEmpty
      ? null
      : calendars.firstWhere(
          (calendar) => calendar.isPrimary,
          orElse: () => calendars.first,
        );
}

bool _isSyncCalendarMissing(
  AsyncSnapshot<List<CalendarSyncCalendar>> snapshot,
  int? selectedId,
) {
  return selectedId != null &&
      snapshot.connectionState == ConnectionState.done &&
      !(snapshot.data ?? const <CalendarSyncCalendar>[])
          .any((calendar) => calendar.id == selectedId);
}

/// The pseudonymous identifier of the open account for privacy requests.
/// It reads the identifier again whenever the analytics gate, the open account
/// or the stored identifier changes, so it appears without leaving the page.
class _TechnicalIdTile extends StatefulWidget {
  const _TechnicalIdTile();

  @override
  State<_TechnicalIdTile> createState() => _TechnicalIdTileState();
}

class _TechnicalIdTileState extends State<_TechnicalIdTile> {
  late Future<String?> _id;

  @override
  void initState() {
    super.initState();
    _id = AnalyticsService.product.currentPseudonymousId();
    AnalyticsService.product.identityChanges.addListener(_reload);
  }

  @override
  void dispose() {
    AnalyticsService.product.identityChanges.removeListener(_reload);
    super.dispose();
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _id = AnalyticsService.product.currentPseudonymousId();
    });
  }

  /// Why there is no identifier. It exists only once usage analytics ran for
  /// the open account; a consent that this build or device cannot act on
  /// (no Firebase, desktop) creates none, and must not read as "never allowed".
  String _none(AppLocalizations l10n) {
    if (!AnalyticsService.privacy.decision.analyticsAllowed) {
      return l10n.text('privacySettings.technicalId.none');
    }
    if (!AnalyticsService.product.enabled) {
      return l10n.text('privacySettings.technicalId.unavailable');
    }
    return l10n.text('privacySettings.technicalId.pending');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FutureBuilder<String?>(
      future: _id,
      builder: (context, snapshot) {
        // Not the previous read while the next one runs: after an account
        // switch that would be the identifier of another account.
        final id = snapshot.connectionState == ConnectionState.done
            ? snapshot.data
            : null;
        return ListTile(
          key: const Key('settings-technical-id'),
          leading: const Icon(Icons.fingerprint),
          title: Text(l10n.text('privacySettings.technicalId')),
          subtitle: Text(id == null
              ? _none(l10n)
              : '$id\n${l10n.text('privacySettings.technicalId.hint')}'),
          trailing: id == null
              ? null
              : IconButton(
                  key: const Key('settings-technical-id-copy'),
                  tooltip: l10n.text('privacySettings.technicalId.copy'),
                  icon: const Icon(Icons.copy_rounded),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: id));
                    if (context.mounted) {
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
                          content:
                              Text(l10n.text('network.copiedToClipboard'))));
                    }
                  },
                ),
        );
      },
    );
  }
}
