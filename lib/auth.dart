import 'package:flutter_appauth/flutter_appauth.dart';

import 'config.dart';

class SignInResult {
  final String accessToken;
  final String refreshToken;
  SignInResult(this.accessToken, this.refreshToken);
}

/// One refresh token per Google account, so the app can act on every
/// account without you switching accounts in the YouTube app.
class Auth {
  static const _appAuth = FlutterAppAuth();
  static final _service = AuthorizationServiceConfiguration(
    authorizationEndpoint: 'https://accounts.google.com/o/oauth2/v2/auth',
    tokenEndpoint: 'https://oauth2.googleapis.com/token',
  );

  /// Opens Google sign-in with an account picker.
  static Future<SignInResult> signIn() async {
    if (Config.clientId.isEmpty) {
      throw Exception('No Google client ID was built into this app. '
          'Add the ANDROID_CLIENT_ID secret on GitHub and rebuild.');
    }
    final r = await _appAuth.authorizeAndExchangeCode(
      AuthorizationTokenRequest(
        Config.clientId,
        Config.redirectUrl,
        serviceConfiguration: _service,
        scopes: Config.scopes,
        promptValues: ['select_account', 'consent'],
        additionalParameters: {'access_type': 'offline'},
      ),
    );
    final access = r.accessToken;
    final refresh = r.refreshToken;
    if (access == null || refresh == null) {
      throw Exception('Google did not return tokens');
    }
    return SignInResult(access, refresh);
  }

  /// Fresh access token from a stored refresh token. Throws if the
  /// refresh token expired (e.g. after 7 days in "Testing" mode).
  static Future<String> accessToken(String refreshToken) async {
    final r = await _appAuth.token(
      TokenRequest(
        Config.clientId,
        Config.redirectUrl,
        refreshToken: refreshToken,
        serviceConfiguration: _service,
        scopes: Config.scopes,
      ),
    );
    final t = r.accessToken;
    if (t == null) throw Exception('No access token returned');
    return t;
  }
}
