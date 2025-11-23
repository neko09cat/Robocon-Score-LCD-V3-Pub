import 'package:team/team.dart';

void main() {
  Team team = Team(id: 1, teamName: "Red Dragons", score: 10, color: 0xFF0000);
  print("Team Name: ${team.teamName}");
  print("Score: ${team.score}");
  print("Color: ${team.color.toRadixString(16)}");

  team.updateScore(5);
  print("Updated Score: ${team.score}");
}
