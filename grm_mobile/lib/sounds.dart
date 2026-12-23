import 'package:audioplayers/audioplayers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Sounds {
  static bool on = true; // sounds
  static bool bg = true; // keep alerts running in the background
  static double volume = 0.7;
  static final AudioPlayer _player = AudioPlayer();

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      on = p.getBool('snd_on') ?? true;
      bg = p.getBool('bg_on') ?? true;
      volume = p.getDouble('snd_vol') ?? 0.7;
    } catch (_) {}
  }

  static Future<void> save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool('snd_on', on);
      await p.setBool('bg_on', bg);
      await p.setDouble('snd_vol', volume);
    } catch (_) {}
  }

  // kind: 'chat' or 'taken'
  static Future<void> play(String kind, {bool force = false}) async {
    if (!on && !force) return;
    try {
      await _player.stop();
      await _player.setVolume(volume);
      await _player.play(AssetSource('sounds/$kind.wav'));
    } catch (_) {}
  }
}