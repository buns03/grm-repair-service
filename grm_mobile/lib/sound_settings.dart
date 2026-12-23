import 'package:flutter/material.dart';
import 'push_service.dart';
import 'sounds.dart';
import 'theme.dart';
import 'widgets.dart';

class SoundSettingsPanel extends StatefulWidget {
  const SoundSettingsPanel({super.key});
  @override
  State<SoundSettingsPanel> createState() => _SoundSettingsPanelState();
}

class _SoundSettingsPanelState extends State<SoundSettingsPanel> {
  Widget _row(IconData icon, String label, String kind) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(children: [
          Icon(icon, size: 18, color: kBronze),
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14))),
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 38)),
            onPressed: () => Sounds.play(kind, force: true),
            child: const Text('Play'),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Notifications & sounds', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        const Text('Your own actions never notify you.', style: TextStyle(color: kMuted, fontSize: 12.5)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Alerts while the app is in recent apps',
              style: TextStyle(fontWeight: FontWeight.w600)),
          subtitle: const Text('Shows a small ongoing notification so alerts keep arriving.',
              style: TextStyle(fontSize: 12.5, color: kMuted)),
          value: Sounds.bg,
          onChanged: (v) {
            setState(() => Sounds.bg = v);
            PushService.setBackground(v);
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Sounds on', style: TextStyle(fontWeight: FontWeight.w600)),
          value: Sounds.on,
          onChanged: (v) {
            setState(() => Sounds.on = v);
            Sounds.save();
          },
        ),
        Row(children: [
          const Icon(Icons.volume_up_outlined, size: 20, color: kBronze),
          Expanded(
            child: Slider(
              min: 0.1,
              max: 1,
              value: Sounds.volume.clamp(0.1, 1.0),
              onChanged: (v) => setState(() => Sounds.volume = v),
              onChangeEnd: (_) => Sounds.save(),
            ),
          ),
        ]),
        _row(Icons.chat_bubble_outline, 'Someone chatted on a task', 'chat'),
        _row(Icons.how_to_reg_outlined, 'New or taken task', 'taken'),
      ]),
    );
  }
}