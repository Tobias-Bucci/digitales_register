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

import 'package:dr/i18n/app_localizations.dart';
import 'package:dr/teachino/teachino_api.dart';
import 'package:dr/teachino/teachino_models.dart';
import 'package:dr/teachino/teachino_repository.dart';
import 'package:dr/ui/dashboard_app_header.dart';
import 'package:dr/ui/glass_page.dart';
import 'package:dr/ui/glass_surface.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// The gap between the cards of a list.
const _gap = 8.0;

/// How a failed load is shown. The exceptions carry no tokens, but their
/// text is not shown either: only these fixed messages are.
GlassStateCard _errorCard(
  BuildContext context,
  Object error, {
  required Key key,
  required VoidCallback onRetry,
}) {
  final l10n = context.l10n;
  final (icon, title, body, retry) = switch (error) {
    TeachinoNotAvailableException() => (
        Icons.school_outlined,
        'teachino.notAvailable.title',
        'teachino.notAvailable.body',
        false,
      ),
    TeachinoNetworkException() => (
        Icons.wifi_off_rounded,
        'offline.title',
        'teachino.error.network',
        true,
      ),
    TeachinoRegisterException() => (
        Icons.sync_problem_rounded,
        'teachino.error.title',
        'teachino.error.register',
        true,
      ),
    TeachinoAuthException() => (
        Icons.lock_outline_rounded,
        'teachino.error.title',
        'teachino.error.session',
        true,
      ),
    _ => (
        Icons.error_outline_rounded,
        'teachino.error.title',
        'teachino.error.unexpected',
        true,
      ),
  };
  return GlassStateCard(
    key: key,
    icon: icon,
    title: l10n.text(title),
    body: l10n.text(body),
    actionLabel: retry ? l10n.text('common.retry') : null,
    onAction: retry ? onRetry : null,
  );
}

/// The colors of a course: Teachino's, or the theme's while they are not
/// known.
({Color background, Color foreground}) _courseColors(
  ColorScheme scheme,
  TeachinoCourse? course,
) {
  final background = course?.backgroundColor;
  if (background == null) {
    return (
      background: scheme.primaryContainer,
      foreground: scheme.onPrimaryContainer,
    );
  }
  final color = Color(background).withValues(alpha: 1);
  final foreground = course?.foregroundColor;
  return (
    background: color,
    foreground: foreground != null
        ? Color(foreground).withValues(alpha: 1)
        : ThemeData.estimateBrightnessForColor(color) == Brightness.dark
            ? Colors.white
            : Colors.black,
  );
}

/// Up to two letters that stand for a course.
String _initials(String name) {
  final words = name
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty && RegExp(r'\w').hasMatch(word))
      .toList();
  if (words.isEmpty) return '';
  if (words.length == 1) {
    final runes = words.single.runes.take(2);
    return String.fromCharCodes(runes).toUpperCase();
  }
  return String.fromCharCodes([words[0].runes.first, words[1].runes.first])
      .toUpperCase();
}

/// A badge in the colors of a course.
class _CourseBadge extends StatelessWidget {
  const _CourseBadge({required this.name, required this.course});

