/// Firebase Auth session used by the Flutter client.
///
/// The client sends Firebase ID tokens to the MedAIx API. Structured app data
/// remains in the API and Neon PostgreSQL.
library;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

bool firebaseAuthReady = false;
AuthSession? _cachedSession;
Future<void>? _googleSignInInitialization;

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

/// Initializes Firebase before the router reads the persisted auth session.
Future<void> initializeFirebaseAuth() async {
  // Android's Google Services Gradle plugin loads this app's native Firebase
  // options from the ignored google-services.json file. Keeping the generated
  // client API key out of Dart source avoids duplicating it in Git history.
  await Firebase.initializeApp();
  firebaseAuthReady = true;
  final User? user = await FirebaseAuth.instance.authStateChanges().first;
  _cachedSession = await _sessionFrom(user);
}

Future<AuthSession?> _sessionFrom(
  User? user, {
  bool forceRefresh = false,
}) async {
  if (user == null || (user.email != null && !user.emailVerified)) return null;
  final String? token = await user.getIdToken(forceRefresh);
  if (token == null || token.isEmpty) return null;
  return AuthSession(userId: user.uid, accessToken: token, email: user.email);
}

/// A signed-in Firebase user, reduced to what the API client needs.
class AuthSession {
  const AuthSession({
    required this.userId,
    required this.accessToken,
    this.email,
  });

  final String userId;
  final String accessToken;
  final String? email;
}

/// Outcome of a sign-in or sign-up attempt. [message] is safe to show.
class AuthResult {
  const AuthResult({this.message, this.needsEmailVerification = false});

  final String? message;
  final bool needsEmailVerification;

  bool get ok => message == null;
}

/// Sign-in operations. Widget tests supply a fake so they never call Firebase.
abstract class AuthGateway {
  bool get isConfigured;

  AuthSession? get currentSession;

  Stream<AuthSession?> get authStateChanges;

  /// True when deleting the current Firebase account requires its password.
  bool get deletionUsesPassword;

  Future<AuthResult> signIn({required String email, required String password});

  Future<AuthResult> signUp({required String email, required String password});

  /// Refreshes Firebase's user record after the user follows the email link.
  Future<AuthResult> checkEmailVerification();

  /// Sends another Firebase email-verification link to the current user.
  Future<AuthResult> resendEmailVerification({required String email});

  Future<AuthResult> signInWithGoogle();

  /// Refreshes the current user's credentials before a sensitive deletion.
  Future<AuthResult> reauthenticateForDeletion({String? password});

  /// Deletes the signed-in Firebase identity after its API data was removed.
  Future<AuthResult> deleteCurrentAccount();

  Future<void> signOut();
}

class FirebaseAuthGateway implements AuthGateway {
  FirebaseAuth get _auth => FirebaseAuth.instance;

  @override
  bool get isConfigured => firebaseAuthReady;

  @override
  AuthSession? get currentSession => _cachedSession;

  @override
  bool get deletionUsesPassword =>
      _auth.currentUser?.providerData.any(
        (UserInfo provider) =>
            provider.providerId == EmailAuthProvider.PROVIDER_ID,
      ) ??
      false;

  @override
  Stream<AuthSession?> get authStateChanges {
    if (!isConfigured) return const Stream<AuthSession?>.empty();
    // API requests keep the current ID token in AuthController. A Firebase
    // user's ID token is renewed periodically, so listen to token changes as
    // well as sign-in/sign-out; userChanges() does not guarantee an event for
    // an automatic token refresh.
    return _auth.idTokenChanges().asyncMap((User? user) async {
      try {
        _cachedSession = await _sessionFrom(user);
      } on FirebaseAuthException {
        _cachedSession = null;
      }
      return _cachedSession;
    });
  }

