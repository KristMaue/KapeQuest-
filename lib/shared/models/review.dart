import 'package:cloud_firestore/cloud_firestore.dart';

/// `reviews/{cafeId}_{uid}`: one explorer's star rating and optional text for
/// a café they checked in at. Written only by the submitReview function.
class Review {
  const Review({
    required this.id,
    required this.cafeId,
    required this.uid,
    required this.rating,
    this.cafeName = '',
    this.text = '',
    this.authorName = 'Explorer',
    this.authorAvatarUrl,
    this.hidden = false,
    this.needsReview = false,
    this.reportCount = 0,
    this.edited = false,
    this.createdAt,
    this.updatedAt,
  });

  /// Longest review text; the server enforces the same limit.
  static const maxChars = 500;

  static String docId(String cafeId, String uid) => '${cafeId}_$uid';

  final String id;
  final String cafeId;
  final String uid;

  /// Whole stars, 1 to 5.
  final int rating;
  final String cafeName;
  final String text;
  final String authorName;
  final String? authorAvatarUrl;
  final bool hidden;
  final bool needsReview;
  final int reportCount;
  final bool edited;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory Review.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) => Review.fromMap(doc.id, doc.data() ?? const {});

  factory Review.fromMap(String id, Map<String, dynamic> d) {
    final name = (d['authorName'] as String?)?.trim() ?? '';
    return Review(
      id: id,
      cafeId: d['cafeId'] as String? ?? '',
      uid: d['uid'] as String? ?? '',
      rating: ((d['rating'] as num?)?.toInt() ?? 0).clamp(1, 5),
      cafeName: d['cafeName'] as String? ?? '',
      text: (d['text'] as String? ?? '').trim(),
      authorName: name.isEmpty ? 'Explorer' : name,
      authorAvatarUrl: d['authorAvatarUrl'] as String?,
      hidden: d['hidden'] == true,
      needsReview: d['needsReview'] == true,
      reportCount: (d['reportCount'] as num?)?.toInt() ?? 0,
      edited: d['edited'] == true,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (d['updatedAt'] as Timestamp?)?.toDate(),
    );
  }
}

/// `cafes/{id}.rating`: average stars and number of visible reviews, kept up
/// to date by the onReviewWrite function.
class CafeRating {
  const CafeRating(this.average, this.count);
  final double average;
  final int count;

  static CafeRating? fromMap(Object? v) {
    if (v is! Map) return null;
    final count = (v['count'] as num?)?.toInt() ?? 0;
    final avg = (v['avg'] as num?)?.toDouble();
    if (count <= 0 || avg == null) return null;
    return CafeRating(avg.clamp(1, 5).toDouble(), count);
  }

  /// "4.5", always one decimal.
  String get averageLabel => average.toStringAsFixed(1);

  /// "1 review" / "12 reviews".
  String get countLabel => '$count review${count == 1 ? '' : 's'}';

  /// Short form for meta lines: "★ 4.5 (12)".
  String get short => '★ $averageLabel ($count)';
}
