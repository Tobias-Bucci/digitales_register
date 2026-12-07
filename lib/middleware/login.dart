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

part of 'middleware.dart';

final _loginMiddleware =
    MiddlewareBuilder<AppState, AppStateBuilder, AppActions>()
      ..add(LoginActionsNames.logout, _logout)
      ..add(LoginActionsNames.login, _login)
      ..add(LoginActionsNames.loginFailed, _loginFailed)
      ..add(LoginActionsNames.showChangePass, _showChangePass)
      ..add(LoginActionsNames.changePass, _changePass)
      ..add(LoginActionsNames.requestPassReset, _requestPassReset)
      ..add(LoginActionsNames.resetPass, _resetPass)
      ..add(LoginActionsNames.addAccount, _addAccount)
      ..add(LoginActionsNames.selectAccount, _selectAccount)
      ..add(LoginActionsNames.removeAccount, _removeAccount)
      ..add(LoginActionsNames.removeCurrentAccount, _removeCurrentAccount);

Future<String> _loginText(
  String key, {
  Map<String, String> args = const {},
}) async {
  final l10n = await AppLocalizations.load(
    appLanguageController.language.locale,
  );
  return l10n.text(key, args: args);
}

Future<void> _logout(
  MiddlewareApi<AppState, AppStateBuilder, AppActions> api,
  ActionHandler next,
  Action<LogoutPayload> action,
) async {
  Future<bool> bestEffort(Future<void> Function() operation) async {
    try {
      await operation();
      return true;
    } catch (error, stack) {
      diagnostics.report(error, stack, DiagnosticError.storage);
      return false;
    }
  }

  if (action.payload.hard && !action.payload.sessionLost) {
    await schoolNotificationOperation(schoolNotifications.deactivate);
  }
  // The Teachino session of the web view belongs to the account.
  await _clearTeachinoWebSession();
  if (action.payload.hard &&
      api.state.loginState.loggedIn &&
      api.state.loginState.username != null) {
    await bestEffort(() => statePersistenceService.flush(
          state: api.state,
          deletedData: deletedData,
          server: wrapper.loginAddress,
          writer: _persistWriter(),
          keyFactory: getStorageKey,
        ));
  }
  var savedLogin = <String, dynamic>{};
  // Signing out keeps the account on the device, marked as signed out: it is
  // listed on the sign-in screen and signs in again without the password.
  // Only removing the account deletes it. A browser may be shared, the demo
  // has no real account, and an expired session keeps its former behavior:
  // there the credentials of the account are forgotten.
  var keepAccount = false;
  if (action.payload.hard) {
    await bestEffort(() async {
      savedLogin = decodeStoredLogin(await secureStorage.read(key: 'login'));
    });
    keepAccount = !kIsWeb &&
        !action.payload.forced &&
        !api.state.isDemo &&
        savedLogin['user'] != null &&
        savedLogin['pass'] != null &&
        savedLogin['url'] != null;
    final saved = await bestEffort(() => secureStorage.write(
          key: "login",
          value: json.encode(keepAccount
              ? <String, Object?>{...savedLogin, signedOutKey: true}
              : <String, Object?>{
                  "url": wrapper.url,
                  'otherAccounts': savedLogin['otherAccounts'] ?? <Object?>[],
                }),
        ));
    if (!saved && await bestEffort(() => secureStorage.delete(key: 'login'))) {
      // If rewriting credentials fails but deletion works, prioritize logout
      // over retaining the secondary account list in a damaged store. An
      // unmarked account left behind would sign in again at the next start.
      savedLogin = <String, dynamic>{};
      keepAccount = false;
    }
  }
  // In a browser, which may be shared, signing out always removes the
  // account's saved register data as well (cookies go with the session).
  if ((kIsWeb || api.state.settingsState.deleteDataOnLogout) &&
      action.payload.hard) {
    await bestEffort(() => api.actions.deleteData());
  }
  if (!action.payload.forced) {
    assert(action.payload.hard);
    wrapper.logout(hard: action.payload.hard);
  }
  if (action.payload.hard) {
    appClock.setDemoMode(false);
  }
  await next(action);
  if (action.payload.hard) {
    _cancelNoInternetRetry();
    _noInternetRetryInFlight = false;
    statePersistenceService.clear();
    _clearRuntimeCaches();
    await bestEffort(androidWidgetSnapshotService.clear);
    _replaceWrapper();
    await api.actions.mountAppState(_emptyAppStateKeepingSettings(api.state));
    // Do not reload credentials after a failed storage write: it would log the
    // user straight back in. The explicit logout owns the in-memory state.
    await api.actions.loginActions.setAvailableAccounts([
      if (keepAccount) savedLogin['user'] as String,
      ...(savedLogin['otherAccounts'] as List? ?? <Object?>[])
          .map((dynamic account) => account['user'] as String),
    ]);
    await api.actions.routingActions.showLogin();
  }
}