  final String name;
  final TeachinoCourse? course;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = _courseColors(theme.colorScheme, course);
    final shortName = course?.shortName ?? '';
    final label = shortName.isNotEmpty && shortName.runes.length <= 3
        ? shortName
        : _initials(course?.name.isNotEmpty ?? false ? course!.name : name);
    return Container(
      width: 32,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.clip,
        style: theme.textTheme.labelMedium?.copyWith(
          color: colors.foreground,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// The Teachino courses of the student, opened from Extras.
class TeachinoCoursesPage extends StatefulWidget {
  const TeachinoCoursesPage({super.key, required this.dataSource});

  final TeachinoDataSource dataSource;

  @override
  State<TeachinoCoursesPage> createState() => _TeachinoCoursesPageState();
}

class _TeachinoCoursesPageState extends State<TeachinoCoursesPage> {
  List<TeachinoCourseRef>? _courses;
  Object? _error;

  /// Why the last refresh failed while the courses stay visible.
  Object? _refreshError;
  bool _loading = true;
  Future<void>? _pending;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load({bool refresh = false}) =>
      _pending ??= _run(refresh).whenComplete(() => _pending = null);

  Future<void> _run(bool refresh) async {
    setState(() => _loading = true);
    try {
      final courses = await widget.dataSource.loadCourses(refresh: refresh);
      if (!mounted) return;
      setState(() {
        _courses = courses;
        _error = _refreshError = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        if (_courses == null) {
          _error = error;
        } else {
          _refreshError = error;
        }
        _loading = false;
      });
    }
  }

  Future<void> _open(TeachinoCourseRef course) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => TeachinoCoursePage(
        course: course,
        dataSource: widget.dataSource,
      ),
    ));
    // The course may have brought its colors.
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return GlassPage(
      loading: _loading,
      header: GlassPageHeader(
        surfaceKey: const Key('teachino-app-header'),
        titleKey: const Key('teachino-header-title'),
        title: l10n.text('teachino.title'),
        floatingMaxWidth:
            glassHeaderFloatingWidth(MediaQuery.sizeOf(context).width),
        actions: [
          HeaderDiscButton(
            key: const Key('teachino-refresh'),
            tooltip: l10n.text('appNotifications.refresh'),
            icon: Icons.refresh_rounded,
            onPressed: () => unawaited(_load(refresh: true)),
          ),
        ],
      ),
      body: Builder(builder: _body),
    );
  }

  Widget _body(BuildContext context) {
    final l10n = context.l10n;
    final courses = _courses;
    if (courses == null) {
      final error = _error;
      if (error != null) {
        return _errorCard(
          context,
          error,
          key: const Key('teachino-error'),
          onRetry: () => unawaited(_load(refresh: true)),
        );
      }
      return const SizedBox.expand(key: Key('teachino-loading'));
    }
    Widget refreshable(Widget child) => RefreshIndicator(
          edgeOffset: MediaQuery.paddingOf(context).top,
          onRefresh: () => _load(refresh: true),
          child: child,
        );
    final hint = _refreshError == null
        ? null
        : GlassOfflineHint(
            key: const Key('teachino-refresh-failed'),
            icon: _refreshError is TeachinoNetworkException
                ? Icons.wifi_off_rounded
                : Icons.sync_problem_rounded,
            message: l10n.text('teachino.refreshFailed'),
            onRetry: () => unawaited(_load(refresh: true)),
          );
    if (courses.isEmpty) {
      final empty = GlassStateCard(
        key: const Key('teachino-empty'),
        icon: Icons.school_outlined,
        title: l10n.text('teachino.noCourses.title'),
        body: l10n.text('teachino.noCourses.body'),
      );
      if (hint == null) return refreshable(empty);
      return refreshable(GlassListBody(
        listKey: const Key('teachino-list'),
        children: [hint, const SizedBox(height: 16), empty],
      ));
    }
    final rows = [if (hint != null) hint];
    final count = rows.length + courses.length;
    return refreshable(GlassListBody.builder(
      listKey: const Key('teachino-list'),
      itemCount: count,
      itemBuilder: (context, index) {
        final last = index == count - 1;
        if (index < rows.length) {
          return Padding(
            padding: const EdgeInsets.only(bottom: _gap),
            child: rows[index],
          );
        }
        final course = courses[index - rows.length];
        final known = widget.dataSource.knownCourse(course);
        final name = course.name.isNotEmpty
            ? course.name
            : known?.name ?? l10n.text('teachino.course.unnamed');
        final details = [
          if (course.teacherName.isNotEmpty) course.teacherName,
          course.schoolyear,
        ];
        return Padding(
          padding: EdgeInsets.only(bottom: last ? 0 : _gap),
          child: GlassTile(
            key: ValueKey('teachino-course-${course.key}'),
            icon: Icons.school_outlined,
            leading: _CourseBadge(name: name, course: known),
            title: name,
            subtitle: details.join(' · '),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => unawaited(_open(course)),
          ),
        );
      },
    ));
  }
}

