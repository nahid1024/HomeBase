import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../ui/core/platform/macos_menu_bar_bridge.dart';

const String kGoogleDriveAppDataScope =
    'https://www.googleapis.com/auth/drive.appdata';

@immutable
class GoogleDriveAccount {
  const GoogleDriveAccount({
    required this.email,
    this.displayName,
    this.photoUrl,
  });

  final String email;
  final String? displayName;
  final String? photoUrl;
}

class GoogleDriveConfigException implements Exception {
  const GoogleDriveConfigException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract interface class GoogleDriveAuthService {
  bool get isSupported;

  Future<GoogleDriveAccount?> attemptLightweightRestore();
  Future<GoogleDriveAccount?> signIn();
  Future<void> signOut();
  Future<String?> getAccessToken({bool interactive = false});
  Future<void> clearAccessToken(String accessToken);
}

class NoopGoogleDriveAuthService implements GoogleDriveAuthService {
  const NoopGoogleDriveAuthService();

  @override
  bool get isSupported => false;

  @override
  Future<GoogleDriveAccount?> attemptLightweightRestore() async => null;

  @override
  Future<GoogleDriveAccount?> signIn() async => null;

  @override
  Future<void> signOut() async {}

  @override
  Future<String?> getAccessToken({bool interactive = false}) async => null;

  @override
  Future<void> clearAccessToken(String accessToken) async {}
}

class GoogleSignInDriveAuthService implements GoogleDriveAuthService {
  GoogleSignInDriveAuthService({
    this._prefs,
    String? serverClientId,
    String? macOsClientId,
    GoogleSignIn? googleSignIn,
  }) : _envServerClientId =
           serverClientId ??
           const String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID'),
       _envMacOsClientId =
           macOsClientId ??
           const String.fromEnvironment('GOOGLE_MACOS_CLIENT_ID'),
       _googleSignIn = googleSignIn ?? GoogleSignIn.instance;

  final SharedPreferences? _prefs;
  final String _envServerClientId;
  final String _envMacOsClientId;
  final GoogleSignIn _googleSignIn;

  bool _initialized = false;
  GoogleSignInAccount? _currentAccount;
  String? _cachedEmail;

  String? get _savedEmail => _prefs?.getString('hb.sync.accountEmail');
  String? get _savedDisplayName => _prefs?.getString('hb.sync.accountName');

  @override
  bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    if (!isSupported) {
      throw const GoogleDriveConfigException(
        'Google Drive sync is supported on Android and macOS.',
      );
    }

    String? clientId;
    if (defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      final envId = _envMacOsClientId.trim();
      if (envId.isNotEmpty) {
        clientId = envId;
      } else if (defaultTargetPlatform == TargetPlatform.macOS) {
        clientId = await MacOsShellBridge.getGoogleClientId();
      }
      if (clientId == null || clientId.isEmpty) {
        throw const GoogleDriveConfigException(
          'Google OAuth Client ID is not configured for macOS. '
          'See docs/GOOGLE_DRIVE_SYNC_SETUP.md to add your local client ID.',
        );
      }
    }

    final serverId = _envServerClientId.trim();
    await _googleSignIn.initialize(
      clientId: clientId,
      serverClientId: serverId.isNotEmpty ? serverId : null,
    );
    _initialized = true;
  }

  GoogleDriveAccount _toDomainAccount(GoogleSignInAccount account) {
    return GoogleDriveAccount(
      email: account.email,
      displayName: account.displayName,
      photoUrl: account.photoUrl,
    );
  }

