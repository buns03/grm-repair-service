import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'auth_state.dart';
import 'theme.dart';
import 'util.dart';
import 'widgets.dart';

DateTime? _stamp(Map<String, dynamic> d, String k) {
  final v = d[k];
  if (v is Timestamp) return v.toDate();
  return d.containsKey(k) && v == null ? DateTime.now() : null;
}

class _Ticket {
  final String id;
  final Map<String, dynamic> d;
  _Ticket(this.id, this.d);
  String _s(String k) => (d[k] ?? '').toString();
  String get name => _s('name');
  String get accountNumber => _s('accountNumber');
  String get phone => _s('phone');
  String get address => _s('address');
  String get concern => _s('concern');
  String get category => _s('category');
  String get status => _s('status');
  String get source => _s('source');
  String get remark => _s('remark');
  String get resolvedByName => _s('resolvedByName');
  DateTime? get createdAt => _stamp(d, 'createdAt');
  DateTime? get resolvedAt => _stamp(d, 'resolvedAt');
  List<String> get said {
    final r = d['customerReplies'];
    if (r is List && r.isNotEmpty) return r.map((e) => e.toString()).toList();
    final w = _s('customerWords');
    return w.isEmpty ? [] : [w];
  }
}

class ToVerifyScreen extends StatefulWidget {
  const ToVerifyScreen({super.key});
  @override
  State<ToVerifyScreen> createState() => _ToVerifyScreenState();
}

class _ToVerifyScreenState extends State<ToVerifyScreen> {
  List<_Ticket> _items = [];
  bool _loading = true;
  String _filter = 'to_verify', _search = '';
  String? _busyId;
  StreamSubscription? _sub;