Future<void> _login(
  MiddlewareApi<AppState, AppStateBuilder, AppActions> api,
  ActionHandler next,
  Action<LoginPayload> action,
) async {
  await next(action);
  var failureDispatched = false;
  Future<void> fail(LoginFailedPayload payload) {
    failureDispatched = true;
    return api.actions.loginActions.loginFailed(payload);
  }

  try {
    if (action.payload.user == "" || action.payload.pass == "") {
      final emptyCredentials = await _loginText('login.emptyCredentials');
      await fail(
        LoginFailedPayload(
          (b) => b
            ..cause = emptyCredentials
            ..username = action.payload.user,
        ),
      );
      return;
    }

    final rawUrl = action.payload.url.trim();
    final isDemoLogin = action.payload.user == 'demo' &&
        action.payload.pass == 'demo' &&
        rawUrl.isEmpty;

    final url = isDemoLogin ? '' : fixupUrl(rawUrl);
    if (!isDemoLogin && Uri.parse(url).scheme != 'https') {
      final httpsRequired = await _loginText('login.httpsRequired');
      await fail(
        LoginFailedPayload(
          (b) => b
            ..cause = httpsRequired
            ..username = action.payload.user,
        ),
      );
      return;
    }
    // The web app reaches schools only through its proxy, which serves
    // addresses on digitalesregister.it and nothing else.
    if (usesSchoolProxy &&
        !isDemoLogin &&
        !isProxiedSchoolHost(Uri.parse(url).host)) {
      final unsupported = await _loginText('login.webSchoolUnsupported');
      await fail(
        LoginFailedPayload(
          (b) => b
            ..cause = unsupported
            ..username = action.payload.user,
        ),
      );
      return;
    }
    await api.actions.loginActions.loggingIn();

    // We need to set the url earlier because other parts of the app will try to read it
    // because we pretend we are logged in earlier than we actually are.
    wrapper.url = url;
    // Post-login loads capture this identity to reject responses from another
    // account. Set it before loggedIn starts those loads, not afterwards.
    await api.actions.setUrl(url);

    bool offlineLogin = false;
    if (action.payload.fromStorage) {
      // log the user in locally so they don't have to
      // wait for the network request to finish
      assert(action.payload.fromStorage);
      await startupTimeline.step(
        'p3_offline_sign_in',
        () => api.actions.loginActions.loggedIn(
          LoggedInPayload(
            (b) => b
              ..username = action.payload.user
              ..fromStorage = true
              ..offlineOnly = true
              ..keepShowingLoadingIndicator = true,
          ),
        ),
      );
      await api.actions.setUrl(url);
      offlineLogin = true;
      // The saved data is on screen now. On a cold start the launch animation
      // may uncover it: the online sign-in below can take up to its request
      // timeouts, and the dashboard shows its progress (no-op later on).
      appLaunchGate.open();
    }

    final loginWrapper = wrapper
      ..onRequestTwoFactorCode = ({required wasWrong}) =>
          showTwoFactorCodeDialog(navigatorKey!.currentContext!,
              wasWrong: wasWrong);
    dynamic result;
    final signedIn =
        await startupTimeline.step<bool>('p4_online_sign_in', () async {
      result = await loginWrapper.login(
        action.payload.user,
        action.payload.pass,
        null,
        url,
        logout: () {
          // A response from an account we have left must not log out the new one.
          if (!identical(wrapper, loginWrapper)) return;
          unawaited(_sessionLost(api, loginWrapper));
        },
        configLoaded: () => api.actions.setConfig(wrapper.config),
        relogin: api.actions.loginActions.automaticallyReloggedIn.call,
        addProtocolItem: api.actions.addNetworkProtocolItem.call,
      );
      return loginWrapper.loggedIn;
    });
    // The account was switched while signing in: the retired session's
    // outcome belongs to nobody, and must not show up as this account's.
    if (!identical(wrapper, loginWrapper)) return;
    if (signedIn) {
      if (!wrapper.config.isStudentOrParent) {
        wrapper.logout(hard: true);
        // This account can never use the app: do not sign in with it again.
        await api.actions.savePassActions.delete();
        final unsupportedMessage = await _loginText(
          'login.userTypeUnsupported.message',
        );
        await fail(
          LoginFailedPayload((b) => b..cause = unsupportedMessage),
        );
        showUserTypeNotSupported(url);
        return;
      }

      await api.actions.loginActions.loggedIn(
        LoggedInPayload(
          (b) => b
            ..username = wrapper.user
            ..fromStorage = action.payload.fromStorage
            ..secondaryOnlineLogin = offlineLogin,
        ),
      );
    } else if (result is Map && result["error"] == "password_expired") {
      await api.actions.savePassActions.delete();
      await api.actions.loginActions.showChangePass(true);
    } else {
      final noInternet = wrapper.noInternet;
      if (noInternet) {
        await api.actions.noInternet(true);
        if (action.payload.fromStorage) {
          assert(action.payload.fromStorage);
          await api.actions.loginActions.loggedIn(
            LoggedInPayload(
              (b) => b
                ..username = action.payload.user
                ..fromStorage = true
                ..offlineOnly = true,
            ),
          );
          await api.actions.setUrl(url);
          return;
        }
      }
      // Only a password the server rejected is forgotten (#159). A server
      // error, an unreadable page or a session that ended right after the
      // sign-in says nothing about the password; the next start tries again.
      if (wrapper.error == 'login.credentialsRejected') {
        await api.actions.savePassActions.delete();
      }
      final failureMessage = (await _loadMiddlewareLocalizations(api.state))
          .requestError(wrapper.error);
      await fail(
        LoginFailedPayload(
          (b) => b
            ..cause = failureMessage
            ..username = action.payload.user,
        ),
      );
    }
    await api.actions.setUrl(url);
  } catch (error, stack) {
    diagnostics.report(error, stack, DiagnosticError.login);
    if (failureDispatched) return;
    wrapper.logout(hard: true);
    await fail(
      LoginFailedPayload((b) => b
        ..cause = tr('error.generic')
        ..username = action.payload.user),
    );
  }
}