/// A course of Teachino: the days of its calendar with something on them,
/// and its folders with their materials.
class TeachinoCoursePage extends StatefulWidget {
  const TeachinoCoursePage({
    super.key,
    required this.course,
    required this.dataSource,
  });

  final TeachinoCourseRef course;
  final TeachinoDataSource dataSource;

  @override
  State<TeachinoCoursePage> createState() => _TeachinoCoursePageState();
}

class _TeachinoCoursePageState extends State<TeachinoCoursePage> {
  TeachinoCourseContent? _content;
  Object? _error;
  bool _loading = true;
  Future<void>? _pending;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() =>
      _pending ??= _run().whenComplete(() => _pending = null);

  Future<void> _run() async {
    setState(() => _loading = true);
    try {
      final content = await widget.dataSource.loadCourseContent(widget.course);
      if (!mounted) return;
      setState(() {
        _content = content;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        // A failed refresh keeps what was loaded before.
        if (_content == null) _error = error;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final name = widget.course.name.isNotEmpty
        ? widget.course.name
        : _content?.course.name ?? l10n.text('teachino.course.unnamed');
    return GlassPage(
      loading: _loading,
      header: GlassPageHeader(
        surfaceKey: const Key('teachino-course-app-header'),
        titleKey: const Key('teachino-course-header-title'),
        title: name,
        floatingMaxWidth:
            glassHeaderFloatingWidth(MediaQuery.sizeOf(context).width),
        actions: [
          HeaderDiscButton(
            key: const Key('teachino-course-refresh'),
            tooltip: l10n.text('appNotifications.refresh'),
            icon: Icons.refresh_rounded,
            onPressed: () => unawaited(_load()),
          ),
        ],
      ),
      body: Builder(builder: (context) => _body(context, name)),
    );
  }

  Widget _body(BuildContext context, String name) {
    final l10n = context.l10n;
    final content = _content;
    if (content == null) {
      final error = _error;
      if (error != null) {
        return _errorCard(
          context,
          error,
          key: const Key('teachino-course-error'),
          onRetry: () => unawaited(_load()),
        );
      }
      return const SizedBox.expand(key: Key('teachino-course-loading'));
    }
    final folders = content.foldersWithMaterials;
    final children = <Widget>[
      _CourseBanner(
        name: name,
        teacherName: widget.course.teacherName,
        course: content.course,
      ),
      if (content.isEmpty) ...[
        const SizedBox(height: 16),
        MediaQuery.removePadding(
          context: context,
          removeTop: true,
          removeBottom: true,
          child: GlassStateCard(
            key: const Key('teachino-course-empty'),
            icon: Icons.inbox_outlined,
            title: l10n.text('teachino.course.empty.title'),
            body: l10n.text('teachino.course.empty.body'),
          ),
        ),
      ],
      if (content.calendarDays.isNotEmpty) ...[
        GlassSectionHeading(
          titleKey: const Key('teachino-calendar-heading'),
          title: l10n.text('teachino.course.calendar'),
          count: content.calendarDays.length,
        ),
        for (final (index, day) in content.calendarDays.indexed)
          Padding(
            padding: EdgeInsets.only(
                bottom: index == content.calendarDays.length - 1 ? 0 : _gap),
            child: _CalendarDayCard(
              key: ValueKey('teachino-day-${day.day.toIso8601String()}'),
              day: day,
            ),
          ),
      ],
      if (folders.isNotEmpty) ...[
        GlassSectionHeading(
          titleKey: const Key('teachino-folders-heading'),
          title: l10n.text('teachino.course.folders'),
          count: folders.length,
        ),
        for (final (index, folder) in folders.indexed)
          Padding(
            padding:
                EdgeInsets.only(bottom: index == folders.length - 1 ? 0 : _gap),
            child: _FolderCard(
              key: ValueKey('teachino-folder-${folder.id}-$index'),
              folder: folder,
            ),
          ),
      ],
    ];
    return RefreshIndicator(
      edgeOffset: MediaQuery.paddingOf(context).top,
      onRefresh: _load,
      child: GlassListBody(
        listKey: const Key('teachino-course-list'),
        children: children,
      ),
    );
  }
}

/// The course in its colors, at the top of its page.
class _CourseBanner extends StatelessWidget {
  const _CourseBanner({
    required this.name,
    required this.teacherName,
    required this.course,
  });

  final String name, teacherName;
  final TeachinoCourse course;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = _courseColors(theme.colorScheme, course);
    return Container(
      key: const Key('teachino-course-banner'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: DesignTokens.cardBorderRadius,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            course.name.isNotEmpty ? course.name : name,
            style: theme.textTheme.titleMedium?.copyWith(
              color: colors.foreground,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (teacherName.isNotEmpty)
            Text(
              teacherName,
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.foreground.withValues(alpha: 0.85),
              ),
            ),
        ],
      ),
    );
  }
}

/// The counts of a material or item, as a short line.
String? _statisticsLine(
  AppLocalizations l10n,
  TeachinoContentStatistics statistics,
) {
  if (statistics.isEmpty) return null;
  return [
    for (final (key, count) in [
      ('teachino.stats.files', statistics.fileCount),
      ('teachino.stats.images', statistics.imageCount),
      ('teachino.stats.links', statistics.linkCount),
      ('teachino.stats.notes', statistics.noteCount),
      ('teachino.stats.assignments', statistics.interactiveAssignmentCount),
    ])
      if (count > 0) l10n.text(key, args: {'count': count.toString()}),
  ].join(' · ');
}

/// A row of a card: an icon, a title and an optional line below.
class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.title, this.subtitle});

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final subtitle = this.subtitle;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: scheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.bodyMedium),
                  if (subtitle != null)
                    Text(
                      subtitle,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A day of the calendar with its notes and materials.
class _CalendarDayCard extends StatelessWidget {
  const _CalendarDayCard({super.key, required this.day});

  final TeachinoCalendarDay day;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final localeTag = Localizations.localeOf(context).toLanguageTag();
    final date =
        l10n.capitalize(DateFormat.MMMMEEEEd(localeTag).format(day.day));
    final periodName = day.periodName;
    return GlassCard(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 2, 6, 4),
            child: Semantics(
              header: true,
              child: Text(
                [
                  date,
                  if (periodName != null && periodName.isNotEmpty) periodName
                ].join(' · '),
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          for (final event in day.events)
            switch (event) {
              TeachinoCalendarNote(:final note) => _Row(
                  icon: Icons.sticky_note_2_outlined,
                  title: note.isEmpty ? l10n.text('teachino.event.note') : note,
                ),
              TeachinoCalendarItem(:final name, :final statistics) => _Row(
                  icon: Icons.description_outlined,
                  title: name.isEmpty
                      ? l10n.text('teachino.material.unnamed')
                      : name,
                  subtitle: _statisticsLine(l10n, statistics),
                ),
              TeachinoUnknownEvent() => _Row(
                  icon: Icons.help_outline_rounded,
                  title: l10n.text('teachino.event.unknown'),
                ),
            },
        ],
      ),
    );
  }
}

/// A folder with its materials.
class _FolderCard extends StatelessWidget {
  const _FolderCard({super.key, required this.folder});

  final TeachinoFolder folder;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return GlassCard(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 2, 6, 4),
            child: Semantics(
              header: true,
              child: Row(
                children: [
                  Icon(Icons.folder_outlined,
                      size: 18, color: theme.colorScheme.onSurfaceVariant),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      folder.name.isEmpty
                          ? l10n.text('teachino.folder.unnamed')
                          : folder.name,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          for (final material in folder.materials)
            _Row(
              icon: Icons.description_outlined,
              title: material.name.isEmpty
                  ? l10n.text('teachino.material.unnamed')
                  : material.name,
              subtitle: _statisticsLine(l10n, material.statistics),
            ),
        ],
      ),
    );
  }
}
