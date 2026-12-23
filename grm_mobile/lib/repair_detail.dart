import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'chat_image.dart';

import 'package:provider/provider.dart';

import 'auth_state.dart';
import 'models.dart';
import 'repair_actions.dart';
import 'repair_service.dart';
import 'theme.dart';
import 'util.dart';
import 'widgets.dart';

const _reactions = [
  ('like', '👍', 'Like'),
  ('heart', '❤️', 'Heart'),
  ('haha', '😂', 'Haha'),
  ('angry', '😡', 'Angry'),
  ('sad', '😢', 'Sad'),
];

String _emojiOf(String key) {
  for (final r in _reactions) {
    if (r.$1 == key) return r.$2;
  }
  return '';
}

Uint8List? _decode(String dataUrl) {
  try {
    return base64Decode(dataUrl.substring(dataUrl.indexOf(',') + 1));
  } catch (_) {
    return null;
  }
}

void _openImage(BuildContext context, String src) {
  final bytes = _decode(src);
  if (bytes == null) return;
  Navigator.push(
    context,
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
        ),
        body: Center(
          child: InteractiveViewer(maxScale: 5, child: Image.memory(bytes)),
        ),
      ),
    ),
  );
}

class RepairDetailScreen extends StatefulWidget {
  final String repairId;
  const RepairDetailScreen({super.key, required this.repairId});
  @override
  State<RepairDetailScreen> createState() => _RepairDetailScreenState();
}

class _Comment {
  final String id, text, authorId, authorName, authorRole;
  final String? image;
  final DateTime? at;
  final bool unsent;
  final Map<String, dynamic>? replyTo;
  final Map<String, String> reactions;
  _Comment(this.id, Map<String, dynamic> d)
    : text = (d['text'] ?? '').toString(),
      image = (d['image'] is String && (d['image'] as String).isNotEmpty)
          ? d['image'] as String
          : null,
      authorId = (d['authorId'] ?? '').toString(),
      authorName = (d['authorName'] ?? '').toString(),
      authorRole = (d['authorRole'] ?? '').toString(),
      unsent = d['unsent'] == true,
      replyTo = (d['replyTo'] as Map?)?.cast<String, dynamic>(),
      reactions = {
        for (final e in ((d['reactions'] as Map?) ?? {}).entries)
          e.key.toString(): e.value.toString(),
      },
      at = d['createdAt'] is Timestamp
          ? (d['createdAt'] as Timestamp).toDate()
          : DateTime.now();
}

class _RepairDetailScreenState extends State<RepairDetailScreen> {
  Repair? _repair;
  List<_Comment> _comments = [];
  List<Attempt> _attempts = [];
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _keys = <String, GlobalKey>{};
  Map<String, String> _names = {};
  bool _touched = false;
  DateTime? _sched;
  String _schedMsg = '';
  String _attemptsError = '';
  // chat state
  _Comment? _replyTo;
  String? _pickedUrl;
  Uint8List? _pickedBytes;
  String _imgError = '';
  bool _sending = false;
  String? _flashId;
  int _lastCount = -1;
  final _subs = <StreamSubscription>[];

