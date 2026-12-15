import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/routing/routes.dart';
import '../../core/services/app_keys.dart';
import '../../core/services/providers.dart';
import '../../firebase_options.dart';
import '../../shared/models/community.dart';
import '../authentication/application/auth_providers.dart';

/// SDD NotificationService: FCM permission, token registration, foreground
/// messages and taps, plus the in-app inbox written by Cloud Functions.
///
/// Push needs a real Firebase project with APNs configured for iOS (see
/// docs/SETUP.md); the inbox works everywhere, including the emulators.
class NotificationService {
  NotificationService(this._db, this._prefs, {required this.pushAvailable});
  final FirebaseFirestore _db;
  final SharedPreferences _prefs;

  /// False with the placeholder "demo-" project, which can't get FCM tokens.
  /// A real project gets tokens even while the other services use the
  /// emulators, and the Functions emulator sends through real FCM.
  final bool pushAvailable;

  static const _askedKey = 'notif_permission_asked_v1';
  StreamSubscription<String>? _tokenSub;
  final _subs = <StreamSubscription<RemoteMessage>>[];
  String? _uid;

  FirebaseMessaging get _fcm => FirebaseMessaging.instance;

  bool get hasAsked => _prefs.getBool(_askedKey) ?? false;

  Future<bool> isEnabled() async {
    if (!pushAvailable) return false;
    final s = await _fcm.getNotificationSettings();
    return s.authorizationStatus == AuthorizationStatus.authorized ||
        s.authorizationStatus == AuthorizationStatus.provisional;
  }

  /// Shows the system prompt. Call after explaining why (see askForPushIfUseful).
  Future<bool> requestPermission() async {
    await _prefs.setBool(_askedKey, true);
    if (!pushAvailable) return false;
    try {
      final s = await _fcm.requestPermission();
      final ok = s.authorizationStatus == AuthorizationStatus.authorized ||
          s.authorizationStatus == AuthorizationStatus.provisional;
      if (ok && _uid != null) await _registerToken(_uid!);
      return ok;
    } catch (e) {
      debugPrint('FCM permission failed: $e');
      return false;
    }
  }

  /// Called when a user signs in. Registers the token only if permission was
  /// already given; never prompts.
  Future<void> attach(String uid, GoRouter router) async {
    _uid = uid;
    if (!pushAvailable) return;
    try {
      if (await isEnabled()) await _registerToken(uid);
      for (final s in _subs) {
        await s.cancel();
      }
      _subs
        ..clear()
        ..add(FirebaseMessaging.onMessage.listen(_showForeground))
        ..add(FirebaseMessaging.onMessageOpenedApp.listen((m) => _open(m, router)));
      final initial = await _fcm.getInitialMessage();
      if (initial != null) _open(initial, router);
    } catch (e) {
      debugPrint('FCM attach failed: $e');
    }
  }

  Future<void> detach() async {
    final uid = _uid;
    _uid = null;
    await _tokenSub?.cancel();
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    if (uid != null && pushAvailable) {
      try {
        await _db.collection('users').doc(uid).update({'fcmToken': FieldValue.delete()});
        await _fcm.deleteToken();
      } catch (_) {/* already signed out or offline */}
    }
  }

  Future<void> _registerToken(String uid) async {
    final token = await _fcm.getToken();
    if (token != null) await _db.collection('users').doc(uid).update({'fcmToken': token});
    await _tokenSub?.cancel();
    _tokenSub = _fcm.onTokenRefresh.listen((t) => _db.collection('users').doc(uid).update({'fcmToken': t}));
  }

  void _showForeground(RemoteMessage m) {
    final n = m.notification;
    if (n == null) return;
    scaffoldMessengerKey.currentState?.showSnackBar(SnackBar(
      content: Text([n.title, n.body].whereType<String>().join('\n')),
      duration: const Duration(seconds: 5),
    ));
  }

  void _open(RemoteMessage m, GoRouter router) {
    final cafeId = m.data['cafeId'] as String?;
    final route = m.data['route'] as String?;
    if (cafeId != null && cafeId.isNotEmpty) {
      router.push(Routes.cafe(cafeId));
    } else if (route != null && route.startsWith('/')) {
      router.go(route);
    } else {
      router.push(Routes.notifications);
    }
  }
}

final notificationServiceProvider = Provider<NotificationService>((ref) => NotificationService(
      ref.watch(firestoreProvider),
      ref.watch(sharedPreferencesProvider),
      pushAvailable: ref.watch(bootstrapResultProvider).isReady &&
          !DefaultFirebaseOptions.currentPlatform.projectId.startsWith('demo-'),
    ));

/// In-app inbox, newest first.
final inboxProvider = StreamProvider<List<AppNotification>>((ref) {
  final uid = ref.watch(authStateProvider).value?.uid;
  if (uid == null) return Stream.value(const []);
  return ref
      .watch(firestoreProvider)
      .collection('users')
      .doc(uid)
      .collection('notifications')
      .orderBy('createdAt', descending: true)
      .limit(50)
      .snapshots()
      .map((s) => s.docs.map(AppNotification.fromDoc).toList());
});

final unreadCountProvider = Provider<int>((ref) => (ref.watch(inboxProvider).value ?? const []).where((n) => !n.read).length);

class InboxActions {
  InboxActions(this._db, this._uid);
  final FirebaseFirestore _db;
  final String? _uid;

  CollectionReference<Map<String, dynamic>> get _col => _db.collection('users').doc(_uid).collection('notifications');

  Future<void> markRead(String id) => _col.doc(id).update({'read': true});

  Future<void> markAllRead(List<AppNotification> items) async {
    final batch = _db.batch();
    for (final n in items.where((n) => !n.read)) {
      batch.update(_col.doc(n.id), {'read': true});
    }
    await batch.commit();
  }

  Future<void> delete(String id) => _col.doc(id).delete();
}

final inboxActionsProvider = Provider<InboxActions>(
  (ref) => InboxActions(ref.watch(firestoreProvider), ref.watch(authStateProvider).value?.uid),
);

/// After a meaningful moment (first stamp, first vote), explains push
/// notifications once and asks for permission. Never asked during onboarding.
Future<void> askForPushIfUseful(BuildContext context, WidgetRef ref) async {
  final svc = ref.read(notificationServiceProvider);
  if (!svc.pushAvailable || svc.hasAsked || await svc.isEnabled()) return;
  if (!context.mounted) return;
  final yes = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Stay in the loop?'),
      content: const Text(
        'Get a heads-up when new weekly quests drop, when the Café of the Week is announced, and before voting closes. '
        'You can change this anytime in Settings.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not now')),
        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Turn on')),
      ],
    ),
  );
  if (yes == true) {
    await svc.requestPermission();
  } else {
    await ref.read(sharedPreferencesProvider).setBool(NotificationService._askedKey, true);
  }
}
