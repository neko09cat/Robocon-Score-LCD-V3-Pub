import 'dart:async';
import 'package:team/team.dart';

enum TimerState { stopped, countdown, running, paused, finished }

enum TimerPhase { preparation, main }

enum TimerColor { white, yellow, red }

enum SoundEvent { beep, longBeep, none }

class ServerState {
  int _teamCount = 0;
  Duration _mainTime = const Duration(minutes: 2, seconds: 30);
  Duration _currentTime = const Duration(seconds: 5);
  TimerState _timerState = TimerState.stopped;
  TimerPhase _timerPhase = TimerPhase.preparation;
  List<Team> _teams = [];
  Timer? _timer;

  // WebSocket接続数
  int _consoleConnections = 0;
  int _viewerConnections = 0;

  // 音声イベント管理
  SoundEvent _currentSoundEvent = SoundEvent.none;
  bool _isInWarningPeriod = false;

  // ブロードキャストコールバック
  Function()? _onStateChanged;

  // Getters
  int get teamCount => _teamCount;
  Duration get mainTime => _mainTime;
  Duration get currentTime => _currentTime;
  TimerState get timerState => _timerState;
  TimerPhase get timerPhase => _timerPhase;
  List<Team> get teams => List.unmodifiable(_teams);
  int get consoleConnections => _consoleConnections;
  int get viewerConnections => _viewerConnections;
  SoundEvent get currentSoundEvent => _currentSoundEvent;
  bool get isInWarningPeriod => _isInWarningPeriod;

  // タイマー表示用の文字色を取得
  TimerColor get timerColor {
    if (_timerState == TimerState.finished) {
      return TimerColor.red;
    } else if (_timerPhase == TimerPhase.main && _currentTime.inSeconds <= 3) {
      return TimerColor.yellow;
    }
    return TimerColor.white;
  }

  // デフォルトカラー
  static const List<int> defaultColors = [
    0xFF5B9BD5,
    0xFFFF6B6B,
    0xFF4ECDC4,
    0xFFFFE66D,
    0xFF95E1D3,
    0xFFC44569,
    0xFF786FA6,
    0xFFF8B500,
    0xFF303952,
    0xFF40E0D0,
  ];

  // ブロードキャストコールバックを設定
  void setOnStateChanged(Function()? callback) {
    _onStateChanged = callback;
  }

  void _notifyStateChanged() {
    _onStateChanged?.call();
  }

  void setTeamCount(int count) {
    if (count < 0 || count > 10) return;

    print('チーム数設定: $_teamCount -> $count');
    _teamCount = count;

    // 既存のチームを保持しつつ調整
    if (count > _teams.length) {
      // チーム追加
      for (int i = _teams.length; i < count; i++) {
        _teams.add(
          Team(
            id: i,
            teamName: 'Team ${i + 1}',
            score: 0,
            color: defaultColors[i % defaultColors.length],
          ),
        );
        print('チーム追加: Team ${i + 1}');
      }
    } else if (count < _teams.length) {
      // チーム削除
      final removedTeams = _teams.length - count;
      _teams = _teams.sublist(0, count);
      print('チーム削除: $removedTeams 個');
    }

    _notifyStateChanged();
  }

  void setMainTime(Duration duration) {
    print(
      'メインタイマー設定: ${duration.inMinutes}:${(duration.inSeconds % 60).toString().padLeft(2, '0')}',
    );
    _mainTime = duration;
    if (_timerState == TimerState.stopped) {
      _currentTime = const Duration(seconds: 5);
      _timerPhase = TimerPhase.preparation;
    }
    _notifyStateChanged();
  }

  void startTimer() {
    if (_timerState == TimerState.stopped || _timerState == TimerState.paused) {
      _timerState = _timerPhase == TimerPhase.preparation
          ? TimerState.countdown
          : TimerState.running;

      print(
        'タイマー開始: ${_timerPhase == TimerPhase.preparation ? "準備フェーズ" : "メインフェーズ"}',
      );

      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        _updateTimer();
      });