  @override
  Future<GoogleDriveAccount?> attemptLightweightRestore() async {
    if (!isSupported) return null;
    if (defaultTargetPlatform == TargetPlatform.android) {
      final email = _cachedEmail ?? _savedEmail;
      if (email == null || email.isEmpty) return null;
      try {
        await _ensureInitialized();
        await GoogleSignInPlatform.instance.clientAuthorizationTokensForScopes(
          ClientAuthorizationTokensForScopesParameters(
            request: AuthorizationRequestDetails(
              scopes: const [kGoogleDriveAppDataScope],
              userId: _currentAccount?.id,
              email: email,
              promptIfUnauthorized: false,
            ),
          ),
        );
      } catch (_) {
        // Keep the saved session even if offline on launch.
      }
      return GoogleDriveAccount(email: email, displayName: _savedDisplayName);
    }

    try {
      await _ensureInitialized();
      final attempt = _googleSignIn.attemptLightweightAuthentication();
      if (attempt == null) return null;
      final account = await attempt;
      _currentAccount = account;
      _cachedEmail = account?.email;
      return account != null ? _toDomainAccount(account) : null;
    } on GoogleDriveConfigException {
      return null;
    } on GoogleSignInException {
      return null;
    }
  }

  @override
  Future<GoogleDriveAccount?> signIn() async {
    await _ensureInitialized();
    try {
      final account = await _googleSignIn.authenticate(
        scopeHint: const [kGoogleDriveAppDataScope],
      );
      _currentAccount = account;
      _cachedEmail = account.email;
      // Ensure Drive AppData scope is granted immediately during connect.
      final authz =
          await account.authorizationClient.authorizationForScopes(
            const [kGoogleDriveAppDataScope],
          ) ??
          await account.authorizationClient.authorizeScopes(
            const [kGoogleDriveAppDataScope],
          );
      if (authz.accessToken.isEmpty) {
        return null;
      }
      return _toDomainAccount(account);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        return null;
      }
      if (e.code == GoogleSignInExceptionCode.clientConfigurationError ||
          e.code == GoogleSignInExceptionCode.providerConfigurationError) {
        throw GoogleDriveConfigException(
          e.description ??
              'Google Sign-In is not configured for this build. '
                  'See docs/GOOGLE_DRIVE_SYNC_SETUP.md.',
        );
      }
      rethrow;
    }
  }

  @override
  Future<void> signOut() async {
    _currentAccount = null;
    _cachedEmail = null;
    if (!_initialized) return;
    try {
      await _googleSignIn.signOut();
    } catch (_) {
      // Best-effort sign-out.
    }
  }

  @override
  Future<String?> getAccessToken({bool interactive = false}) async {
    if (!isSupported) return null;
    await _ensureInitialized();

    if (defaultTargetPlatform == TargetPlatform.android) {
      final email = _currentAccount?.email ?? _cachedEmail ?? _savedEmail;
      if (email != null && email.isNotEmpty) {
        final tokens = await GoogleSignInPlatform.instance
            .clientAuthorizationTokensForScopes(
              ClientAuthorizationTokensForScopesParameters(
                request: AuthorizationRequestDetails(
                  scopes: const [kGoogleDriveAppDataScope],
                  email: email,
                  userId: _currentAccount?.id,
                  promptIfUnauthorized: interactive,
                ),
              ),
            );
        final token = tokens?.accessToken;
        if (token != null && token.isNotEmpty) {
          return token;
        }
      }
      if (interactive) {
        final account = await signIn();
        if (account != null) {
          final client =
              _currentAccount?.authorizationClient ??
              _googleSignIn.authorizationClient;
          final authz =
              await client.authorizationForScopes(
                const [kGoogleDriveAppDataScope],
              ) ??
              await client.authorizeScopes(const [kGoogleDriveAppDataScope]);
          if (authz.accessToken.isNotEmpty) {
            return authz.accessToken;
          }
        }
      }
      return null;
    }

    final client =
        _currentAccount?.authorizationClient ?? _googleSignIn.authorizationClient;
    var authz = await client.authorizationForScopes(
      const [kGoogleDriveAppDataScope],
    );
    if (authz == null && interactive) {
      authz = await client.authorizeScopes(const [kGoogleDriveAppDataScope]);
    }
    final token = authz?.accessToken;
    return (token != null && token.isNotEmpty) ? token : null;
  }

  @override
  Future<void> clearAccessToken(String accessToken) async {
    if (!_initialized || accessToken.isEmpty) return;
    try {
      final client =
          _currentAccount?.authorizationClient ??
          _googleSignIn.authorizationClient;
      await client.clearAuthorizationToken(accessToken: accessToken);
    } catch (_) {
      // Best-effort cache invalidation.
    }
  }
}

