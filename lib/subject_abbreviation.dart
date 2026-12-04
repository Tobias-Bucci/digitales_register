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
import 'package:dr/util.dart';
import 'package:flutter/widgets.dart' show StringCharacters;

/// The short names of subjects, in one place for every screen (#184).
///
/// The user's own abbreviations (`settingsState.subjectNicks`) are keyed by
/// the subject's name as the school's server spells it. Wherever a subject is
/// abbreviated, that abbreviation wins; only without one does a screen fall
/// back to its default.

/// The user's own abbreviation of [subject], or null if there is none.
///
/// Subject names are matched ignoring case, as the settings do. A blank
/// abbreviation counts as none.
String? customSubjectNick(BuiltMap<String, String> nicks, String subject) {
  final key = nicks.containsKey(subject)
      ? subject
      : findStringIgnoreCase(nicks.keys, subject);
  final nick = key == null ? null : nicks[key]?.trim();
  return nick == null || nick.isEmpty ? null : nick;
}

/// How [subject] is shown where there is room for an abbreviation only: the
/// user's own abbreviation, otherwise the first two letters of
/// [displayName], the name the reader sees (see [subjectLetters]).
///
/// [subject] is the name as the server spells it; [displayName] defaults to it.
String subjectAbbreviation(
  String subject,
  BuiltMap<String, String> nicks, {
  String? displayName,
}) =>
    customSubjectNick(nicks, subject) ?? subjectLetters(displayName ?? subject);

final RegExp _letter = RegExp(r'\p{L}', unicode: true);

/// The first two letters of a subject for its mark: "Ma" for "Mathematik" and
/// "Mu" for "Musik", so that subjects with the same initial stay apart (#181).
///
/// Counts characters as the reader sees them (grapheme clusters), so an
/// umlaut is never cut apart. A name of one letter, or whose second character
/// is not a letter, as in "E-Technik", keeps only its first: "E".
///
/// This is the default of [subjectAbbreviation]; screens use that instead, so
/// that the user's own abbreviations apply.
String subjectLetters(String subject) {
  final characters = subject.trim().characters.take(2).toList();
  if (characters.isEmpty) return '';
  final first = characters.first.toUpperCase();
  if (characters.length < 2 || !_letter.hasMatch(characters[1])) return first;
  return '$first${characters[1].toLowerCase()}';
}
