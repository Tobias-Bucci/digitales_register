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

import 'package:dr/i18n/app_localizations.dart';
import 'package:dr/ui/glass_surface.dart';
import 'package:flutter/material.dart';

/// The pill that tells how many entries of the dashboard are new and leads to
/// them, in the style of either design.
///
/// It has no disabled state: while there is something new it can always be
/// tapped, and without anything new it is gone. A tap goes to the next new
/// entry and acknowledges it, the close button or a swipe acknowledges all of
/// them at once.
class NewEntriesIndicator extends StatelessWidget {
  const NewEntriesIndicator({
    super.key,
    required this.count,
    required this.modern,
    required this.onShow,
    required this.onDismiss,
    this.upward = false,
  });

  /// How far the pill can grow in a wide window.
  static const double maxWidth = 360;

  /// The height of the pill, a full touch target.
  static const double height = 48;

  static const Key pillKey = Key('dashboard-new-entries');
  static const Key showKey = Key('dashboard-show-new-entries');
  static const Key dismissKey = Key('dashboard-dismiss-new-entries');

  /// More than zero.
  final int count;

  /// The glass of the new design, or the tonal surface of Legacy, where it
  /// stands with the floating buttons.
  final bool modern;

  /// Whether the next new entry is above what is in view.
  final bool upward;

  final VoidCallback onShow;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final foreground = scheme.onPrimaryContainer;
    final label = l10n.newEntriesLabel(count);
    final dismissLabel = l10n.text('dashboard.banner.dismiss');
    final row = IconTheme.merge(
      data: IconThemeData(color: foreground, size: 20),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: TextButton.icon(
              key: showKey,
              onPressed: onShow,
              style: TextButton.styleFrom(
                foregroundColor: foreground,
                minimumSize: const Size(48, height),
                padding: const EdgeInsetsDirectional.only(start: 16, end: 12),
                shape: const StadiumBorder(),
                textStyle: theme.textTheme.labelLarge
                    ?.copyWith(fontWeight: FontWeight.w600),
                visualDensity: VisualDensity.standard,
                tapTargetSize: MaterialTapTargetSize.padded,
              ).merge(modern
                  ? ButtonStyle(
                      side: glassFocusSide(scheme),
                      mouseCursor: const WidgetStatePropertyAll(
                          NewDesignTheme.clickCursor),
                    )
                  : null),
              icon: AnimatedSwitcher(
                duration: _duration(context, 150),
                child: Icon(
                  upward
                      ? Icons.arrow_upward_rounded
                      : Icons.arrow_downward_rounded,
                  key: ValueKey(upward),
                ),
              ),
              label: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          SizedBox(
            height: 24,
            child: VerticalDivider(
              width: 1,
              thickness: 1,
              color: foreground.withValues(alpha: 0.24),
            ),
          ),
          IconButton(
            key: dismissKey,
            tooltip: dismissLabel,
            onPressed: onDismiss,
            color: foreground,
            icon: const Icon(Icons.close_rounded),
            style: IconButton.styleFrom(
              minimumSize: const Size.square(height),
              fixedSize: const Size.square(height),
              visualDensity: VisualDensity.standard,
              tapTargetSize: MaterialTapTargetSize.padded,
            ).merge(modern
                ? ButtonStyle(
                    side: glassFocusSide(scheme),
                    mouseCursor: const WidgetStatePropertyAll(
                        NewDesignTheme.clickCursor),
                  )
                : null),
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
    final Widget surface = modern
        ? FloatingGlass(
            surfaceKey: pillKey,
            tint: scheme.primaryContainer,
            opacity: DesignTokens.sheetOpacity,
            child: row,
          )
        : Material(
            key: pillKey,
            color: scheme.primaryContainer,
            elevation: 6,
            shadowColor: scheme.shadow,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: row,
          );
    return Semantics(
      container: true,
      liveRegion: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: maxWidth),
        // A swipe to either side acknowledges all, like the close button.
        child: Dismissible(
          key: const ValueKey('dashboard-new-entries-swipe'),
          // Gone at once, without shrinking first: the switcher above lets it
          // go, and a dismissed one must not be built again.
          resizeDuration: null,
          onDismissed: (_) => onDismiss(),
          child: surface,
        ),
      ),
    );
  }
}

Duration _duration(BuildContext context, int milliseconds) =>
    MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Duration(milliseconds: milliseconds);

/// Lets [indicator] appear from below and fade out again, or shows nothing
/// while it is null. Without motion when the system asks for less.
class AnimatedNewEntriesIndicator extends StatelessWidget {
  const AnimatedNewEntriesIndicator({super.key, required this.indicator});

  final NewEntriesIndicator? indicator;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: _duration(context, 220),
      reverseDuration: _duration(context, 160),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.4),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      // One key while it shows, so that a new count does not animate it anew.
      // A pill that comes back while the last one fades out is a new one: the
      // switcher gives every child it adds an element of its own.
      child: indicator == null
          ? const SizedBox.shrink(key: ValueKey('none'))
          : KeyedSubtree(
              key: const ValueKey('new-entries'),
              child: indicator!,
            ),
    );
  }
}
