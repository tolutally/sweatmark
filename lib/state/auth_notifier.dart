import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../services/firebase_service.dart';

class AuthNotifier extends ChangeNotifier {
  final FirebaseService _firebaseService;
  User? _user;
  bool _isLoading = false;
  late final StreamSubscription<User?> _authSubscription;

  AuthNotifier(this._firebaseService) {
    // Listen to auth state changes
    _user = _firebaseService.currentUser;
    _authSubscription = _firebaseService.authStateChanges.listen((user) {
      _user = user;
      notifyListeners();
    });
  }

  User? get user => _user;
  bool get isAuthenticated => _user != null && !(_user?.isAnonymous ?? true);
  bool get isLoading => _isLoading;

  /// Check if user has a verified email (for extra security if needed)
  bool get hasVerifiedEmail => _user?.emailVerified ?? false;

  // Anonymous sign-in is DISABLED - all users must authenticate properly

  /// Sign up with email and password
  Future<bool> signUpWithEmail(String email, String password) async {
    _isLoading = true;
    notifyListeners();

    final credential = await _firebaseService.signUpWithEmail(email, password);

    _isLoading = false;
    notifyListeners();

    return credential != null;
  }

  /// Sign in with email and password
  Future<bool> signInWithEmail(String email, String password) async {
    _isLoading = true;
    notifyListeners();

    final credential = await _firebaseService.signInWithEmail(email, password);

    _isLoading = false;
    notifyListeners();

    return credential != null;
  }

  /// Sign out
  Future<void> signOut() async {
    await _firebaseService.signOut();
  }

  /// Changes the name shown on the profile, share cards and the wrap.
  Future<void> updateName(String name) async {
    final user = _user;
    if (user == null) throw StateError('Not signed in');
    await user.updateDisplayName(name.trim());
    await user.reload();
    _user = _firebaseService.currentUser ?? user;
    notifyListeners();
  }

  bool _photoSaving = false;

  /// True while a new profile photo is uploading.
  bool get photoSaving => _photoSaving;

  /// Uploads [image] as the profile photo, shown in Settings, the profile
  /// and on Home. The previous photo is deleted once the new one is saved.
  Future<void> updatePhoto(File image) async {
    final user = _user;
    if (user == null) throw StateError('Not signed in');
    _photoSaving = true;
    notifyListeners();
    try {
      final old = user.photoURL;
      final url = await _firebaseService.uploadProfileImage(user.uid, image);
      if (url == null) throw StateError('Upload failed');
      await user.updatePhotoURL(url);
      await user.reload();
      _user = _firebaseService.currentUser ?? user;
      if (old != null && old != url && _isOurs(old)) {
        await _firebaseService.deleteProfileImage(old);
      }
    } finally {
      _photoSaving = false;
      notifyListeners();
    }
  }

  /// Removes the profile photo; initials show instead.
  Future<void> removePhoto() async {
    final user = _user;
    if (user == null) throw StateError('Not signed in');
    final old = user.photoURL;
    await user.updatePhotoURL(null);
    await user.reload();
    _user = _firebaseService.currentUser ?? user;
    notifyListeners();
    if (old != null && _isOurs(old)) {
      await _firebaseService.deleteProfileImage(old);
    }
  }

  // Only photos we stored; a Google or Apple photo isn't ours to delete.
  static bool _isOurs(String url) => url.contains('firebasestorage');

  /// Permanently deletes the account and its data on the server, then signs
  /// out. Throws [AccountDeletionException] with a message safe to show.
  Future<void> deleteAccount() async {
    try {
      await FirebaseFunctions.instanceFor(region: 'us-east1')
          .httpsCallable('deleteAccount',
              options:
                  HttpsCallableOptions(timeout: const Duration(minutes: 2)))
          .call<dynamic>();
    } on FirebaseFunctionsException catch (error) {
      throw AccountDeletionException(error.code == 'failed-precondition'
          ? 'For your security, sign out and sign back in, then delete your account.'
          : 'Could not delete your account. Please try again.');
    } catch (_) {
      throw const AccountDeletionException(
          'Could not delete your account. Please try again.');
    }
    await _firebaseService.signOut();
  }

  // linkEmailPassword removed - no anonymous accounts to link

  /// Send password reset email
  Future<bool> sendPasswordResetEmail(String email) async {
    _isLoading = true;
    notifyListeners();

    final success = await _firebaseService.sendPasswordResetEmail(email);

    _isLoading = false;
    notifyListeners();

    return success;
  }

  /// Sign in with Google. Null means the person closed Google's sheet.
  Future<bool?> signInWithGoogle() async {
    _isLoading = true;
    notifyListeners();

    try {
      return await _firebaseService.signInWithGoogle() != null;
    } on SignInCancelled {
      return null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Sign in with Apple. Null means the person closed Apple's sheet.
  Future<bool?> signInWithApple() async {
    _isLoading = true;
    notifyListeners();
    try {
      return await _firebaseService.signInWithApple() != null;
    } on SignInWithAppleAuthorizationException {
      return null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _authSubscription.cancel();
    super.dispose();
  }
}

/// Account deletion failed; [message] is safe to show.
class AccountDeletionException implements Exception {
  final String message;
  const AccountDeletionException(this.message);
  @override
  String toString() => message;
}
