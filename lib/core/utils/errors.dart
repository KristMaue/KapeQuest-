import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';

/// Turns any error into a sentence a user can act on. Cloud Functions already
/// return plain-language messages (e.g. "Move closer to the café"), so those
/// pass through unchanged.
String friendlyError(Object error) {
  if (error is FirebaseFunctionsException) {
    return switch (error.code) {
      'unavailable' || 'deadline-exceeded' => 'Couldn’t reach KapeQuest. Check your connection and try again.',
      'unauthenticated' => 'Your session expired. Please sign in again.',
      'internal' => 'Something went wrong on our side. Please try again.',
      'not-found' when (error.message ?? '').toLowerCase() == 'not found' =>
        'This feature isn’t deployed on the server yet (Cloud Functions missing).',
      _ => error.message ?? 'Something went wrong. Please try again.',
    };
  }
  if (error is FirebaseException) {
    return switch (error.code) {
      'permission-denied' || 'unauthorized' => 'You don’t have access to that.',
      'unavailable' => 'You seem to be offline. Showing saved data where possible.',
      'failed-precondition' when (error.message ?? '').contains('index') =>
        'A database index is still building. Try again in a few minutes.',
      'object-not-found' => 'That file no longer exists.',
      'canceled' => 'Cancelled.',
      _ => error.message ?? 'Something went wrong. Please try again.',
    };
  }
  if (error is AppException) return error.message;
  return 'Something went wrong. Please try again.';
}

/// An error raised by the app itself, already worded for the user.
class AppException implements Exception {
  const AppException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// True when a storage error means the photo is private, hidden or deleted.
bool isAccessDenied(Object e) =>
    e is FirebaseException && (e.code == 'unauthorized' || e.code == 'permission-denied' || e.code == 'object-not-found');

