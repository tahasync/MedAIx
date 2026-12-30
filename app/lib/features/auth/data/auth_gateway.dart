/// Hybrid authentication: Neon Managed Better Auth for email/password and
/// Firebase Auth for Google Sign-In.
library;

import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/config/neon_auth_config.dart';

const String _neonAuthUrl = neonAuthBaseUrl;
const String _cookieKey = 'neon_auth_cookie';
const String _userIdKey = 'neon_auth_user_id';
const String _emailKey = 'neon_auth_email';
bool firebaseAuthReady = false;
AuthSession? _cachedSession;
Future<void>? _googleSignInInitialization;
final StreamController<AuthSession?> _authChanges =
    StreamController<AuthSession?>.broadcast();
final http.Client _http = http.Client();
final SharedPreferencesAsync _preferences = SharedPreferencesAsync();
Timer? _neonTokenTimer;

Future<AuthCredential> _nativeGoogleCredential() async {
  _googleSignInInitialization ??= GoogleSignIn.instance.initialize();
  await _googleSignInInitialization;
  final GoogleSignInAccount account = await GoogleSignIn.instance
      .authenticate();
  final String? idToken = account.authentication.idToken;
  if (idToken == null || idToken.isEmpty) {
    throw StateError('Google sign-in did not return an ID token.');
  }
  return GoogleAuthProvider.credential(idToken: idToken);
}

Future<void> initializeFirebaseAuth() async {
  try {
    await Firebase.initializeApp();
    firebaseAuthReady = true;
    final User? user = await FirebaseAuth.instance
        .authStateChanges()
        .first
        .timeout(
          const Duration(seconds: 5),
          onTimeout: () => FirebaseAuth.instance.currentUser,
        );
    _cachedSession = await _firebaseSession(user);
  } on Object {
    // Neon email/password remains available when the optional Firebase
    // Google provider is not configured in a local build.
    firebaseAuthReady = false;
  }
  if (_cachedSession == null && _neonAuthUrl.isNotEmpty) {
    _cachedSession = await FirebaseAuthGateway()._restoreNeonSession();
  }
}

Future<AuthSession?> _firebaseSession(
  User? user, {
  bool forceRefresh = false,
}) async {
  if (user == null) return null;
  final String? token = await user.getIdToken(forceRefresh);
  if (token == null || token.isEmpty) return null;
  return AuthSession(
    userId: user.uid,
    accessToken: token,
    email: user.email,
    provider: AuthProviderKind.firebase,
  );
}

enum AuthProviderKind { neon, firebase }

class AuthSession {
  const AuthSession({
    required this.userId,
    required this.accessToken,
    this.email,
    this.provider = AuthProviderKind.firebase,
  });
  final String userId;
  final String accessToken;
  final String? email;
  final AuthProviderKind provider;
}

class AuthResult {
  const AuthResult({this.message});
  final String? message;
  bool get ok => message == null;
}

abstract class AuthGateway {
  bool get isConfigured;
  AuthSession? get currentSession;
  Stream<AuthSession?> get authStateChanges;
  bool get deletionUsesPassword;
  Future<AuthResult> signIn({required String email, required String password});
  Future<AuthResult> signUp({
    required String email,
    required String password,
    String? name,
  });
  Future<AuthResult> signInWithGoogle();
  Future<AuthResult> reauthenticateForDeletion({String? password});
  Future<AuthResult> deleteCurrentAccount({String? password});
  Future<void> signOut();
}

class FirebaseAuthGateway implements AuthGateway {
  FirebaseAuth get _auth => FirebaseAuth.instance;
  bool get _neonConfigured => _neonAuthUrl.isNotEmpty;

  @override
  bool get isConfigured => _neonConfigured || firebaseAuthReady;
  @override
  AuthSession? get currentSession => _cachedSession;
  @override
  Stream<AuthSession?> get authStateChanges {
    if (firebaseAuthReady) {
      _auth.idTokenChanges().listen((User? user) async {
        try {
          final AuthSession? next = await _firebaseSession(user);
          // Firebase events should only replace a Firebase session. A Google
          // sign-out still clears the cached session below.
          if (_cachedSession?.provider == AuthProviderKind.firebase ||
              next != null) {
            _publish(next);
          }
        } on Object {
          if (_cachedSession?.provider == AuthProviderKind.firebase) {
            _publish(null);
          }
        }
      });
    }
    return _authChanges.stream;
  }

  @override
  bool get deletionUsesPassword =>
      _cachedSession?.provider == AuthProviderKind.neon;

  @override
  Future<AuthResult> signIn({
    required String email,
    required String password,
  }) => _neonEmailCall('sign-in/email', email: email, password: password);

  @override
  Future<AuthResult> signUp({
    required String email,
    required String password,
    String? name,
  }) => _neonEmailCall(
    'sign-up/email',
    email: email,
    password: password,
    name: name ?? email.trim().split('@').first,
  );