/// The session wrapper gave up: a re-login failed, or the server ended the
/// session of an account without a saved password. The wrapper has already
/// dropped its credentials, so every request would quietly return nothing
/// while the app still looked signed in (#160). Sign out visibly instead and
/// say why on the login page.
Future<void> _sessionLost(
  MiddlewareApi<AppState, AppStateBuilder, AppActions> api,
  Wrapper session,
) async {
  final rejected = session.error == 'login.credentialsRejected';
  final username = api.state.loginState.username;
  final passwordSaved = !api.state.settingsState.noPasswordSaving;
  // Without a saved password the logout is the same as before. With one, the
  // account stays on the device, marked as signed out, and its school
  // notifications stay on, unless the server rejected the password (#159);
  // then it is forgotten as before.
  await api.actions.loginActions.logout(
    LogoutPayload(
      (b) => b
        ..hard = true
        ..forced = !passwordSaved || rejected
        ..sessionLost = passwordSaved && !rejected,
    ),
  );
  final l10n = await _loadMiddlewareLocalizations(api.state);
  await api.actions.loginActions.loginFailed(
    LoginFailedPayload(
      (b) => b
        ..cause = rejected
            ? l10n.requestError(session.error)
            : l10n.text('error.session')
        ..username = username,
    ),
  );
}

