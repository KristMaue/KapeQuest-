import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/providers.dart';
import '../../shared/models/review.dart';
import '../authentication/application/auth_providers.dart';

/// Café reviews. Reads go straight to Firestore (rules hide hidden reviews
/// from everyone but the author and admins); every change goes through a
/// Cloud Function, which checks the check-in and keeps the rating in step.
class ReviewService {
  ReviewService(this._functions);
  final FirebaseFunctions _functions;

  /// Creates or updates the caller's review. Returns true when it was new.
  Future<bool> submit({required String cafeId, required int rating, required String text}) async {
    final r = await _functions
        .httpsCallable('submitReview')
        .call<Map<String, dynamic>>({'cafeId': cafeId, 'rating': rating, 'text': text.trim()});
    return r.data['created'] == true;
  }

  Future<void> delete(String reviewId) => _functions.httpsCallable('deleteReview').call<void>({'reviewId': reviewId});

  Future<void> report(String reviewId, String reason) =>
      _functions.httpsCallable('reportReview').call<void>({'reviewId': reviewId, 'reason': reason});

  /// Admin: hide, or restore and dismiss the reports.
  Future<void> moderate(String reviewId, {required bool hide}) =>
      _functions.httpsCallable('moderateReview').call<void>({'reviewId': reviewId, 'action': hide ? 'hide' : 'restore'});
}

final reviewServiceProvider = Provider<ReviewService>((ref) => ReviewService(ref.watch(functionsProvider)));

/// Visible reviews of a café, most recently updated first.
final cafeReviewsProvider = StreamProvider.autoDispose.family<List<Review>, String>((ref, cafeId) => ref
    .watch(firestoreProvider)
    .collection('reviews')
    .where('cafeId', isEqualTo: cafeId)
    .where('hidden', isEqualTo: false)
    .orderBy('updatedAt', descending: true)
    .limit(50)
    .snapshots()
    .map((s) => s.docs.map(Review.fromDoc).toList()));

/// The signed-in user's own review of a café (also when hidden), or null.
final myReviewProvider = StreamProvider.autoDispose.family<Review?, String>((ref, cafeId) {
  final uid = ref.watch(authStateProvider).value?.uid;
  if (uid == null) return Stream.value(null);
  return ref
      .watch(firestoreProvider)
      .collection('reviews')
      .doc(Review.docId(cafeId, uid))
      .snapshots()
      .map((s) => s.exists ? Review.fromDoc(s) : null);
});

/// Admin: reported reviews waiting for a decision, most-reported first.
final flaggedReviewsProvider = StreamProvider.autoDispose<List<Review>>((ref) => ref
    .watch(firestoreProvider)
    .collection('reviews')
    .where('needsReview', isEqualTo: true)
    .orderBy('reportCount', descending: true)
    .limit(100)
    .snapshots()
    .map((s) => s.docs.map(Review.fromDoc).toList()));

/// Admin: hidden reviews, for restoring.
final hiddenReviewsProvider = StreamProvider.autoDispose<List<Review>>((ref) => ref
    .watch(firestoreProvider)
    .collection('reviews')
    .where('hidden', isEqualTo: true)
    .limit(100)
    .snapshots()
    .map((s) => s.docs.map(Review.fromDoc).toList()));

/// Report reasons offered for a review.
const reviewReportReasons = [
  'Offensive or hateful',
  'Not about this café',
  'Spam or advertising',
  'Shares personal information',
  'Something else',
];

/// Admin: report reasons filed against one review, newest first.
final reviewReportReasonsProvider = FutureProvider.autoDispose.family<List<String>, String>((ref, reviewId) async {
  final s = await ref
      .watch(firestoreProvider)
      .collection('reports')
      .where('reviewId', isEqualTo: reviewId)
      .orderBy('createdAt', descending: true)
      .get();
  return [for (final d in s.docs) d.data()['reason'] as String? ?? ''];
});