typedef MacOsOAuthAuthenticator =
    Future<String?> Function({
      required String authUrl,
      required String callbackScheme,
    });

/// Native macOS OAuth 2.0 + PKCE client backed by `ASWebAuthenticationSession`
/// and `SharedPreferences`. Works cleanly under ad-hoc code signing without
/// Apple Developer Keychain Sharing entitlements.
class MacOsOAuthDriveAuthService implements GoogleDriveAuthService {
  MacOsOAuthDriveAuthService({
    required this._prefs,
    String? macOsClientId,
    http.Client? client,
    MacOsOAuthAuthenticator? authenticator,
    DateTime Function()? nowProvider,
  }) : _envMacOsClientId =
           macOsClientId ??
           const String.fromEnvironment('GOOGLE_MACOS_CLIENT_ID'),
       _client = client ?? http.Client(),
       _authenticator = authenticator ?? MacOsOAuthBridge.authenticate,
       _nowProvider = nowProvider ?? DateTime.now;

  static const String _kAccessToken = 'hb.oauth.macos.accessToken';
  static const String _kRefreshToken = 'hb.oauth.macos.refreshToken';
  static const String _kExpiresAtMs = 'hb.oauth.macos.expiresAtMs';
  static const String _kEmail = 'hb.oauth.macos.email';
  static const String _kDisplayName = 'hb.oauth.macos.displayName';
  static const String _kPhotoUrl = 'hb.oauth.macos.photoUrl';

  final SharedPreferences _prefs;
  final String _envMacOsClientId;
  final http.Client _client;
  final MacOsOAuthAuthenticator _authenticator;
  final DateTime Function() _nowProvider;

  @override
  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

  Future<String> _resolveClientId() async {
    final envId = _envMacOsClientId.trim();
    if (envId.isNotEmpty) return envId;
    final plistId = await MacOsShellBridge.getGoogleClientId();
    if (plistId != null && plistId.isNotEmpty) return plistId;
    throw const GoogleDriveConfigException(
      'Google OAuth Client ID is not configured for macOS. '
      'See docs/GOOGLE_DRIVE_SYNC_SETUP.md to add your local client ID.',
    );
  }

  static String reversedSchemeFromClientId(String clientId) {
    const suffix = '.apps.googleusercontent.com';
    final prefix = clientId.endsWith(suffix)
        ? clientId.substring(0, clientId.length - suffix.length)
        : clientId;
    return 'com.googleusercontent.apps.$prefix';
  }

  static String _randomUrlSafeString(int length) {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final rng = Random.secure();
    return List.generate(
      length,
      (_) => chars[rng.nextInt(chars.length)],
    ).join();
  }

  static String _codeChallengeS256(String verifier) {
    final digest = sha256.convert(utf8.encode(verifier));
    return base64UrlEncode(digest.bytes).replaceAll('=', '');
  }

  @override
  Future<GoogleDriveAccount?> attemptLightweightRestore() async {
    final email = _prefs.getString(_kEmail);
    final refreshToken = _prefs.getString(_kRefreshToken);
    final accessToken = _prefs.getString(_kAccessToken);
    final expiresAtMs = _prefs.getInt(_kExpiresAtMs) ?? 0;
    final hasValidAccess =
        accessToken != null &&
        accessToken.isNotEmpty &&
        expiresAtMs > _nowProvider().toUtc().millisecondsSinceEpoch;
    final hasRefresh = refreshToken != null && refreshToken.isNotEmpty;
    if (email == null || email.isEmpty || (!hasValidAccess && !hasRefresh)) {
      return null;
    }
    return GoogleDriveAccount(
      email: email,
      displayName: _prefs.getString(_kDisplayName),
      photoUrl: _prefs.getString(_kPhotoUrl),
    );
  }

