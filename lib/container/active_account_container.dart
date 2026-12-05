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
import 'package:flutter/material.dart';
import 'package:flutter_built_redux/flutter_built_redux.dart';

/// The name of the signed-in account, wherever several accounts on this device
/// have to be told apart, such as two children at the same school (#182).
///
/// Null while only one account is saved: the app then looks as it always did.
String? activeAccountNameOf(AppState state) {
  final login = state.loginState;
  if (!login.loggedIn || login.otherAccounts.isEmpty) return null;
  return state.config?.fullName ?? login.username;
}

/// Builds [builder] with [activeAccountNameOf], and again whenever it changes.
class ActiveAccountNameBuilder extends StatelessWidget {
  const ActiveAccountNameBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, String? accountName) builder;

  @override
  Widget build(BuildContext context) =>
      StoreConnection<AppState, AppActions, String?>(
        connect: activeAccountNameOf,
        builder: (context, accountName, _) => builder(context, accountName),
      );
}