  @override
  void initState() {
    super.initState();
    final ref = FirebaseFirestore.instance
        .collection('repairs')
        .doc(widget.repairId);
    _subs.add(
      ref.snapshots().listen((s) {
        if (!s.exists) {
          if (mounted) Navigator.maybePop(context);
          return;
        }
        setState(() => _repair = Repair.fromDoc(s));
      }),
    );
    _subs.add(
      ref.collection('comments').orderBy('createdAt').snapshots().listen((s) {
        final list = s.docs.map((d) => _Comment(d.id, d.data())).toList();
        final grew = list.length != _lastCount;
        _lastCount = list.length;
        setState(() => _comments = list);
        if (grew) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_scroll.hasClients) {
              _scroll.animateTo(
                _scroll.position.maxScrollExtent,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut,
              );
            }
          });
        }
      }),
    );
    _subs.add(
      ref
          .collection('attempts')
          .snapshots()
          .listen(
            (s) {
              final list = s.docs.map(Attempt.fromDoc).toList()
                ..sort(
                  (a, b) => (a.finishedAt ?? a.takenAt ?? DateTime(2000))
                      .compareTo(b.finishedAt ?? b.takenAt ?? DateTime(2000)),
                );
              setState(() {
                _attempts = list;
                _attemptsError = '';
              });
            },
            onError: (e) {
              debugPrint('attempts stream: $e');
              if (mounted) {
                setState(
                  () => _attemptsError = 'Could not load attempt history. Check the Firestore rules for repairs/{id}/attempts.',
                );
              }
            },
          ),
    );
    // names for "who reacted"
    _subs.add(
      FirebaseFirestore.instance.collection('users').snapshots().listen((s) {
        setState(
          () => _names = {
            for (final d in s.docs) d.id: (d.data()['name'] ?? '').toString(),
          },
        );
      }, onError: (_) {}),
    );
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _text.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  CollectionReference<Map<String, dynamic>> get _commentsRef =>
      FirebaseFirestore.instance
          .collection('repairs')
          .doc(widget.repairId)
          .collection('comments');

  // ---------- chat actions ----------
  Future<void> _pickImage() async {
    setState(() => _imgError = '');
    try {
      final img = await pickChatImage(context);
      if (img == null || !mounted) return;
      setState(() {
        _pickedUrl = img.url;
        _pickedBytes = img.bytes;
      });
    } catch (e) {
      if (mounted) setState(() => _imgError = friendly(e));
    }
  }

  Future<void> _send() async {
    final t = _text.text.trim();
    if ((t.isEmpty && _pickedUrl == null) || _sending) return;
    final me = context.read<AuthState>().profile!;
    final img = _pickedUrl, bytes = _pickedBytes, reply = _replyTo;
    setState(() {
      _sending = true;
      _imgError = '';
      _pickedUrl = null;
      _pickedBytes = null;
      _replyTo = null;
    });
    _text.clear();
    try {
      await _commentsRef
          .add({
            'text': t,
            'image': img,
            'replyTo': reply == null
                ? null
                : {
                    'id': reply.id,
                    'authorName': reply.authorName,
                    'text': reply.text.length > 120
                        ? reply.text.substring(0, 120)
                        : reply.text,
                    'hasImage': reply.image != null,
                  },
            'authorId': me.id,
            'authorName': me.name,
            'authorRole': me.role,
            'createdAt': FieldValue.serverTimestamp(),
          })
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      if (mounted) {
        setState(
          () => _imgError =
              'Slow or no internet. It will send when you reconnect.',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _imgError = sendReason(e);
          _pickedUrl = img;
          _pickedBytes = bytes;
          _replyTo = reply;
        });
        _text.text = t;
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _react(_Comment c, String type) async {
    final me = context.read<AuthState>().profile!;
    final mine = c.reactions[me.id];
    try {
      await _commentsRef.doc(c.id).update({
        'reactions.${me.id}': mine == type ? FieldValue.delete() : type,
      });
    } catch (e) {
      debugPrint('react: $e');
    }
  }

  Future<void> _unsend(_Comment c) async {
    final ok = await confirmDialog(
      context,
      title: 'Unsend this message?',
      message: 'It will be removed for everyone and replaced with "This message was unsent."',
      confirmText: 'Unsend',
      danger: true,
    );
    if (!ok) return;
    if (_replyTo?.id == c.id) setState(() => _replyTo = null);
    try {
      await _commentsRef.doc(c.id).update({
        'unsent': true,
        'unsentAt': FieldValue.serverTimestamp(),
        'text': '',
        'image': null,
        'replyTo': null,
        'reactions': FieldValue.delete(),
      });
    } catch (e) {
      debugPrint('unsend: $e');
    }
  }

  void _startReply(_Comment c) {
    setState(() => _replyTo = c);
    _focus.requestFocus();
  }

  void _jumpTo(String id) {
    final ctx = _keys[id]?.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.5,
      duration: const Duration(milliseconds: 300),
    );
    setState(() => _flashId = id);
    Future.delayed(const Duration(milliseconds: 1300), () {
      if (mounted && _flashId == id) setState(() => _flashId = null);
    });
  }

  void _pickReaction(_Comment c, String meId) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final r in _reactions)
                InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () {
                    Navigator.pop(ctx);
                    _react(c, r.$1);
                  },
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.reactions[meId] == r.$1 ? kYellowSoft : null,
                    ),
                    child: Text(r.$2, style: const TextStyle(fontSize: 28)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showReactors(_Comment c, String meId) {
    final entries = c.reactions.entries.toList()
      ..sort((a, b) => (b.key == meId ? 1 : 0) - (a.key == meId ? 1 : 0));
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Reactions',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
            ),
            for (final e in entries)
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: kGold,
                  child: Text(
                    ((e.key == meId ? 'You' : (_names[e.key] ?? 'Someone')))[0]
                        .toUpperCase(),
                    style: const TextStyle(
                      color: kNavy,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                title: Text(
                  e.key == meId ? 'You' : (_names[e.key] ?? 'Someone'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: e.key == meId ? const Text('Tap to remove') : null,
                trailing: Text(
                  _emojiOf(e.value),
                  style: const TextStyle(fontSize: 22),
                ),
                onTap: e.key == meId
                    ? () {
                        Navigator.pop(ctx);
                        _react(c, e.value); // same type again removes it
                      }
                    : null,
              ),
          ],
        ),
      ),
    );
  }

  // ---------- schedule ----------
  Future<void> _pickDate(DateTime? current) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 730)),
    );
    if (d != null) {
      setState(() {
        _touched = true;
        _sched = d;
      });
    }
  }

  Future<void> _saveSchedule(DateTime? shown, bool clear) async {
    final remove = clear || shown == null;
    try {
      await setSchedule(
        widget.repairId,
        remove ? null : DateTime(shown.year, shown.month, shown.day),
      );
      setState(() {
        _touched = false;
        _schedMsg = remove ? 'Schedule cleared.' : 'Schedule saved.';
      });
    } catch (_) {
      setState(() => _schedMsg = 'Could not update the schedule.');
    }
  }

  Widget _row(String k, String? v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(k, style: const TextStyle(color: kMuted, fontSize: 13)),
        ),
        Expanded(
          child: Text(
            (v == null || v.isEmpty) ? '—' : v,
            style: const TextStyle(fontSize: 14),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final r = _repair;
    final me = context.watch<AuthState>().profile!;
    if (r == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final mats = formatMaterials(r.materials);
    final shown = _touched ? _sched : r.scheduledFor;
    final canSend =
        (_text.text.trim().isNotEmpty || _pickedUrl != null) && !_sending;

    return Scaffold(
      appBar: AppBar(title: Text(r.name, overflow: TextOverflow.ellipsis)),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.all(14),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: StatusBadge(r.status),
                ),
                const SizedBox(height: 10),
                Panel(
                  child: Column(
                    children: [
                      _row('Account number', r.accountNumber),
                      _row('Phone', r.phone),
                      _row('Address', r.address),
                      _row('Concern', r.concern),
                      _row(
                        'Added by',
                        '${r.createdByName} · ${fmtDateTime(r.createdAt)}',
                      ),
                      _row(
                        'Taken by',
                        r.takenByName != null
                            ? '${r.takenByName} · ${fmtDateTime(r.takenAt)}'
                            : 'Not yet taken',
                      ),
                      _row(
                        'Helper',
                        r.helperName ??
                            (r.status == 'in_progress' && r.helpRequested
                                ? 'Help requested, nobody yet'
                                : '—'),
                      ),
                      if (r.status == 'pending' && r.scheduledFor != null)
                        _row('Scheduled for', fmtDate(r.scheduledFor)),
                      if (r.failedAttempts > 0)
                        _row('Failed attempts', '${r.failedAttempts}'),
                      if (r.completedAt != null)
                        _row('Finished', fmtDateTime(r.completedAt)),
                      if (mats.isNotEmpty) _row('Materials used', mats),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                RepairActions(r: r),
                if (me.role != 'technician') ...[
                  const SizedBox(height: 10),
                  DeleteRepairButton(
                    r: r,
                    onDeleted: () => Navigator.pop(context),
                  ),
                ],
                if (me.role != 'technician' && r.status == 'pending')
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      '${r.scheduledFor != null ? 'Scheduled for ${fmtDate(r.scheduledFor)}. ' : ''}Waiting for a technician to take this repair.',
                      style: const TextStyle(color: kMuted, fontSize: 13),
                    ),
                  ),
                if (me.role == 'admin' && r.status == 'pending') ...[
                  const SizedBox(height: 12),
                  Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Schedule',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => _pickDate(shown),
                              icon: const Icon(Icons.event, size: 18),
                              label: Text(
                                shown == null ? 'Pick a date' : fmtDate(shown),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: () => _saveSchedule(shown, false),
                              child: const Text('Save'),
                            ),
                            const SizedBox(width: 6),
                            TextButton(
                              onPressed: () => _saveSchedule(shown, true),
                              child: const Text('Clear'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          "Technicians can't take this repair before the scheduled date. Clear it to make it available right away.",
                          style: TextStyle(color: kMuted, fontSize: 12.5),
                        ),
                        if (_schedMsg.isNotEmpty)
                          Text(_schedMsg, style: const TextStyle(fontSize: 13)),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                const Text(
                  'Attempt history',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                const SizedBox(height: 8),
                if (_attemptsError.isNotEmpty)
                  Text(
                    _attemptsError,
                    style: const TextStyle(color: kBad, fontSize: 13),
                  )
                else if (_attempts.isEmpty)
                  const Text(
                    'No attempts yet.',
                    style: TextStyle(color: kMuted, fontSize: 13),
                  )
                else
                  for (var i = 0; i < _attempts.length; i++)
                    _attemptTile(i, _attempts[i]),
                const SizedBox(height: 18),
                const Text(
                  'Discussion',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                const SizedBox(height: 8),
                if (_comments.isEmpty)
                  const Text(
                    'No comments yet. Start the conversation below.',
                    style: TextStyle(color: kMuted, fontSize: 13),
                  ),
                for (final c in _comments)
                  _message(c, c.authorId == me.id, me.id),
              ],
            ),
          ),
          if (_replyTo != null)
            Container(
              color: const Color(0xFFF3EEE0),
              padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
              child: Row(
                children: [
                  Container(width: 3, height: 34, color: kBronze),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Replying to ${_replyTo!.authorId == me.id ? 'yourself' : _replyTo!.authorName}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                          ),
                        ),
                        Text(
                          _replyTo!.text.isNotEmpty
                              ? _replyTo!.text
                              : (_replyTo!.image != null ? '📷 Photo' : ''),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: kMuted, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => setState(() => _replyTo = null),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
            ),
          if (_pickedBytes != null || _imgError.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (_pickedBytes != null)
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        GestureDetector(
                          onTap: () => _openImage(context, _pickedUrl!),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.memory(
                              _pickedBytes!,
                              width: 64,
                              height: 64,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        Positioned(
                          top: -6,
                          right: -6,
                          child: GestureDetector(
                            onTap: () => setState(() {
                              _pickedUrl = null;
                              _pickedBytes = null;
                            }),
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: const BoxDecoration(
                                color: kNavy,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.close,
                                size: 14,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  if (_imgError.isNotEmpty)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(left: 10),
                        child: Text(
                          _imgError,
                          style: const TextStyle(color: kBad, fontSize: 12.5),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 12, 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: _sending ? null : _pickImage,
                    icon: const Icon(Icons.add_a_photo_outlined, color: kBronze),
                    tooltip: 'Attach image',
                  ),
                  Expanded(
                    child: TextField(
                      controller: _text,
                      focusNode: _focus,
                      maxLength: 1000,
                      buildCounter: (
                        _, {
                        required currentLength,
                        required isFocused,
                        maxLength,
                      }) => null,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: _replyTo != null
                            ? 'Write a reply…'
                            : 'Write a comment…',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: canSend ? _send : null,
                    icon: const Icon(Icons.send, size: 18),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- one chat message ----------
  Widget _message(_Comment c, bool mine, String meId) {
    final key = _keys.putIfAbsent(c.id, () => GlobalKey());
    final counts = <String, int>{};
    for (final t in c.reactions.values) {
      counts[t] = (counts[t] ?? 0) + 1;
    }
    final maxW = MediaQuery.of(context).size.width * 0.8;

    return Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 12),
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxW),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: mine
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            Text(
              '${mine ? 'You' : c.authorName} · ${c.authorRole} · ${fmtDateTime(c.at)}',
              style: const TextStyle(color: kMuted, fontSize: 11.5),
            ),
            const SizedBox(height: 3),
            if (c.unsent)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: kLine),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.block, size: 15, color: kMuted),
                    SizedBox(width: 6),
                    Text(
                      'This message was unsent',
                      style: TextStyle(
                        color: kMuted,
                        fontStyle: FontStyle.italic,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              )
            else
              _SwipeReply(
                mine: mine,
                onReply: () => _startReply(c),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: mine
                      ? CrossAxisAlignment.end
                      : CrossAxisAlignment.start,
                  children: [
                    _bubble(c, mine),
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _act(
                            Icons.add_reaction_outlined,
                            'React',
                            () => _pickReaction(c, meId),
                          ),
                          _act(Icons.reply, 'Reply', () => _startReply(c)),
                          if (mine)
                            _act(Icons.undo, 'Unsend', () => _unsend(c)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (!c.unsent && counts.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final r in _reactions)
                      if (counts[r.$1] != null)
                        InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => _showReactors(c, meId),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: c.reactions[meId] == r.$1
                                  ? kYellowSoft
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: c.reactions[meId] == r.$1
                                    ? kGold
                                    : kLine,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  r.$2,
                                  style: const TextStyle(fontSize: 14),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${counts[r.$1]}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _act(IconData icon, String tip, VoidCallback onTap) => InkResponse(
    onTap: onTap,
    radius: 20,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      child: Icon(icon, size: 17, color: kMuted),
    ),
  );

  Widget _bubble(_Comment c, bool mine) {
    final flash = _flashId == c.id;
    final q = c.replyTo;
    _Comment? orig;
    if (q != null) {
      for (final x in _comments) {
        if (x.id == q['id']) orig = x;
      }
    }
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: mine ? kOrange : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: flash ? kInk : (mine ? Colors.transparent : kLine),
          width: flash ? 1.6 : 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (q != null) _quote(q, orig),
          if (c.text.isNotEmpty)
            Text(c.text, style: const TextStyle(color: kInk)),
          if (c.image != null)
            Padding(
              padding: EdgeInsets.only(top: c.text.isEmpty ? 0 : 6),
              child: _DataImage(
                src: c.image!,
                onTap: () => _openImage(context, c.image!),
              ),
            ),
        ],
      ),
    );
  }

  Widget _quote(Map<String, dynamic> q, _Comment? orig) {
    final txt = (q['text'] ?? '').toString();
    final preview = orig?.unsent == true
        ? 'This message was unsent'
        : (txt.isNotEmpty ? txt : (q['hasImage'] == true ? '📷 Photo' : ''));
    return GestureDetector(
      onTap: () => _jumpTo((q['id'] ?? '').toString()),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.07),
          borderRadius: BorderRadius.circular(8),
        ),
        child: IntrinsicHeight(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 3, color: kBronze),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (q['authorName'] ?? '').toString(),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                      Text(
                        preview,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: kInk),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _attemptTile(int i, Attempt a) {
    final ok = a.result == 'successful';
    final c = ok ? kOk : kBad;
    final mats = formatMaterials(a.materials);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kLine),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: c),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Attempt ${i + 1} · ${ok ? 'Successful' : 'Failed'}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: kInk,
                            ),
                          ),
                        ),
                        if (a.takenAt != null && a.finishedAt != null)
                          Text(
                            fmtDuration(
                              a.finishedAt!
                                  .difference(a.takenAt!)
                                  .inMilliseconds,
                            ),
                            style: const TextStyle(color: kMuted, fontSize: 12),
                          ),
                      ],
                    ),
                    Text(
                      'Technician: ${a.techName ?? 'Unknown'}${a.helperName != null ? ' (helped by ${a.helperName})' : ''}',
                      style: const TextStyle(fontSize: 13, color: kInk),
                    ),
                    Text(
                      'Taken: ${fmtDateTime(a.takenAt)}',
                      style: const TextStyle(color: kMuted, fontSize: 12.5),
                    ),
                    Text(
                      'Finished: ${fmtDateTime(a.finishedAt)}',
                      style: const TextStyle(color: kMuted, fontSize: 12.5),
                    ),
                    if (mats.isNotEmpty)
                      Text(
                        'Materials: $mats',
                        style: const TextStyle(fontSize: 13, color: kInk),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Decodes a data-URL image once and keeps it, so scrolling stays smooth
class _DataImage extends StatefulWidget {
  final String src;
  final VoidCallback? onTap;
  const _DataImage({required this.src, this.onTap});
  @override
  State<_DataImage> createState() => _DataImageState();
}

class _DataImageState extends State<_DataImage> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _bytes = _decode(widget.src);
  }

  @override
  void didUpdateWidget(covariant _DataImage old) {
    super.didUpdateWidget(old);
    if (old.src != widget.src) _bytes = _decode(widget.src);
  }

  @override
  Widget build(BuildContext context) {
    if (_bytes == null) return const SizedBox.shrink();
    return GestureDetector(
      onTap: widget.onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.memory(
          _bytes!,
          width: 220,
          fit: BoxFit.cover,
          gaplessPlayback: true,
        ),
      ),
    );
  }
}

// Swipe a message to reply: others' messages swipe right, your own swipe left
class _SwipeReply extends StatefulWidget {
  final bool mine;
  final VoidCallback onReply;
  final Widget child;
  const _SwipeReply({
    required this.mine,
    required this.onReply,
    required this.child,
  });
  @override
  State<_SwipeReply> createState() => _SwipeReplyState();
}

class _SwipeReplyState extends State<_SwipeReply> {
  double _raw = 0, _pull = 0;
  bool _drag = false, _hit = false;

  void _reset() => setState(() {
    _raw = 0;
    _pull = 0;
    _drag = false;
    _hit = false;
  });

  @override
  Widget build(BuildContext context) {
    final dir = widget.mine ? -1.0 : 1.0;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: Align(
            alignment: widget.mine
                ? Alignment.centerRight
                : Alignment.centerLeft,
            child: Opacity(
              opacity: (_pull / 55).clamp(0.0, 1.0),
              child: const Icon(Icons.reply, color: kBronze, size: 22),
            ),
          ),
        ),
        GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: (_) => setState(() => _drag = true),
          onHorizontalDragUpdate: (d) {
            _raw += d.delta.dx;
            final p = (_raw * dir).clamp(0.0, 70.0);
            if (p >= 55 && !_hit) {
              _hit = true;
              HapticFeedback.selectionClick();
            } else if (p < 55) {
              _hit = false;
            }
            setState(() => _pull = p);
          },
          onHorizontalDragEnd: (_) {
            final fire = _pull >= 55;
            _reset();
            if (fire) widget.onReply();
          },
          onHorizontalDragCancel: _reset,
          child: AnimatedContainer(
            duration: _drag ? Duration.zero : const Duration(milliseconds: 150),
            transform: Matrix4.translationValues(_pull * dir, 0, 0),
            child: widget.child,
          ),
        ),
      ],
    );
  }
}
