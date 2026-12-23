import 'dart:math';
import 'package:flutter/material.dart';
import 'api.dart';
import 'theme.dart';
import 'util.dart';
import 'widgets.dart';

const _greeting =
    "Hello and welcome to Glercimor Network OPC Support! I'm here to help with your internet connection. What issue are you experiencing today?";

// the server requires a UUID-shaped session id
String _uuid() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

class _Msg {
  final bool me;
  final String? text;
  final Map<String, dynamic>? card;
  _Msg(this.me, {this.text, this.card});
}

class SupportChatScreen extends StatefulWidget {
  const SupportChatScreen({super.key});
  @override
  State<SupportChatScreen> createState() => _SupportChatScreenState();
}

class _SupportChatScreenState extends State<SupportChatScreen> {
  String _sid = _uuid();
  List<_Msg> _msgs = [_Msg(false, text: _greeting)];
  List<String> _quick = [];
  final _text = TextEditingController();
  final _scroll = ScrollController();
  bool _busy = false, _done = false;

  void _toEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _send(String raw) async {
    final t = raw.trim();
    if (t.isEmpty || _busy || _done) return;
    setState(() {
      _msgs.add(_Msg(true, text: t));
      _quick = [];
      _busy = true;
    });
    _text.clear();
    _toEnd();
    try {
      final data = await publicApi('/api/support/chat', {'sessionId': _sid, 'message': t});
      if (!mounted) return;
      final replies = (data['replies'] as List?) ?? [];
      setState(() {
        for (final r in replies) {
          final m = Map<String, dynamic>.from(r as Map);
          if (m['card'] != null) {
            _msgs.add(_Msg(false, card: Map<String, dynamic>.from(m['card'] as Map)));
          } else {
            _msgs.add(_Msg(false, text: (m['text'] ?? '').toString()));
          }
        }
        _quick = ((data['quick'] as List?) ?? []).map((e) => e.toString()).toList();
        _done = data['done'] == true;
      });
    } catch (e) {
      if (mounted) setState(() => _msgs.add(_Msg(false, text: friendly(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
      _toEnd();
    }
  }

  void _restart() => setState(() {
        _sid = _uuid();
        _msgs = [_Msg(false, text: _greeting)];
        _quick = [];
        _done = false;
      });

  Widget _bubble(_Msg m) {
    if (m.card != null) {
      final c = m.card!;
      return Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.85),
          child: Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.person_outline, size: 18, color: kBlue),
                const SizedBox(width: 8),
                Expanded(
                    child: Text('${c['name'] ?? '—'}', style: const TextStyle(fontWeight: FontWeight.w800))),
              ]),
              const SizedBox(height: 6),
              Text('Account: ${c['accountNumber'] ?? '—'}', style: const TextStyle(fontSize: 13)),
              Text('Phone: ${c['phone'] ?? '—'}', style: const TextStyle(fontSize: 13)),
              Text('Address: ${c['address'] ?? '—'}', style: const TextStyle(fontSize: 13)),
            ]),
          ),
        ),
      );
    }
    return Align(
      alignment: m.me ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.82),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: m.me ? kGold : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: m.me ? null : Border.all(color: kLine),
        ),
        child: Text(m.text ?? '', style: TextStyle(color: m.me ? kNavy : kInk, fontSize: 14.5)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Customer Support')),
      body: Column(children: [
        Expanded(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.all(16),
            children: [
              for (final m in _msgs)
                m.card != null
                    ? Padding(padding: const EdgeInsets.only(bottom: 10), child: _bubble(m))
                    : _bubble(m),
              if (_busy)
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Typing…', style: TextStyle(color: kMuted)),
                ),
            ],
          ),
        ),
        if (_quick.isNotEmpty && !_busy)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final q in _quick) PillChip(label: q, selected: false, onTap: () => _send(q)),
            ]),
          ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: _done
                ? SizedBox(
                    width: double.infinity,
                    child: FilledButton(onPressed: _restart, child: const Text('Start a new chat')),
                  )
                : Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _text,
                        maxLength: 500,
                        buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                        onChanged: (_) => setState(() {}),
                        onSubmitted: _send,
                        enabled: !_busy,
                        decoration: const InputDecoration(hintText: 'Type your message…'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: _busy || _text.text.trim().isEmpty ? null : () => _send(_text.text),
                      icon: const Icon(Icons.send, size: 18),
                    ),
                  ]),
          ),
        ),
      ]),
    );
  }
}