  Future<AuthResult> _neonEmailCall(
    String path, {
    required String email,
    required String password,
    String? name,
  }) async {
    if (!_neonConfigured) {
      return const AuthResult(
        message: 'Email sign-in is not configured on this build.',
      );
    }
    try {
      final Map<String, Object?> body = {
        'email': email.trim().toLowerCase(),
        'password': password,
      };
      if (name != null) body['name'] = name;
      final http.Response response = await _http.post(
        _endpoint(path),
        headers: _headers(),
        body: jsonEncode(body),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return AuthResult(message: _neonMessage(response));
      }
      final String? cookie = _sessionCookie(response) ?? await _savedCookie();
      if (cookie == null) {
        return const AuthResult(
          message: 'The sign-in service did not return a session. Try again.',
        );
      }
      final AuthSession? session = await _sessionFromCookie(
        cookie,
        response.headers['set-auth-jwt'],
      );
      if (session == null) {
        return const AuthResult(
          message: 'Could not restore your sign-in. Try again.',
        );
      }
      await _saveNeonSession(cookie, session);
      _publish(session);
      return const AuthResult();
    } on Object {
      return const AuthResult(
        message:
            'Could not reach the sign-in service. Check your connection and try again.',
      );
    }
  }

  Future<AuthSession?> _restoreNeonSession() async {
    final String? cookie = await _savedCookie();
    if (cookie == null) return null;
    try {
      final AuthSession? session = await _sessionFromCookie(cookie);
      if (session != null) await _saveNeonSession(cookie, session);
      return session;
    } on Object {
      return null;
    }
  }