Future<void> _changePass(
  MiddlewareApi<AppState, AppStateBuilder, AppActions> api,
  ActionHandler next,
  Action<ChangePassPayload> action,
) async {
  await next(action);
  final dynamic result = await wrapper.changePass(
    action.payload.url,
    action.payload.user,
    action.payload.oldPass,
    action.payload.newPass,
  );
  await api.actions.savePassActions.save();
  if (result == null) {
    return;
  }
  if (result["error"] != null) {
    final failureMessage = (await _loadMiddlewareLocalizations(api.state))
        .requestError(wrapper.error);
    await api.actions.loginActions.loginFailed(
      LoginFailedPayload(
        (b) => b
          ..cause = failureMessage
          ..username = action.payload.user,
      ),
    );
  } else {
    await api.actions.loginActions.login(
      LoginPayload(
        (b) => b
          ..user = action.payload.user
          ..pass = action.payload.newPass
          ..fromStorage = false
          ..url = action.payload.url,
      ),
    );
    navigatorKey?.currentState?.pop();
    showSnackBar(await _loginText('login.passwordChangedSuccess'));
  }
}

Future<void> _loginFailed(
  MiddlewareApi<AppState, AppStateBuilder, AppActions> api,
  ActionHandler next,
  Action<LoginFailedPayload> action,
) async {
  await next(action);
  // The saved password is deleted where the cause is known to be a rejected
  // password (see _login), not for every failure.
  await api.actions.routingActions.showLogin();
}

Future<void> _showChangePass(
  MiddlewareApi<AppState, AppStateBuilder, AppActions> api,
  ActionHandler next,
  Action<void> action,
) async {
  await api.actions.routingActions.showLogin();
  await next(action);
}

@visibleForTesting
dio.Dio? passDio;

Future<void> _requestPassReset(
  MiddlewareApi<AppState, AppStateBuilder, AppActions> api,
  ActionHandler next,
  Action<RequestPassResetPayload> action,
) async {
  await next(action);
  if (!wrapper.isAppInForeground) return;
  // the api url DOES NOT contain /v2/ in the path. This is intentional.
  try {
    final dynamic result = (await (passDio ?? wrapper.dio).post<dynamic>(
      "${api.state.url}/api/auth/resetPassword",
      data: {"email": action.payload.email, "username": action.payload.user},
    ))
        .data;
    if (getMap(result)?["error"] != null) {
      await api.actions.loginActions.passResetFailed(
        "[${result["error"]}]: ${result["message"]}",
      );
    } else {
      await api.actions.loginActions.passResetSucceeded(
        (result["message"] as String?)!,
      );
    }
  } catch (e) {
    if (!wrapper.isAppInForeground) return;
    if (await cannotConnectTo(api.state.url!)) {
      final noConnectionMessage = await _loginText(
        'login.noConnectionWithUrl',
        args: {'url': api.state.url!},
      );
      await api.actions.loginActions.passResetFailed(noConnectionMessage);
    } else {
      rethrow;
    }
  }
}

Future<void> _resetPass(
  MiddlewareApi<AppState, AppStateBuilder, AppActions> api,
  ActionHandler next,
  Action<String> action,
) async {
  if (!wrapper.isAppInForeground) return;
  // the api url DOES NOT contain /v2/ in the path. This is intentional.
  final dynamic result = (await (passDio ?? wrapper.dio).post<dynamic>(
    "${api.state.url}/api/auth/setNewPassword",
    data: {
      "username": "",
      "token": api.state.loginState.resetPassState.token,
      "email": api.state.loginState.resetPassState.email,
      "oldPassword": "",
      "newPassword": action.payload,
    },
  ))
      .data;
  if (result["error"] != null) {
    await api.actions.loginActions.passResetFailed(
      "[${result["error"]}]: ${result["message"]}",
    );
  } else {
    await api.actions.loginActions.passResetSucceeded(
      result["message"] as String,
    );
  }
}

