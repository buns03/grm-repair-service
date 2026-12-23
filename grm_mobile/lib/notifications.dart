import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'push_service.dart';

String _clip(String s, [int n = 120]) => s.length > n ? '${s.substring(0, n - 1)}…' : s;

// Watches the database while the app is running (open or in recent apps) and shows pop-ups.
//  Technician:   new repair added · chat on a task they took or help with
//  Admin / User: chat on any task · a technician took a task
class NotificationWatcher extends StatefulWidget {
  final String uid, role;
  final Widget child;
  const NotificationWatcher({super.key, required this.uid, required this.role, required this.child});
  @override
  State<NotificationWatcher> createState() => _NotificationWatcherState();
}

class _NotificationWatcherState extends State<NotificationWatcher> {
  final _subs = <StreamSubscription>[];
  final _repairs = <String, Map<String, dynamic>>{};
  final _announced = <String>{};
  bool _baseline = true;

  bool get _tech => widget.role == 'technician';

  @override
  void initState() {
    super.initState();
    PushService.homeReady = true;
    PushService.start();
    WidgetsBinding.instance.addPostFrameCallback((_) => PushService.openPending());
    _listen();
  }

  void _listen() {
    final db = FirebaseFirestore.instance;

    // new repairs + taken tasks
    _subs.add(db
        .collection('repairs')
        .orderBy('createdAt', descending: true)
        .limit(300)
        .snapshots()
        .listen((snap) {
      for (final ch in snap.docChanges) {
        final id = ch.doc.id;
        final d = ch.doc.data() ?? {};
        final before = _repairs[id];
        _repairs[id] = d;
        if (_baseline || ch.doc.metadata.hasPendingWrites) continue;

        if (ch.type == DocumentChangeType.added) {
          final created = d['createdAt'];
          final recent = created is Timestamp &&
              DateTime.now().difference(created.toDate()).inMinutes < 15;
          if (_tech && recent && d['createdBy'] != widget.uid && _announced.add('new:$id')) {
            PushService.alert(
              title: 'New repair',
              body: _clip('${d['name'] ?? 'Customer'} · ${d['concern'] ?? ''}'),
              sound: 'taken',
              repairId: id,
            );
          }
        } else if (ch.type == DocumentChangeType.modified) {
          if (!_tech && before?['takenBy'] == null && d['takenBy'] != null && d['takenBy'] != widget.uid) {
            PushService.alert(
              title: 'Task taken',
              body: _clip('${d['takenByName'] ?? 'A technician'} took ${d['name'] ?? 'a repair'}'),
              sound: 'taken',
              repairId: id,
            );
          }
        }
      }
      // the first answer from the server is the starting point; only later changes notify
      if (_baseline && !snap.metadata.isFromCache) _baseline = false;
    }, onError: (_) {}));

    // chats (only messages sent from now on)
    final since = Timestamp.fromMillisecondsSinceEpoch(DateTime.now().millisecondsSinceEpoch - 2000);
    _subs.add(db
        .collectionGroup('comments')
        .where('createdAt', isGreaterThan: since)
        .snapshots()
        .listen((snap) async {
      for (final ch in snap.docChanges) {
        if (ch.type != DocumentChangeType.added || ch.doc.metadata.hasPendingWrites) continue;
        final c = ch.doc.data() ?? {};
        if (c['authorId'] == widget.uid) continue;
        final repairId = ch.doc.reference.parent.parent?.id;
        if (repairId == null || !_announced.add('chat:${ch.doc.id}')) continue;

        var r = _repairs[repairId];
        if (r == null) {
          try {
            r = (await db.collection('repairs').doc(repairId).get()).data();
          } catch (_) {}
        }
        r ??= {};
        if (_tech && r['takenBy'] != widget.uid && r['helperId'] != widget.uid) continue;

        final text = (c['text'] ?? '').toString();
        PushService.alert(
          title: (r['name'] ?? 'New message').toString(),
          body: _clip('${c['authorName'] ?? 'Someone'}: ${text.isEmpty ? 'Sent an attachment' : text}'),
          sound: 'chat',
          repairId: repairId,
        );
      }
    }, onError: (e) => debugPrint('Chat alerts need their index (open the link in this error): $e')));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    PushService.homeReady = false;
    PushService.stopService();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}