  Future<AuthSession?> _sessionFromCookie(
    String cookie, [
    String? responseToken,
  ]) async {
    final http.Response response = await _http.get(
      _endpoint('get-session'),
      headers: {..._headers(), 'Cookie': cookie},
    );
    if (response.statusCode != 200 ||
        response.body.isEmpty ||
        response.body == 'null') {
      return null;
    }
    final Object? decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) return null;
    final Object? rawUser = decoded['user'];
    if (rawUser is! Map<String, dynamic>) return null;
    final String? id = rawUser['id'] as String?;
    final String? email = rawUser['email'] as String?;
    String? token = response.headers['set-auth-jwt'] ?? responseToken;
    if (token == null || token.isEmpty) {
      final http.Response tokenResponse = await _http.get(
        _endpoint('token'),
        headers: {..._headers(), 'Cookie': cookie},
      );
      token = tokenResponse.headers['set-auth-jwt'];
    }
    if (id == null || token == null || token.isEmpty) return null;
    return AuthSession(
      userId: id,
      accessToken: token,
      email: email,
      provider: AuthProviderKind.neon,
    );
  }

  Future<void> _saveNeonSession(String cookie, AuthSession session) async {
    await _preferences.setString(_cookieKey, cookie);
    await _preferences.setString(_userIdKey, session.userId);
    if (session.email != null) {
      await _preferences.setString(_emailKey, session.email!);
    }
  }

  Future<String?> _savedCookie() => _preferences.getString(_cookieKey);

  String? _sessionCookie(http.Response response) {
    final String? header = response.headers['set-cookie'];
    if (header == null) return null;
    // Auth cookies are the first name=value pair; attributes are not sent back.
    final List<String> cookies = header
        .split(',')
        .map((String part) => part.trim())
        .toList();
    for (final String item in cookies) {
      final String pair = item.split(';').first.trim();
      if (pair.startsWith('better-auth.session_token=') ||
          pair.startsWith('__Secure-better-auth.session_token=') ||
          pair.startsWith('__Secure-neon-auth.session_token=')) {
        return pair;
      }
    }
    return null;
  }

  @override
  Future<AuthResult> signInWithGoogle() async {
    if (!firebaseAuthReady) {
      return const AuthResult(
        message: 'Google sign-in is not configured on this build.',
      );
    }
    try {
      final GoogleAuthProvider provider = GoogleAuthProvider();
      if (kIsWeb) {
        await _auth.signInWithPopup(provider);
      } else if (GoogleSignIn.instance.supportsAuthenticate()) {
        await _auth.signInWithCredential(await _nativeGoogleCredential());
      } else {
        await _auth.signInWithProvider(provider);
      }
      final AuthSession? session = await _firebaseSession(
        _auth.currentUser,
        forceRefresh: true,
      );
      if (session == null) {
        return const AuthResult(message: 'Google sign-in did not finish.');
      }
      _publish(session);
      return const AuthResult();
    } on FirebaseAuthException catch (error) {
      if (kDebugMode) {
        debugPrint(
          'Google sign-in FirebaseAuthException: ${error.code}; ${error.message ?? 'no details'}',
        );
      }
      return AuthResult(message: _firebaseMessage(error));
    } on Object {
      return const AuthResult(
        message: 'Could not reach Google sign-in. Try again.',
      );
    }
  }

  @override
  Future<AuthResult> reauthenticateForDeletion({String? password}) async {
    final AuthSession? session = _cachedSession;
    if (session == null) {
      return const AuthResult(
        message: 'Sign in again before deleting your account.',
      );
    }
    if (session.provider == AuthProviderKind.neon) {
      if (password == null || password.isEmpty || session.email == null) {
        return const AuthResult(message: 'Enter your password to continue.');
      }
      final AuthResult result = await _neonEmailCall(
        'sign-in/email',
        email: session.email!,
        password: password,
      );
      return result;
    }
    try {
      final User? user = _auth.currentUser;
      if (user == null) {
        return const AuthResult(
          message: 'Sign in again before deleting your account.',
        );
      }
      if (kIsWeb) {
        await user.reauthenticateWithPopup(GoogleAuthProvider());
      } else {
        await user.reauthenticateWithCredential(
          await _nativeGoogleCredential(),
        );
      }
      _publish(await _firebaseSession(_auth.currentUser, forceRefresh: true));
      return const AuthResult();
    } on FirebaseAuthException catch (error) {
      return AuthResult(message: _firebaseMessage(error));
    } on Object {
      return const AuthResult(
        message: 'Could not verify your sign-in. Try again.',
      );
    }
  }

  @override
  Future<AuthResult> deleteCurrentAccount({String? password}) async {
    final AuthSession? session = _cachedSession;
    if (session == null) {
      return const AuthResult(message: 'Your sign-in has ended.');
    }
    if (session.provider == AuthProviderKind.neon) {
      // DELETE /account removes the Neon Auth identity in the same verified
      // transaction as MedAIx data. Only clear local session state here.
      await _clearNeonSession();
      _publish(null);
      return const AuthResult();
    }
    try {
      await _auth.currentUser?.delete();
      _publish(null);
      return const AuthResult();
    } on FirebaseAuthException catch (error) {
      return AuthResult(message: _firebaseMessage(error));
    } on Object {
      return const AuthResult(
        message: 'Could not remove the Google sign-in. Try again.',
      );
    }
  }

  @override
  Future<void> signOut() async {
    if (firebaseAuthReady) {
      await _auth.signOut();
      if (_googleSignInInitialization != null &&
          GoogleSignIn.instance.supportsAuthenticate()) {
        try {
          await GoogleSignIn.instance.signOut();
        } on GoogleSignInException {
          /* Firebase already signed out. */
        }
      }
    }
    if (_neonConfigured) {
      final String? cookie = await _savedCookie();
      if (cookie != null) {
        try {
          await _http.post(
            _endpoint('sign-out'),
            headers: {..._headers(), 'Cookie': cookie},
          );
        } on Object {
          /* clear local session regardless */
        }
      }
      await _clearNeonSession();
    }
    _publish(null);
  }

  Future<void> _clearNeonSession() async {
    await _preferences.remove(_cookieKey);
    await _preferences.remove(_userIdKey);
    await _preferences.remove(_emailKey);
  }

  void _publish(AuthSession? session) {
    _cachedSession = session;
    _authChanges.add(session);
    _neonTokenTimer?.cancel();
    if (session?.provider == AuthProviderKind.neon) {
      _neonTokenTimer = Timer.periodic(
        const Duration(minutes: 10),
        (_) => unawaited(_refreshNeonToken()),
      );
    }
  }

  Future<void> _refreshNeonToken() async {
    final AuthSession? current = _cachedSession;
    final String? cookie = await _savedCookie();
    if (current?.provider != AuthProviderKind.neon || cookie == null) return;
    try {
      final http.Response response = await _http.get(
        _endpoint('token'),
        headers: {..._headers(), 'Cookie': cookie},
      );
      final String? token = response.headers['set-auth-jwt'];
      if (response.statusCode == 200 &&
          token != null &&
          token.isNotEmpty &&
          current != null) {
        _publish(
          AuthSession(
            userId: current.userId,
            accessToken: token,
            email: current.email,
            provider: AuthProviderKind.neon,
          ),
        );
      }
    } on Object {
      /* the next authenticated request can retry after connectivity returns */
    }
  }

  Uri _endpoint(String path) => Uri.parse('$_neonAuthUrl/$path');
  Map<String, String> _headers() => const {
    'Content-Type': 'application/json',
    'Origin': 'http://localhost',
  };
  String _neonMessage(http.Response response) {
    try {
      final Object? value =
          (jsonDecode(response.body) as Map<String, dynamic>)['message'];
      if (value is String && value.isNotEmpty) {
        if (value.toLowerCase().contains('already')) {
          return 'An account with that email already exists. Sign in instead.';
        }
        if (value.toLowerCase().contains('password')) {
          return 'That email or password is incorrect.';
        }
      }
    } on Object {
      /* use safe fallback below */
    }
    return response.statusCode == 401
        ? 'That email or password is incorrect.'
        : 'Could not complete sign-in. Check your details and try again.';
  }

  String _firebaseMessage(FirebaseAuthException error) => switch (error.code) {
    'requires-recent-login' => 'Sign in again before deleting your account.',
    'network-request-failed' =>
      'Could not reach the sign-in service. Check your connection.',
    _ => kDebugMode
        ? 'Could not complete Google sign-in (${error.code}): ${error.message ?? 'no details'}'
        : 'Could not complete Google sign-in. Try again.',
  };
}