Future<void> _addAccount(
  MiddlewareApi<AppState, AppStateBuilder, AppActions> api,
  ActionHandler next,
  Action<void> action,
) async {
  await next(action);
  // Keep configured accounts independently of automatic sign-in.
  final loginStorage = await secureStorage.read(key: "login");
  if (loginStorage != null) {
    // Move the current default user credentials into `otherAccounts`
    final dynamic login = json.decode(loginStorage);
    final otherAccounts = login["otherAccounts"] as List? ?? <Object?>[];
    if (login["user"] != null &&
        login["pass"] != null &&
        login["url"] != null) {
      otherAccounts.insert(0, <String, Object?>{
        "user": login["user"],
        "pass": login["pass"],
        "url": login["url"],
      });
    }
    await secureStorage.write(
      key: "login",
      value: json.encode(<String, Object?>{
        "url": login["url"],
        "otherAccounts": otherAccounts,
      }),
    );
  }
  await _switchAccountSession(api);
}

Future<void> _selectAccount(
  MiddlewareApi<AppState, AppStateBuilder, AppActions> api,
  ActionHandler next,
  Action<int> action,
) async {
  // The account that was open, if any: choosing one on the sign-in screen is
  // signing in, not switching.
  final previous = api.state.loginState.loggedIn
      ? (api.state.url, api.state.loginState.username)
      : null;
  await next(action);
  final login = decodeStoredLogin(await secureStorage.read(key: 'login'));
  login["otherAccounts"] ??= <Object?>[];
  final otherAccounts = login["otherAccounts"] as List<Object?>;
  var selectedIndex = action.payload;
  if (login["user"] != null && login["pass"] != null && login["url"] != null) {
    // On the sign-in screen the primary account may be part of the visible
    // list. While signed in, that list contains only the other accounts.
    if (!primaryAccountListed(login,
        loggedIn: api.state.loginState.loggedIn,
        noPasswordSaving: api.state.settingsState.noPasswordSaving)) {
      selectedIndex += 1;
    }
    otherAccounts.insert(0, <String, Object?>{
      "user": login["user"],
      "pass": login["pass"],
      "url": login["url"],
    });
  }
  if (selectedIndex < 0 || selectedIndex >= otherAccounts.length) return;
  final dynamic selected = otherAccounts.removeAt(selectedIndex);
  login["user"] = selected["user"];
  login["pass"] = selected["pass"];
  login["url"] = selected["url"];
  // Choosing an account is signing in with it.
  login.remove(signedOutKey);
  await secureStorage.write(key: "login", value: json.encode(login));
  await _switchAccountSession(api, explicitSelection: true);
  final switchedTo = switchedAccountName(previous, api.state);
  if (switchedTo != null) {
    // Says whose data the app shows now, with several children (#182).
    showSnackBar(
        await _loginText('account.switched', args: {'name': switchedTo}));
  }
}

/// The name of the account that [state] has open after an account was
/// selected while [previous] (server, user) was open, or null if nothing was
/// switched: no account was open before (choosing one on the sign-in screen is
/// signing in), the sign-in failed (that has its own message), or it is the
/// same account.
@visibleForTesting
String? switchedAccountName((String?, String?)? previous, AppState state) {
  final user = state.loginState.username;
  if (previous == null || !state.loginState.loggedIn || user == null) {
    return null;
  }
  if ((state.url, user) == previous) return null;
  return state.config?.fullName ?? user;
}

Future<void> _switchAccountSession(
    MiddlewareApi<AppState, AppStateBuilder, AppActions> api,
    {bool explicitSelection = false}) async {
  await schoolNotificationOperation(
      () => schoolNotifications.deactivate(switchingAccount: true));
  // Save the outgoing account before clearing its state. This is a session
  // transition, so the explicit logout's credential/data deletion does not apply.
  await statePersistenceService.flush(
    state: api.state,
    deletedData: deletedData,
    server: wrapper.loginAddress,
    writer: _persistWriter(),
    keyFactory: getStorageKey,
  );
  wrapper.onLogout = null;
  wrapper.logout(hard: true);
  await _clearTeachinoWebSession();
  appClock.setDemoMode(false);
  await api.actions.mountAppState(_emptyAppStateKeepingSettings(api.state));
  if (explicitSelection) {
    await _loadAccounts(api, explicitSelection: true);
  } else {
    await api.actions.load();
  }
}

