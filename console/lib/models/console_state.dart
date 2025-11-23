import 'package:team/team.dart';

enum TimerState { stopped, countdown, running, paused, finished }

class ConsoleState {
  int _teamCount = 0;
  String _timerString = "2:30";
  TimerState _timerState = TimerState.stopped;
  List<Team> _teams = [];

  // Getters
  int get teamCount => _teamCount;
  String get timerString => _timerString;
  TimerState get timerState => _timerState;
  List<Team> get teams => List.unmodifiable(_teams);

  void updateFromServer(Map<String, dynamic> data) {
    _teamCount = data['teamCount'] ?? 0;
    _timerString = data['timer'] ?? "2:30";

    // TimerStateの文字列を列挙型に変換
    final timerStateString = data['timerState'] ?? 'TimerState.stopped';
    _timerState = TimerState.values.firstWhere(
      (e) => e.toString() == timerStateString,
      orElse: () => TimerState.stopped,
    );

    // チーム情報を更新
    _teams.clear();
    final teamsData = data['teams'] as List? ?? [];
    for (final teamData in teamsData) {
      _teams.add(
        Team(
          id: teamData['id'],
          teamName: teamData['teamName'],
          score: teamData['score'],
          color: teamData['color'],
        ),
      );
    }
  }
}