  @override
  Future<AuthResult> signIn({
    required String email,
    required String password,
  }) async {
    if (!isConfigured) return const AuthResult(message: _missingConfigMessage);
    try {
      final UserCredential credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final User? user = credential.user;
      if (user == null) {
        return const AuthResult(message: 'Could not sign in. Try again.');
      }
      if (!user.emailVerified) {
        // Keep the Firebase user available so the verification screen can
        // refresh their status or explicitly resend a link. _sessionFrom
        // keeps unverified users out of the app/API session.
        _cachedSession = null;
        return const AuthResult(needsEmailVerification: true);
      }
      _cachedSession = await _sessionFrom(user);
      return const AuthResult();
    } on FirebaseAuthException catch (error) {
      return AuthResult(message: _messageFor(error));
    } on Object {
      return const AuthResult(
        message: 'Could not reach the sign-in service. Try again.',
      );
    }
  }

  @override
  Future<AuthResult> signUp({
    required String email,
    required String password,
  }) async {
    if (!isConfigured) return const AuthResult(message: _missingConfigMessage);
    try {
      final UserCredential credential = await _auth
          .createUserWithEmailAndPassword(
            email: email.trim(),
            password: password,
          );
      final User? user = credential.user;
      if (user == null) {
        return const AuthResult(message: 'Could not create the account.');
      }
      await user.sendEmailVerification();
      _cachedSession = null;
      return const AuthResult(needsEmailVerification: true);
    } on FirebaseAuthException catch (error) {
      return AuthResult(message: _messageFor(error, signingUp: true));
    } on Object {
      return const AuthResult(
        message:
            'Your account may have been created, but the verification email '
            'could not be sent. Try signing in to request another link.',
      );
    }
  }

  @override
  Future<AuthResult> checkEmailVerification() async {
    if (!isConfigured) return const AuthResult(message: _missingConfigMessage);
    try {
      final User? user = _auth.currentUser;
      if (user == null) {
        return const AuthResult(
          message: 'Sign in again after you verify your email.',
        );
      }
      await user.reload();
      final User? refreshed = _auth.currentUser;
      if (refreshed == null || !refreshed.emailVerified) {
        return const AuthResult(
          message: 'Open the verification link in your email, then try again.',
        );
      }
      await refreshed.getIdToken(true);
      _cachedSession = await _sessionFrom(refreshed);
      return const AuthResult();
    } on FirebaseAuthException catch (error) {
      return AuthResult(message: _messageFor(error));
    } on Object {
      return const AuthResult(
        message: 'Could not check email verification. Try again.',
      );
    }
  }

  @override
  Future<AuthResult> resendEmailVerification({required String email}) async {
    if (!isConfigured) return const AuthResult(message: _missingConfigMessage);
    try {
      final User? user = _auth.currentUser;
      if (user == null ||
          user.email?.toLowerCase() != email.trim().toLowerCase()) {
        return const AuthResult(
          message: 'Create your account again to request a verification link.',
        );
      }
      await user.sendEmailVerification();
      return const AuthResult(needsEmailVerification: true);
    } on FirebaseAuthException catch (error) {
      return AuthResult(message: _messageFor(error));
    } on Object {
      return const AuthResult(
        message: 'Could not send the verification email. Try again.',
      );
    }
  }

