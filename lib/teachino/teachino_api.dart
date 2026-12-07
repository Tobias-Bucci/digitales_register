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

// The requests of the Teachino sign-in, as the web client makes them.
//
// The app only signs in: it asks the register for a one-time code and hands
// the address with that code to the web view (or the browser), where
// Teachino's own website takes over. Redirects are never followed by the
// app; the code is only sent to Teachino's API over HTTPS. The errors carry
// the step and the HTTP status only, never an address, a header or a body,
// since all of them may hold codes.

import 'package:dio/dio.dart';
import 'package:dr/teachino/teachino_parsing.dart';

/// A step of the sign-in, for errors.
enum TeachinoStep {
  launch,
  registerCode,
}

/// Something went wrong with Teachino. [toString] names only the kind, the
/// step and the status.
sealed class TeachinoException implements Exception {
  const TeachinoException(this.step);

  final TeachinoStep? step;
}

/// The register page has no Teachino link: the school does not use it.
final class TeachinoNotAvailableException extends TeachinoException {
  const TeachinoNotAvailableException() : super(null);

  @override
  String toString() => 'TeachinoNotAvailableException';
}

/// No answer: no connection, a timeout or a broken connection.
final class TeachinoNetworkException extends TeachinoException {
  const TeachinoNetworkException(super.step, {this.isTimeout = false});

  final bool isTimeout;

  @override
  String toString() =>
      'TeachinoNetworkException(${step?.name}, timeout: $isTimeout)';
}

/// The register did not hand out a code: its request failed, offline
/// included, or its session could not be renewed.
final class TeachinoRegisterException extends TeachinoException {
  const TeachinoRegisterException() : super(TeachinoStep.registerCode);

  @override
  String toString() => 'TeachinoRegisterException';
}

/// Teachino refused the launch link (HTTP 401 or 403).
final class TeachinoAuthException extends TeachinoException {
  const TeachinoAuthException(super.step, {this.statusCode});

  final int? statusCode;

  @override
  String toString() => 'TeachinoAuthException(${step?.name}, $statusCode)';
}

/// An answer the integration does not know: another status, a redirect
/// without the expected Location, another host, or a body it cannot read.
final class TeachinoUnexpectedResponseException extends TeachinoException {
  const TeachinoUnexpectedResponseException(super.step, {this.statusCode});

  final int? statusCode;

  @override
  String toString() =>
      'TeachinoUnexpectedResponseException(${step?.name}, $statusCode)';
}

/// Asks the register (step 2, `api/auth/oauth_generate_code`) for a code for
/// [login], in the session of the account. Returns the decoded answer, or
/// null when the request failed.
typedef TeachinoRegisterCodeRequest = Future<Object?> Function(
  TeachinoRegisterLogin login,
);

/// The sign-in to Teachino through the register.
class TeachinoApi {
  TeachinoApi({
    required Dio dio,
    required this.registerBase,
    required this.requestRegisterCode,
  }) : _dio = dio;

  /// A Dio for Teachino alone: no cookies, no interceptors that record
  /// addresses or bodies.
  static Dio createDio() => Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 20),
        followRedirects: false,
        maxRedirects: 0,
        // Every status is read by the step that asked.
        validateStatus: (_) => true,
      ));

  final Dio _dio;

  /// Ends every request and frees the connections.
  void close() => _dio.close(force: true);

  /// `{base}/v2/` of the register of the account, to check step 1.
  final Uri registerBase;
  final TeachinoRegisterCodeRequest requestRegisterCode;

  Options get _noRedirects => Options(
        followRedirects: false,
        maxRedirects: 0,
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      );

  Future<Response<T>> _send<T>(
    TeachinoStep step,
    Future<Response<T>> Function() request,
  ) async {
    try {
      return await request();
    } on DioException catch (error) {
      // Its message and request options hold the address.
      throw TeachinoNetworkException(
        step,
        isTimeout: error.type == DioExceptionType.connectionTimeout ||
            error.type == DioExceptionType.sendTimeout ||
            error.type == DioExceptionType.receiveTimeout,
      );
    }
  }

  /// The absolute Location of a redirect answer, or null.
  Uri? _redirect(Uri requested, Response<Object?> response) {
    final status = response.statusCode ?? 0;
    if (status < 300 || status >= 400) return null;
    return resolveLocation(requested, response.headers.value('location'));
  }

  Never _unexpected(TeachinoStep step, Response<Object?> response) {
    final status = response.statusCode;
    if (status == 401 || status == 403) {
      throw TeachinoAuthException(step, statusCode: status);
    }
    throw TeachinoUnexpectedResponseException(step, statusCode: status);
  }

  /// Steps 1 and 2: from the [launchUrl] of the register page to the
  /// one-time address on Teachino's API that signs the student in.
  ///
  /// Opened in a web view or browser, the address redirects to Teachino's web
  /// app with the student's courses. It holds a one-time code in its query,
  /// as in Teachino's own flow: never log or show it.
  Future<Uri> signInUrl(Uri launchUrl) async {
    if (!isTeachinoUri(launchUrl, teachinoApiHost)) {
      throw const TeachinoNotAvailableException();
    }
    final login = await resolveLaunchLink(launchUrl);
    return generateCode(login);
  }

  /// Step 1: where the launch link sends the user to sign in at the register.
  Future<TeachinoRegisterLogin> resolveLaunchLink(Uri launchUrl) async {
    const step = TeachinoStep.launch;
    final response = await _send(
        step, () => _dio.getUri<Object?>(launchUrl, options: _noRedirects));
    final location = _redirect(launchUrl, response);
    final login = location == null
        ? null
        : parseRegisterLoginRedirect(location, registerBase: registerBase);
    return login ?? _unexpected(step, response);
  }

  /// Step 2: the register hands out a code for Teachino.
  Future<Uri> generateCode(TeachinoRegisterLogin login) async {
    // The request of the register reports its own failures as null.
    final answer = await requestRegisterCode(login);
    if (answer == null) throw const TeachinoRegisterException();
    return parseOAuthCodeResponse(answer) ??
        (throw const TeachinoUnexpectedResponseException(
            TeachinoStep.registerCode));
  }
}