  @override
  void initState() {
    super.initState();
    _sub = FirebaseFirestore.instance
        .collection('verifications')
        .orderBy('createdAt', descending: true)
        .limit(300)
        .snapshots()
        .listen((snap) {
      setState(() {
        _items = snap.docs.map((d) => _Ticket(d.id, d.data())).toList();
        _loading = false;
      });
    }, onError: (e) {
      debugPrint('verifications stream: $e');
      setState(() => _loading = false);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  String _err(Object e) => e is FirebaseException && e.code == 'permission-denied'
      ? 'Blocked by the database rules. Make sure the latest Firestore rules are published.'
      : friendly(e);

  Future<void> _guard(_Ticket t, Future<void> Function() fn) async {
    setState(() => _busyId = t.id);
    try {
      await fn();
    } catch (e) {
      if (mounted) await notifyDialog(context, 'Something went wrong', _err(e));
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _delete(_Ticket t) async {
    final ok = await confirmDialog(context,
        title: 'Delete this ticket?',
        message: 'The ticket for "${t.name}" will be permanently deleted. This can\'t be undone.',
        confirmText: 'Delete',
        danger: true);
    if (!ok) return;
    await _guard(t, () => FirebaseFirestore.instance.collection('verifications').doc(t.id).delete());
  }

  Future<String?> _askRemark(_Ticket t) {
    final c = TextEditingController();
    var err = '';
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: const Text('Mark as resolved', style: TextStyle(fontWeight: FontWeight.w800)),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Add a remark for ${t.name}.', style: const TextStyle(color: kMuted)),
            const SizedBox(height: 12),
            TextField(
              controller: c,
              minLines: 3,
              maxLines: 5,
              maxLength: 500,
              decoration: const InputDecoration(hintText: 'What was done?'),
            ),
            ErrorText(err),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: kOk, foregroundColor: Colors.white),
              onPressed: () {
                final r = c.text.trim();
                if (r.isEmpty) {
                  set(() => err = 'Please add a remark.');
                  return;
                }
                Navigator.pop(ctx, r);
              },
              child: const Text('Mark resolved'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _resolve(_Ticket t) async {
    final remark = await _askRemark(t);
    if (remark == null || !mounted) return;
    final me = context.read<AuthState>().profile!;
    await _guard(
      t,
      () => FirebaseFirestore.instance.collection('verifications').doc(t.id).update({
        'status': 'resolved',
        'remark': remark,
        'resolvedAt': FieldValue.serverTimestamp(),
        'resolvedBy': me.id,
        'resolvedByName': me.name,
      }),
    );
  }

  Future<void> _move(_Ticket t) async {
    final ok = await confirmDialog(context,
        title: 'Move to Repairs?',
        message: 'The ticket for "${t.name}" will become a pending repair and leave this tab.',
        confirmText: 'Move to Repair');
    if (!ok || !mounted) return;
    final me = context.read<AuthState>().profile!;
    await _guard(t, () {
      final db = FirebaseFirestore.instance;
      final batch = db.batch();
      batch.set(db.collection('repairs').doc(), {
        'name': t.name,
        'accountNumber': t.accountNumber,
        'phone': t.phone,
        'address': t.address,
        // a known category keeps dashboard analytics accurate; otherwise the customer's words
        'concern': t.category.isNotEmpty && t.category != 'OTHERS' ? t.category : t.concern,
        'status': 'pending',
        'createdBy': me.id,
        'createdByName': me.name,
        'createdAt': FieldValue.serverTimestamp(),
        'takenBy': null,
        'takenByName': null,
        'takenAt': null,
        'helpRequested': false,
        'helperId': null,
        'helperName': null,
        'completedAt': null,
      });
      batch.delete(db.collection('verifications').doc(t.id));
      return batch.commit();
    });
  }

  Widget _meta(IconData i, String t) => Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Row(children: [
          Icon(i, size: 15, color: kBlue),
          const SizedBox(width: 8),
          Expanded(child: Text(t.isEmpty ? '—' : t, style: const TextStyle(fontSize: 13, color: kInk))),
        ]),
      );

  Widget _pill(String t, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: c.withOpacity(0.12), borderRadius: BorderRadius.circular(20)),
        child: Text(t, style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w700)),
      );

  Widget _card(_Ticket t) {
    final busy = _busyId == t.id;
    final resolved = t.status == 'resolved';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
                child: Text(t.name,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: kInk))),
            resolved ? _pill('Resolved', kOk) : _pill('To verify', const Color(0xFF8A6A0A)),
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: busy ? null : () => _delete(t),
              icon: const Icon(Icons.delete_outline, color: kBad, size: 22),
              tooltip: 'Delete ticket',
            ),
          ]),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(color: kBlueSoft, borderRadius: BorderRadius.circular(10)),
            child: Text(t.concern,
                style: const TextStyle(color: kBlueDark, fontWeight: FontWeight.w700, fontSize: 12.5)),
          ),
          if (t.said.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: const Color(0xFFF3EEE0), borderRadius: BorderRadius.circular(10)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('What the customer said',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kMuted)),
                const SizedBox(height: 6),
                for (var i = 0; i < t.said.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text('${i + 1}. ${t.said[i]}', style: const TextStyle(fontSize: 13, color: kInk)),
                  ),
              ]),
            ),
          const SizedBox(height: 4),
          _meta(Icons.tag, t.accountNumber),
          _meta(Icons.phone_outlined, t.phone),
          _meta(Icons.place_outlined, t.address),
          _meta(Icons.smart_toy_outlined,
              'Endorsed by AI Support${t.source.isNotEmpty ? ' · Portal: ${t.source}' : ''}'),
          if (!resolved) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: kOk, foregroundColor: Colors.white),
                onPressed: busy ? null : () => _resolve(t),
                icon: const Icon(Icons.check_circle_outline, size: 18),
                label: const Text('Mark resolved'),
              ),
              FilledButton.icon(
                onPressed: busy ? null : () => _move(t),
                icon: const Icon(Icons.arrow_forward, size: 18),
                label: const Text('Move to Repair'),
              ),
            ]),
          ],
          if (resolved) ...[
            if (t.remark.isNotEmpty)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: const Color(0xFFF3EEE0), borderRadius: BorderRadius.circular(10)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Remark', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kMuted)),
                  const SizedBox(height: 4),
                  Text(t.remark, style: const TextStyle(fontSize: 13, color: kInk)),
                ]),
              ),
            const SizedBox(height: 8),
            Text('Resolved by ${t.resolvedByName} · ${fmtDateTime(t.resolvedAt)}',
                style: const TextStyle(color: kMuted, fontSize: 12)),
          ],
          const SizedBox(height: 6),
          Text('Received ${fmtDateTime(t.createdAt)}', style: const TextStyle(color: kMuted, fontSize: 12)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final counts = {
      'to_verify': _items.where((t) => t.status == 'to_verify').length,
      'resolved': _items.where((t) => t.status == 'resolved').length,
    };
    final s = _search.trim().toLowerCase();
    final visible = _items
        .where((t) =>
            t.status == _filter &&
            (s.isEmpty ||
                [t.name, t.accountNumber, t.phone, t.address, t.concern].join(' ').toLowerCase().contains(s)))
        .toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: TextField(
            onChanged: (v) => setState(() => _search = v),
            decoration: const InputDecoration(
              hintText: 'Search name, account, phone, concern…',
              prefixIcon: Icon(Icons.search, size: 22, color: kMuted),
            ),
          ),
        ),
        SizedBox(
          height: 46,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            children: [
              for (final f in const [('to_verify', 'To verify'), ('resolved', 'Resolved')])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: PillChip(
                    label: f.$2,
                    count: counts[f.$1],
                    selected: _filter == f.$1,
                    onTap: () => setState(() => _filter = f.$1),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : visible.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          _filter == 'to_verify'
                              ? 'No tickets waiting. Customers who finish the AI support chat will appear here.'
                              : 'No resolved tickets.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: kMuted),
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      children: [for (final t in visible) _card(t)],
                    ),
        ),
      ]),
    );
  }
}