      _notifyStateChanged();
    }
  }

  void _updateTimer() {
    // 音声イベントをリセット
    _currentSoundEvent = SoundEvent.none;
    _isInWarningPeriod = false;

    if (_timerPhase == TimerPhase.preparation) {
      // 準備フェーズ（5秒カウントダウン）

      // 現在の時間に対して音声を発する（減算前）
      if (_currentTime.inSeconds <= 3 && _currentTime.inSeconds > 0) {
        _currentSoundEvent = SoundEvent.beep;
        _isInWarningPeriod = true;
        print('準備フェーズ - ビープ音: 表示${_currentTime.inSeconds}秒時に発音');
      }

      if (_currentTime.inSeconds > 0) {
        _currentTime = Duration(seconds: _currentTime.inSeconds - 1);
      } else {
        // 準備フェーズ終了、メインフェーズ開始
        print('メインフェーズ開始');
        _timerPhase = TimerPhase.main;
        _currentTime = _mainTime;
        _timerState = TimerState.running;
        _currentSoundEvent = SoundEvent.longBeep;
      }
    } else {
      // メインフェーズ

      // 現在の時間に対して音声を発する（減算前）
      if (_currentTime.inSeconds <= 3 && _currentTime.inSeconds > 0) {
        _currentSoundEvent = SoundEvent.beep;
        _isInWarningPeriod = true;
        print('メインフェーズ - ビープ音: 表示${_currentTime.inSeconds}秒時に発音');
      }

      if (_currentTime.inSeconds > 0) {
        _currentTime = Duration(seconds: _currentTime.inSeconds - 1);
      } else {
        // タイマー終了
        print('タイマー終了');
        _timerState = TimerState.finished;
        _currentSoundEvent = SoundEvent.longBeep;
        _timer?.cancel();
      }
    }

    // タイマーの更新は毎秒ブロードキャストが必要
    _notifyStateChanged();
  }

  void pauseTimer() {
    if (_timerState == TimerState.running ||
        _timerState == TimerState.countdown) {
      print('タイマー一時停止');
      _timer?.cancel();
      _timerState = TimerState.paused;
      _notifyStateChanged();
    }
  }

  void stopTimer() {
    print('タイマー停止');
    _timer?.cancel();
    _timerState = TimerState.stopped;
    _timerPhase = TimerPhase.preparation;
    _currentTime = const Duration(seconds: 5);
    _currentSoundEvent = SoundEvent.none;
    _isInWarningPeriod = false;
    _notifyStateChanged();
  }

  // タイマー設定を変更する新しいメソッド
  void setTimerDuration(Duration duration) {
    _mainTime = duration;
    _currentTime = const Duration(seconds: 5); // 準備フェーズは常に5秒
    _timerState = TimerState.stopped;
    _timerPhase = TimerPhase.preparation;
    _currentSoundEvent = SoundEvent.none;
    _isInWarningPeriod = false;
    _notifyStateChanged();
    print(
      'タイマー時間を設定: ${duration.inMinutes}:${(duration.inSeconds % 60).toString().padLeft(2, '0')}',
    );
  }

  // リセット時に指定された時間を使用
  void resetTimer([Duration? newDuration]) {
    stopTimer();
    if (newDuration != null) {
      _mainTime = newDuration;
    }
    _currentTime = const Duration(seconds: 5); // 準備フェーズは常に5秒
    _timerState = TimerState.stopped;
    _timerPhase = TimerPhase.preparation;
    _currentSoundEvent = SoundEvent.none;
    _isInWarningPeriod = false;
    _notifyStateChanged();
    print(
      'タイマーをリセット: ${_mainTime.inMinutes}:${(_mainTime.inSeconds % 60).toString().padLeft(2, '0')}',
    );
  }

  // 時間設定とスタートを同時に行う
  void setAndStartTimer(Duration duration) {
    setTimerDuration(duration);
    startTimer();
  }

  void updateTeamScore(int teamId, int scoreChange) {
    if (teamId >= 0 && teamId < _teams.length) {
      final oldScore = _teams[teamId].score;
      _teams[teamId].updateScore(scoreChange);
      print(
        'スコア更新: チーム${teamId + 1} "${_teams[teamId].teamName}" $oldScore -> ${_teams[teamId].score} (${scoreChange > 0 ? '+' : ''}$scoreChange)',
      );
      _notifyStateChanged();
    }
  }

  void updateTeamName(int teamId, String newName) {
    if (teamId >= 0 && teamId < _teams.length) {
      final oldName = _teams[teamId].teamName;
      _teams[teamId].teamName = newName;
      print('チーム名更新: チーム${teamId + 1} "$oldName" -> "$newName"');
      _notifyStateChanged();
    }
  }

  void updateTeamColor(int teamId, int newColor) {
    if (teamId >= 0 && teamId < _teams.length) {
      final oldColor = _teams[teamId].color;
      _teams[teamId].color = newColor;
      print(
        'チームカラー更新: チーム${teamId + 1} "${_teams[teamId].teamName}" 0x${oldColor.toRadixString(16)} -> 0x${newColor.toRadixString(16)}',
      );
      _notifyStateChanged();
    }
  }

  void setConsoleConnections(int count) {
    if (_consoleConnections != count) {
      _consoleConnections = count;
      // 接続数の変更は頻繁ではないのでブロードキャスト
      _notifyStateChanged();
    }
  }

  void setViewerConnections(int count) {
    if (_viewerConnections != count) {
      _viewerConnections = count;
      // 接続数の変更は頻繁ではないのでブロードキャスト
      _notifyStateChanged();
    }
  }

  String get timerString {
    final minutes = _currentTime.inMinutes;
    final seconds = _currentTime.inSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  String get phaseString {
    switch (_timerPhase) {
      case TimerPhase.preparation:
        return '準備';
      case TimerPhase.main:
        return 'メイン';
    }
  }

  // 音声イベントを消費（再生後にリセット）
  void consumeSoundEvent() {
    _currentSoundEvent = SoundEvent.none;
  }
}