Future<void> _removeAccount(
  MiddlewareApi<AppState, AppStateBuilder, AppActions> api,
  ActionHandler next,
  Action<int> action,
) async {
  await next(action);
  final rawLogin = await secureStorage.read(key: 'login');
  if (rawLogin == null) return;
  final login = decodeStoredLogin(rawLogin);
  final rawAccounts = login['otherAccounts'] as List? ?? <Object?>[];
  final includesPrimary = primaryAccountListed(login,
      loggedIn: api.state.loginState.loggedIn,
      noPasswordSaving: api.state.settingsState.noPasswordSaving);
  final index = action.payload - (includesPrimary ? 1 : 0);
  Map? removed;
  if (includesPrimary && action.payload == 0) {
    removed = Map<String, dynamic>.from(login);
    login.remove('user');
    login.remove('pass');
    login.remove(signedOutKey);
  } else {
    if (index < 0 || index >= rawAccounts.length) return;
    removed = getMap(rawAccounts.removeAt(index));
  }
  final user = getString(removed?['user']);
  final url = getString(removed?['url']);
  if (user != null && url != null) {
    await _deleteLocalAccountData(user: user, url: url);
  }
  login['otherAccounts'] = rawAccounts;
  await secureStorage.write(key: 'login', value: json.encode(login));
  await api.actions.loginActions.setAvailableAccounts(
    [
      if (includesPrimary && action.payload != 0) login['user'] as String,
      ...rawAccounts
          .map((account) => getString(getMap(account)?['user']))
          .whereType<String>(),
    ],
  );
}

Future<void> _removeCurrentAccount(
  MiddlewareApi<AppState, AppStateBuilder, AppActions> api,
  ActionHandler next,
  Action<void> action,
) async {
  await next(action);
  // Nothing pending may be written for this account once its data is gone.
  statePersistenceService.clear();

  final rawLogin = await secureStorage.read(key: 'login');
  final login = rawLogin == null ? null : getMap(rawLogin);
  final user = getString(login?['user']) ?? wrapper.user;
  final url = getString(login?['url']) ?? wrapper.url;
  if (user != null && url != null) {
    await _deleteLocalAccountData(user: user, url: url);
  }

  final otherAccounts = login?['otherAccounts'];
  if (otherAccounts is List && otherAccounts.isNotEmpty) {
    await secureStorage.write(
      key: 'login',
      value: json.encode(<String, Object?>{'otherAccounts': otherAccounts}),
    );
  } else {
    await secureStorage.delete(key: 'login');
  }

  appClock.setDemoMode(false);
  statePersistenceService.clear();
  _clearRuntimeCaches();
  await androidWidgetSnapshotService.clear();
  wrapper.logout(hard: true);
  _replaceWrapper();
  await api.actions.mountAppState(_emptyAppStateKeepingSettings(api.state));
  await api.actions.loginActions.setAvailableAccounts(
    otherAccounts is List
        ? otherAccounts
            .map((account) => getString(getMap(account)?['user']))
            .whereType<String>()
            .toList()
        : <String>[],
  );
  await api.actions.routingActions.showLogin();
}

Future<void> _deleteLocalAccountData({
  required String user,
  required String url,
}) async {
  // The same scope and storage key the account's session has once it is
  // signed in (Wrapper.loginAddress): a saved URL may end with a slash.
  final account = LocalDataAccount(
    scope: AccountScope(fixupUrl(url), user),
    storageKey: getStorageKey(
        user, '${schoolApiBase(fixupUrl(url))}$schoolLoginEndpoint'),
  );
  // Behind every write already started: a slow older write must not put the
  // deleted state back.
  await statePersistenceService.runExclusive(() => localDataInventory
      .deleteForAccount(account, LocalDataTrigger.removeAccount));
}

AppState _emptyAppStateKeepingSettings(AppState state) {
  // The learning notes belong to the account that is left. Nothing may be
  // saved for the next one until its own have been loaded.
  _studyDataScope = null;
  return AppState((b) =>
      b.settingsState.replace(StudyData.empty.applyTo(state.settingsState)));
}

/// The page for accounts that are neither students nor parents, with a button
/// to the website of the school at [url].
@visibleForTesting
void showUserTypeNotSupported(String url) {
  navigatorKey?.currentState?.push(
    MaterialPageRoute<void>(
      builder: (context) => UserTypeUnsupportedPage(
        onOpenWebsite: () => openExternalLink(url),
      ),
    ),
  );
}
