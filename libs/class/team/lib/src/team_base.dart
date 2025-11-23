class Team {
  final int id;
  String _teamName = "Example Team";
  int _score = 0;
  int _color = 0x000000;
  Team({
    required this.id,
    required String teamName,
    required int score,
    required int color,
  }) : _teamName = teamName,
       _score = score,
       _color = color;
  String get teamName => _teamName;
  int get score => _score;
  int get color => _color;
  set teamName(String name) {
    _teamName = name;
  }

  set color(int color) {
    _color = color;
  }

  void setScore(int score) {
    _score = score;
  }

  void updateScore(int score) {
    _score += score;
  }
}