  @override
  Future<GoogleDriveAccount?> signIn() async {
    final clientId = await _resolveClientId();
    final callbackScheme = reversedSchemeFromClientId(clientId);
    final redirectUri = '$callbackScheme:/oauthredirect';
    final codeVerifier = _randomUrlSafeString(64);
    final codeChallenge = _codeChallengeS256(codeVerifier);
    final state = _randomUrlSafeString(24);

    final authUri = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
      'client_id': clientId,
      'redirect_uri': redirectUri,
      'response_type': 'code',
      'scope': 'openid email profile $kGoogleDriveAppDataScope',
      'code_challenge': codeChallenge,
      'code_challenge_method': 'S256',
      'state': state,
      'access_type': 'offline',
      'prompt': 'consent select_account',
    });

    final callbackUrlString = await _authenticator(
      authUrl: authUri.toString(),
      callbackScheme: callbackScheme,
    );
    if (callbackUrlString == null || callbackUrlString.isEmpty) {
      return null;
    }

    final callbackUri = Uri.parse(callbackUrlString);
    final returnedError = callbackUri.queryParameters['error'];
    if (returnedError != null) {
      if (returnedError == 'access_denied') {
        return null;
      }
      throw Exception('Google OAuth error: $returnedError');
    }

    final returnedState = callbackUri.queryParameters['state'];
    if (returnedState != state) {
      throw Exception('OAuth state mismatch.');
    }

    final code = callbackUri.queryParameters['code'];
    if (code == null || code.isEmpty) {
      throw Exception('Missing authorization code in Google OAuth response.');
    }

    final tokenRes = await _client
        .post(
          Uri.https('oauth2.googleapis.com', '/token'),
          headers: const {
            'Content-Type': 'application/x-www-form-urlencoded',
          },
          body: {
            'client_id': clientId,
            'code': code,
            'code_verifier': codeVerifier,
            'redirect_uri': redirectUri,
            'grant_type': 'authorization_code',
          },
        )
        .timeout(const Duration(seconds: 25));

    if (tokenRes.statusCode < 200 || tokenRes.statusCode >= 300) {
      throw Exception('Token exchange failed (HTTP ${tokenRes.statusCode}).');
    }

    final tokenJson = jsonDecode(tokenRes.body) as Map<String, dynamic>;
    final accessToken = tokenJson['access_token'] as String? ?? '';
    final refreshToken = tokenJson['refresh_token'] as String?;
    final expiresIn = (tokenJson['expires_in'] as num?)?.toInt() ?? 3600;
    final idToken = tokenJson['id_token'] as String?;

    if (accessToken.isEmpty) {
      throw Exception('Google returned an empty access token.');
    }

    var account = _decodeIdTokenAccount(idToken);
    if (account == null || account.email.isEmpty) {
      account = await _fetchUserInfo(accessToken);
    }
    if (account == null || account.email.isEmpty) {
      throw Exception('Could not determine Google account email.');
    }

    final expiresAtMs =
        _nowProvider().toUtc().millisecondsSinceEpoch + (expiresIn * 1000);
    await Future.wait([
      _prefs.setString(_kAccessToken, accessToken),
      _prefs.setInt(_kExpiresAtMs, expiresAtMs),
      if (refreshToken != null && refreshToken.isNotEmpty)
        _prefs.setString(_kRefreshToken, refreshToken),
      _prefs.setString(_kEmail, account.email),
      if (account.displayName != null && account.displayName!.isNotEmpty)
        _prefs.setString(_kDisplayName, account.displayName!)
      else
        _prefs.remove(_kDisplayName),
      if (account.photoUrl != null && account.photoUrl!.isNotEmpty)
        _prefs.setString(_kPhotoUrl, account.photoUrl!)
      else
        _prefs.remove(_kPhotoUrl),
    ]);

    return account;
  }

  GoogleDriveAccount? _decodeIdTokenAccount(String? idToken) {
    if (idToken == null || idToken.isEmpty) return null;
    final parts = idToken.split('.');
    if (parts.length < 2) return null;
    try {
      final decodedBytes = base64Url.decode(base64Url.normalize(parts[1]));
      final payload =
          jsonDecode(utf8.decode(decodedBytes)) as Map<String, dynamic>;
      final email = payload['email'] as String?;
      if (email == null || email.isEmpty) return null;
      return GoogleDriveAccount(
        email: email,
        displayName: payload['name'] as String?,
        photoUrl: payload['picture'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  Future<GoogleDriveAccount?> _fetchUserInfo(String accessToken) async {
    try {
      final res = await _client
          .get(
            Uri.https('www.googleapis.com', '/oauth2/v3/userinfo'),
            headers: {'Authorization': 'Bearer $accessToken'},
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode < 200 || res.statusCode >= 300) return null;
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      final email = json['email'] as String?;
      if (email == null || email.isEmpty) return null;
      return GoogleDriveAccount(
        email: email,
        displayName: json['name'] as String?,
        photoUrl: json['picture'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> getAccessToken({bool interactive = false}) async {
    final accessToken = _prefs.getString(_kAccessToken);
    final expiresAtMs = _prefs.getInt(_kExpiresAtMs) ?? 0;
    final nowMs = _nowProvider().toUtc().millisecondsSinceEpoch;

    if (accessToken != null &&
        accessToken.isNotEmpty &&
        expiresAtMs > nowMs + 60000) {
      return accessToken;
    }

    final refreshToken = _prefs.getString(_kRefreshToken);
    if (refreshToken != null && refreshToken.isNotEmpty) {
      final clientId = await _resolveClientId();
      final res = await _client
          .post(
            Uri.https('oauth2.googleapis.com', '/token'),
            headers: const {
              'Content-Type': 'application/x-www-form-urlencoded',
            },
            body: {
              'client_id': clientId,
              'refresh_token': refreshToken,
              'grant_type': 'refresh_token',
            },
          )
          .timeout(const Duration(seconds: 25));

      if (res.statusCode >= 200 && res.statusCode < 300) {
        final json = jsonDecode(res.body) as Map<String, dynamic>;
        final nextAccess = json['access_token'] as String? ?? '';
        final nextRefresh = json['refresh_token'] as String?;
        final expiresIn = (json['expires_in'] as num?)?.toInt() ?? 3600;
        if (nextAccess.isNotEmpty) {
          await Future.wait([
            _prefs.setString(_kAccessToken, nextAccess),
            _prefs.setInt(_kExpiresAtMs, nowMs + (expiresIn * 1000)),
            if (nextRefresh != null && nextRefresh.isNotEmpty)
              _prefs.setString(_kRefreshToken, nextRefresh),
          ]);
          return nextAccess;
        }
      } else if (res.statusCode == 400 || res.statusCode == 401) {
        await Future.wait([
          _prefs.remove(_kAccessToken),
          _prefs.remove(_kExpiresAtMs),
          _prefs.remove(_kRefreshToken),
        ]);
      }
    }

    if (interactive) {
      final acc = await signIn();
      if (acc != null) {
        return _prefs.getString(_kAccessToken);
      }
    }
    return null;
  }

  @override
  Future<void> clearAccessToken(String accessToken) async {
    await Future.wait([
      _prefs.remove(_kAccessToken),
      _prefs.remove(_kExpiresAtMs),
    ]);
  }

  @override
  Future<void> signOut() async {
    final token = _prefs.getString(_kRefreshToken) ??
        _prefs.getString(_kAccessToken);
    if (token != null && token.isNotEmpty) {
      try {
        await _client
            .post(
              Uri.https('oauth2.googleapis.com', '/revoke'),
              headers: const {
                'Content-Type': 'application/x-www-form-urlencoded',
              },
              body: {'token': token},
            )
            .timeout(const Duration(seconds: 5));
      } catch (_) {
        // Best-effort token revocation.
      }
    }
    await Future.wait([
      _prefs.remove(_kAccessToken),
      _prefs.remove(_kRefreshToken),
      _prefs.remove(_kExpiresAtMs),
      _prefs.remove(_kEmail),
      _prefs.remove(_kDisplayName),
      _prefs.remove(_kPhotoUrl),
    ]);
  }
}