  @override
  Future<AuthResult> signInWithGoogle() async {
    if (!isConfigured) return const AuthResult(message: _missingConfigMessage);
    try {
      final GoogleAuthProvider provider = GoogleAuthProvider();
      if (kIsWeb) {
        await _auth.signInWithPopup(provider);
      } else if (GoogleSignIn.instance.supportsAuthenticate()) {
        await _auth.signInWithCredential(await _nativeGoogleCredential());
      } else {
        await _auth.signInWithProvider(provider);
      }
      _cachedSession = await _sessionFrom(
        _auth.currentUser,
        forceRefresh: true,
      );
      if (_cachedSession == null) {
        return const AuthResult(message: 'Google sign-in did not finish.');
      }
      return const AuthResult();
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        return const AuthResult();
      }
      return const AuthResult(
        message: 'Could not reach Google sign-in. Try again.',
      );
    } on FirebaseAuthException catch (error) {
      return AuthResult(message: _messageFor(error));
    } on Object {
      return const AuthResult(
        message: 'Could not reach Google sign-in. Try again.',
      );
    }
  }

  @override
  Future<AuthResult> reauthenticateForDeletion({String? password}) async {
    if (!isConfigured) return const AuthResult(message: _missingConfigMessage);
    try {
      final User? user = _auth.currentUser;
      if (user == null) {
        return const AuthResult(
          message: 'Sign in again before deleting your account.',
        );
      }
      final bool hasPassword = user.providerData.any(
        (UserInfo provider) =>
            provider.providerId == EmailAuthProvider.PROVIDER_ID,
      );
      if (hasPassword) {
        if (password == null || password.isEmpty || user.email == null) {
          return const AuthResult(message: 'Enter your password to continue.');
        }
        final AuthCredential credential = EmailAuthProvider.credential(
          email: user.email!,
          password: password,
        );
        await user.reauthenticateWithCredential(credential);
      } else if (user.providerData.any(
        (UserInfo provider) =>
            provider.providerId == GoogleAuthProvider.PROVIDER_ID,
      )) {
        if (kIsWeb) {
          await user.reauthenticateWithPopup(GoogleAuthProvider());
        } else if (GoogleSignIn.instance.supportsAuthenticate()) {
          await user.reauthenticateWithCredential(
            await _nativeGoogleCredential(),
          );
        } else {
          await user.reauthenticateWithProvider(GoogleAuthProvider());
        }
      } else {
        return const AuthResult(
          message:
              'This sign-in method cannot be reauthenticated in the app. Sign in again, then retry.',
        );
      }
      _cachedSession = await _sessionFrom(
        _auth.currentUser,
        forceRefresh: true,
      );
      return const AuthResult();
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        return const AuthResult(message: 'Sign-in was canceled.');
      }
      return const AuthResult(
        message: 'Could not verify your sign-in. Try again.',
      );
    } on FirebaseAuthException catch (error) {
      return AuthResult(message: _messageFor(error));
    } on Object {
      return const AuthResult(
        message: 'Could not verify your sign-in. Try again.',
      );
    }
  }

  @override
  Future<AuthResult> deleteCurrentAccount() async {
    if (!isConfigured) return const AuthResult(message: _missingConfigMessage);
    try {
      final User? user = _auth.currentUser;
      if (user == null) {
        return const AuthResult(message: 'Your sign-in has ended.');
      }
      await user.delete();
      _cachedSession = null;
      return const AuthResult();
    } on FirebaseAuthException catch (error) {
      return AuthResult(message: _messageFor(error));
    } on Object {
      return const AuthResult(
        message: 'Could not remove the Firebase sign-in. Try again.',
      );
    }
  }

  @override
  Future<void> signOut() async {
    if (!isConfigured) return;
    await _auth.signOut();
    if (_googleSignInInitialization != null &&
        GoogleSignIn.instance.supportsAuthenticate()) {
      try {
        await GoogleSignIn.instance.signOut();
      } on GoogleSignInException {
        // Firebase is already signed out; a stale Google SDK session must not
        // prevent the app from returning to its signed-out state.
      }
    }
    _cachedSession = null;
  }

  String _messageFor(FirebaseAuthException error, {bool signingUp = false}) {
    switch (error.code) {
      case 'invalid-email':
        return 'That email address was rejected. Check it and try again.';
      case 'email-already-in-use':
        return 'An account with that email already exists. Sign in instead.';
      case 'weak-password':
        return 'Use 10 or more characters with uppercase, lowercase, and a number.';
      case 'invalid-credential':
      case 'user-not-found':
      case 'wrong-password':
        return signingUp
            ? 'Could not create the account. Check the email and try again.'
            : 'That email or password is incorrect.';
      case 'too-many-requests':
        return 'Too many attempts. Wait a little, then try again.';
      case 'requires-recent-login':
        return 'Sign in again before deleting your account.';
      case 'network-request-failed':
        return 'Could not reach the sign-in service. Check your connection.';
      case 'user-disabled':
        return 'This account is disabled. Contact support for help.';
      case 'account-exists-with-different-credential':
        return 'This email uses another sign-in method. Try Google sign-in.';
      default:
        return signingUp
            ? 'Could not create the account. Check the details and try again.'
            : 'Could not sign in. Check your email and password, then try again.';
    }
  }
}

const String _missingConfigMessage =
    'Firebase sign-in is not configured yet. Run flutterfire configure for this app.';
