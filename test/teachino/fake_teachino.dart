import 'package:dio/dio.dart';

// Fake values only: no real tenant, client id or code.
const fakeTenant = 'testschool';
const fakeClientId = 'FAKECLIENTID0001';
const fakeCode = 'FAKE-OAUTH-CODE';

const fakeLaunchUrl = 'https://api.app.teachino.io/digreg/main'
    '?tenant_id=$fakeTenant&school=Test+School+Name';

/// The Location of step 1, as the server writes it (with "&&").
String fakeRegisterLoginLocation(String registerBase) =>
    '${registerBase}login?client_id=$fakeClientId&&redirect_url='
    '${Uri.encodeComponent('https://api.app.teachino.io/digreg/main?digreg_tenantid=$fakeTenant')}';

/// The JSON of step 2, with escaped slashes as PHP writes them.
const fakeOAuthCodeBody = '{"redirect_url":"https:\\/\\/api.app.teachino.io'
    '\\/digreg\\/main?digreg_tenantid=$fakeTenant&code=$fakeCode'
    '&school_id=$fakeTenant"}';

/// The address of step 2, as the app hands it to the web view.
final fakeSignInUrl = Uri.parse('https://api.app.teachino.io/digreg/main'
    '?digreg_tenantid=$fakeTenant&code=$fakeCode&school_id=$fakeTenant');

/// Answers step 1 like Teachino's API: the launch link redirects to the
/// login page of the register.
class FakeTeachinoServer implements HttpClientAdapter {
  FakeTeachinoServer({required this.registerBase});

  final String registerBase;
  final requests = <RequestOptions>[];

  /// A status to answer with instead of the redirect.
  int? status;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<List<int>>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final status = this.status;
    if (status != null) return ResponseBody.fromString('', status);
    if (options.uri.path == '/digreg/main') {
      return ResponseBody.fromString('', 302, headers: {
        'location': [fakeRegisterLoginLocation(registerBase)],
      });
    }
    return ResponseBody.fromString('', 404);
  }

  @override
  void close({bool force = false}) {}
}
