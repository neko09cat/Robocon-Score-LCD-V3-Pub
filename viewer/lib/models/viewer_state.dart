import 'package:team/team.dart';

enum TimerState { stopped, countdown, running, paused, finished }

enum TimerPhase { preparation, main }

enum TimerColor { white, yellow, red }

enum SoundEvent { beep, longBeep, none }

class ViewerState {
  int _teamCount = 0;
  String _timer = '0:05';
  TimerState _timerState = TimerState.stopped;
  TimerPhase _timerPhase = TimerPhase.preparation;
  TimerColor _timerColor = TimerColor.white;
  SoundEvent _soundEvent = SoundEvent.none;
  List<Team> _teams = [];

  // Getters
  int get teamCount => _teamCount;
  String get timer => _timer;
  TimerState get timerState => _timerState;
  TimerPhase get timerPhase => _timerPhase;
  TimerColor get timerColor => _timerColor;
  SoundEvent get soundEvent => _soundEvent;
  List<Team> get teams => List.unmodifiable(_teams);

  void updateFromServer(Map<String, dynamic> data) {
    _teamCount = data['teamCount'] ?? 0;
    _timer = data['timer'] ?? '0:05';

    // TimerStateを解析
    final timerStateString = data['timerState'] ?? 'TimerState.stopped';
    _timerState = TimerState.values.firstWhere(
      (e) => e.toString() == timerStateString,
      orElse: () => TimerState.stopped,
    );

    // TimerPhaseを解析
    final timerPhaseString = data['timerPhase'] ?? 'TimerPhase.preparation';
    _timerPhase = TimerPhase.values.firstWhere(
      (e) => e.toString() == timerPhaseString,
      orElse: () => TimerPhase.preparation,
    );

    // TimerColorを解析
    final timerColorString = data['timerColor'] ?? 'TimerColor.white';
    _timerColor = TimerColor.values.firstWhere(
      (e) => e.toString() == timerColorString,
      orElse: () => TimerColor.white,
    );

    // SoundEventを解析
    final soundEventString = data['soundEvent'] ?? 'SoundEvent.none';
    _soundEvent = SoundEvent.values.firstWhere(
      (e) => e.toString() == soundEventString,
      orElse: () => SoundEvent.none,
    );

    // チームリストを更新 - fromJsonメソッドがないため手動で作成
    if (data['teams'] != null) {
      final teamsData = data['teams'] as List;
      _teams = teamsData.map((teamData) {
        return Team(
          id: teamData['id'] ?? 0,
          teamName: teamData['teamName'] ?? 'Team',
          score: teamData['score'] ?? 0,
          color: teamData['color'] ?? 0xFF5B9BD5,
        );
      }).toList();
    }
  }

  String get phaseString {
    switch (_timerPhase) {
      case TimerPhase.preparation:
        return '準備';
      case TimerPhase.main:
        return 'メイン';
    }
  }

  String get timerStateString {
    switch (_timerState) {
      case TimerState.stopped:
        return '停止中';
      case TimerState.countdown:
        return '準備中';
      case TimerState.running:
        return '実行中';
      case TimerState.paused:
        return '一時停止';
      case TimerState.finished:
        return '終了';
    }
  }

  // 音声イベントを消費（再生後にリセット）
  void consumeSoundEvent() {
    _soundEvent = SoundEvent.none;
  }
}
