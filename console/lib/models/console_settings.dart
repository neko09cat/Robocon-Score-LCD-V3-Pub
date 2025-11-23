class ConsoleSettings {
  List<int> scorePresets;
  String serverAddress;

  ConsoleSettings({
    this.scorePresets = const [1, 5, 10],
    this.serverAddress = "ws://localhost:8080",
  });

  ConsoleSettings copyWith({List<int>? scorePresets, String? serverAddress}) {
    return ConsoleSettings(
      scorePresets: scorePresets ?? this.scorePresets,
      serverAddress: serverAddress ?? this.serverAddress,
    );
  }

  Map<String, dynamic> toJson() {
    return {'scorePresets': scorePresets, 'serverAddress': serverAddress};
  }

  static ConsoleSettings fromJson(Map<String, dynamic> json) {
    return ConsoleSettings(
      scorePresets: List<int>.from(json['scorePresets'] ?? [1, 5, 10]),
      serverAddress: json['serverAddress'] ?? "ws://localhost:8080",
    );
  }
}
