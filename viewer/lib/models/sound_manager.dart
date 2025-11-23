import 'package:audioplayers/audioplayers.dart';
import 'viewer_state.dart';

class SoundManager {
  static final SoundManager _instance = SoundManager._internal();
  factory SoundManager() => _instance;
  SoundManager._internal();

  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _soundEnabled = true;

  bool get soundEnabled => _soundEnabled;

  void setSoundEnabled(bool enabled) {
    _soundEnabled = enabled;
  }

  Future<void> playSound(SoundEvent soundEvent) async {
    if (!_soundEnabled || soundEvent == SoundEvent.none) return;

    try {
      String audioFile;
      switch (soundEvent) {
        case SoundEvent.beep:
          audioFile = 'audio/beep.wav';
          break;
        case SoundEvent.longBeep:
          audioFile = 'audio/longbeep.wav';
          break;
        case SoundEvent.none:
          return;
      }

      await _audioPlayer.play(AssetSource(audioFile));
      print('音声再生: $soundEvent');
    } catch (e) {
      print('音声再生エラー: $e');
    }
  }

  void dispose() {
    _audioPlayer.dispose();
  }
}
