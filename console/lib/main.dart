import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'models/console_state.dart';
import 'models/console_settings.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Scoreboard Console',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: const ConsolePage(),
    );
  }
}

class ConsolePage extends StatefulWidget {
  const ConsolePage({super.key});

  @override
  State<ConsolePage> createState() => _ConsolePageState();
}

class _ConsolePageState extends State<ConsolePage> {
  final ConsoleState _state = ConsoleState();
  WebSocketChannel? _channel;
  bool _isConnected = false;
  String _connectionStatus = '未接続';

  final TextEditingController _timerController = TextEditingController();
  final TextEditingController _serverAddressController =
      TextEditingController();
  final List<TextEditingController> _teamNameControllers = [];
  final List<TextEditingController> _teamColorControllers = [];

  // 設定
  ConsoleSettings _settings = ConsoleSettings();

  // カラーコード更新フラグ（自動更新を防ぐため）
  final List<bool> _isUserEditingColor = [];

  @override
  void initState() {
    super.initState();
    _timerController.text = "2:30";
    _serverAddressController.text = _settings.serverAddress;
  }

  void _connectToServer() async {
    final address = _serverAddressController.text.trim();
    if (address.isEmpty) {
      _showMessage('サーバーアドレスを入力してください');
      return;
    }

    if (_isConnected) {
      await _disconnectFromServer();
    }

    setState(() {
      _connectionStatus = '接続中...';
    });

    try {
      final uri = Uri.parse(address);
      _channel = WebSocketChannel.connect(uri);

      // サーバーに登録
      _channel?.sink.add(
        jsonEncode({'type': 'register', 'clientType': 'console'}),
      );

      _channel?.stream.listen(
        (message) {
          final data = jsonDecode(message);
          if (data['type'] == 'state') {
            _updateStateFromServer(data['data']);
          }
        },
        onError: (error) {
          print('WebSocket エラー: $error');
          setState(() {
            _isConnected = false;
            _connectionStatus = 'エラー: $error';
          });
          _showMessage('接続エラー: $error');
        },
        onDone: () {
          print('WebSocket 接続が切断されました');
          setState(() {
            _isConnected = false;
            _connectionStatus = '切断されました';
          });
        },
      );

      setState(() {
        _isConnected = true;
        _connectionStatus = '接続済み';
      });

      // 接続成功時にアドレスを設定に保存
      _settings = _settings.copyWith(serverAddress: address);
      _showMessage('サーバーに接続しました: $address');
    } catch (e) {
      print('接続エラー: $e');
      setState(() {
        _isConnected = false;
        _connectionStatus = 'エラー: $e';
      });
      _showMessage('接続エラー: $e');
    }
  }

  Future<void> _disconnectFromServer() async {
    if (_channel != null) {
      await _channel?.sink.close();
      _channel = null;
    }

    setState(() {
      _isConnected = false;
      _connectionStatus = '切断しました';
    });
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _updateStateFromServer(Map<String, dynamic> data) {
    setState(() {
      _state.updateFromServer(data);
      _updateTeamControllers();
    });
  }

  void _updateTeamControllers() {
    // チーム数に合わせてコントローラーを調整
    while (_teamNameControllers.length < _state.teamCount) {
      _teamNameControllers.add(TextEditingController());
      _teamColorControllers.add(TextEditingController());
      _isUserEditingColor.add(false); // 編集フラグも追加
    }
    while (_teamNameControllers.length > _state.teamCount) {
      _teamNameControllers.removeLast().dispose();
      _teamColorControllers.removeLast().dispose();
      if (_isUserEditingColor.isNotEmpty) {
        _isUserEditingColor.removeLast(); // 編集フラグも削除
      }
    }

    // チーム名とカラーコードを更新
    for (
      int i = 0;
      i < _state.teams.length && i < _teamNameControllers.length;
      i++
    ) {
      if (_teamNameControllers[i].text != _state.teams[i].teamName) {
        _teamNameControllers[i].text = _state.teams[i].teamName;
      }

      // カラーコードを16進数文字列に変換（ユーザーが編集中でない場合のみ）
      if (i < _isUserEditingColor.length && !_isUserEditingColor[i]) {
        final colorHex = _state.teams[i].color
            .toRadixString(16)
            .padLeft(8, '0')
            .toUpperCase();
        final displayColor = '#${colorHex.substring(2)}'; // Alpha値を除去
        if (_teamColorControllers[i].text != displayColor) {
          _teamColorControllers[i].text = displayColor;
        }
      }
    }
  }

  void _sendTimerCommand(String action, [Duration? duration]) {
    if (_channel != null && _isConnected) {
      final message = {
        'type': 'timer',
        'action': action,
        if (duration != null) 'duration': duration.inSeconds,
      };
      _channel?.sink.add(jsonEncode(message));
    } else {
      _showMessage('サーバーに接続されていません');
    }
  }

  void _sendScoreUpdate(int teamId, int scoreChange) {
    if (_channel != null && _isConnected) {
      final message = {
        'type': 'score',
        'action': 'update',
        'teamId': teamId,
        'scoreChange': scoreChange,
      };
      _channel?.sink.add(jsonEncode(message));
    } else {
      _showMessage('サーバーに接続されていません');
    }
  }

  void _sendTeamNameUpdate(int teamId, String newName) {
    if (_channel != null && _isConnected) {
      final message = {
        'type': 'team',
        'action': 'updateName',
        'teamId': teamId,
        'teamName': newName,
      };
      _channel?.sink.add(jsonEncode(message));
    }
  }

  void _sendTeamColorUpdate(int teamId, String colorCode) {
    if (_channel != null && _isConnected) {
      try {
        // #を除去してカラーコードを解析
        String cleanColor = colorCode.replaceAll('#', '').toUpperCase();
        if (cleanColor.length == 6) {
          final colorValue = int.parse('FF$cleanColor', radix: 16); // Alpha値を追加
          final message = {
            'type': 'team',
            'action': 'updateColor',
            'teamId': teamId,
            'color': colorValue,
          };
          _channel?.sink.add(jsonEncode(message));
        }
      } catch (e) {
        _showMessage('無効なカラーコードです');
      }
    }
  }

  void _sendTeamCountUpdate(int newTeamCount) {
    if (_channel != null && _isConnected) {
      final message = {
        'type': 'config',
        'action': 'setTeamCount',
        'teamCount': newTeamCount,
      };
      _channel?.sink.add(jsonEncode(message));
    } else {
      _showMessage('サーバーに接続されていません');
    }
  }

  void _addTeam() {
    final newCount = _state.teamCount + 1;
    if (newCount <= 10) {
      _sendTeamCountUpdate(newCount);
    }
  }

  void _removeTeam() {
    final newCount = _state.teamCount - 1;
    if (newCount >= 0) {
      _sendTeamCountUpdate(newCount);
    }
  }

  Duration _parseTimerInput(String input) {
    final parts = input.split(':');
    if (parts.length == 2) {
      try {
        final minutes = int.parse(parts[0]);
        final seconds = int.parse(parts[1]);
        return Duration(minutes: minutes, seconds: seconds);
      } catch (e) {
        return const Duration(minutes: 2, seconds: 30);
      }
    }
    return const Duration(minutes: 2, seconds: 30);
  }

  void _showSettingsDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return _SettingsDialog(
          settings: _settings,
          onSettingsChanged: (newSettings) {
            setState(() {
              _settings = newSettings;
              _serverAddressController.text = _settings.serverAddress;
            });
          },
        );
      },
    );
  }

  void _showConnectionDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('サーバー接続設定'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _serverAddressController,
                decoration: const InputDecoration(
                  labelText: 'WebSocketアドレス',
                  hintText: 'ws://localhost:8080',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '接続状態: $_connectionStatus',
                style: TextStyle(
                  color: _isConnected ? Colors.green : Colors.red,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('キャンセル'),
            ),
            if (_isConnected)
              TextButton(
                onPressed: () {
                  _disconnectFromServer();
                  Navigator.of(context).pop();
                },
                child: const Text('切断'),
              ),
            if (!_isConnected)
              TextButton(
                onPressed: () {
                  _connectToServer();
                  Navigator.of(context).pop();
                },
                child: const Text('接続'),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Column(
        children: [
          _buildConnectionBar(),
          _buildTimerControlBar(),
          Expanded(child: _buildTeamGrid()),
        ],
      ),
    );
  }

  Widget _buildConnectionBar() {
    return Container(
      height: 45, // さらに削減
      color: Colors.grey[900],
      padding: const EdgeInsets.symmetric(
        horizontal: 8.0,
        vertical: 2.0,
      ), // さらにパディング削減
      child: Row(
        children: [
          const Icon(Icons.router, color: Colors.white70, size: 16),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              _serverAddressController.text,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: _isConnected ? Colors.green : Colors.red,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              _connectionStatus,
              style: const TextStyle(color: Colors.white, fontSize: 10),
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            onPressed: _showSettingsDialog,
            icon: const Icon(Icons.tune, color: Colors.white70, size: 16),
            tooltip: 'プリセット設定',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
          ),
          IconButton(
            onPressed: _showConnectionDialog,
            icon: const Icon(Icons.wifi_find, color: Colors.white70, size: 16),
            tooltip: '接続設定',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
          ),
          IconButton(
            onPressed: _isConnected ? null : _connectToServer,
            icon: Icon(
              Icons.refresh,
              color: _isConnected ? Colors.grey : Colors.white70,
              size: 16,
            ),
            tooltip: '再接続',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
          ),
        ],
      ),
    );
  }

  Widget _buildTimerControlBar() {
    return Container(
      height: 60,
      color: Colors.black,
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 2.0),
      child: Row(
        children: [
          // タイマー設定
          SizedBox(
            width: 100,
            child: TextField(
              controller: _timerController,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: const InputDecoration(
                labelText: 'タイマー設定(MM:SS)',
                labelStyle: TextStyle(color: Colors.white70, fontSize: 10),
                enabledBorder: OutlineInputBorder(
                  borderSide: BorderSide(color: Colors.white70),
                ),
                focusedBorder: OutlineInputBorder(
                  borderSide: BorderSide(color: Colors.white),
                ),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 6,
                ),
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9:]')),
              ],
              // タイマー設定変更時に即座に送信
              onSubmitted: (value) {
                if (_isConnected) {
                  final duration = _parseTimerInput(value);
                  _sendTimerCommand('setTime', duration);
                }
              },
            ),
          ),
          const SizedBox(width: 8),

          // タイマーコントロールボタン
          _buildControlButton(
            'スタート',
            Colors.blue,
            _isConnected
                ? () {
                    final duration = _parseTimerInput(_timerController.text);
                    _sendTimerCommand('setAndStart', duration);
                  }
                : null,
          ),
          const SizedBox(width: 4),
          _buildControlButton(
            'ストップ',
            Colors.blue,
            _isConnected
                ? () {
                    _sendTimerCommand('pause');
                  }
                : null,
          ),
          const SizedBox(width: 4),
          _buildControlButton(
            'リセット',
            Colors.blue,
            _isConnected
                ? () {
                    final duration = _parseTimerInput(_timerController.text);
                    _sendTimerCommand('reset', duration); // 秒数指定でリセット
                  }
                : null,
          ),

          const SizedBox(width: 16),

          // 時間設定ボタン（プリセット）
          _buildControlButton(
            '設定',
            Colors.orange,
            _isConnected
                ? () {
                    final duration = _parseTimerInput(_timerController.text);
                    _sendTimerCommand('setTime', duration);
                    _showMessage('タイマー時間を設定しました: ${_timerController.text}');
                  }
                : null,
          ),

          const SizedBox(width: 16),

          // チーム数制御
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white70),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'チーム数: ${_state.teamCount}',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
                const SizedBox(width: 4),
                SizedBox(
                  width: 24,
                  height: 24,
                  child: IconButton(
                    onPressed: (_isConnected && _state.teamCount > 0)
                        ? _removeTeam
                        : null,
                    icon: const Icon(Icons.remove, size: 12),
                    style: IconButton.styleFrom(
                      backgroundColor: (_isConnected && _state.teamCount > 0)
                          ? Colors.red
                          : Colors.grey,
                      foregroundColor: Colors.white,
                      padding: EdgeInsets.zero,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                SizedBox(
                  width: 24,
                  height: 24,
                  child: IconButton(
                    onPressed: (_isConnected && _state.teamCount < 10)
                        ? _addTeam
                        : null,
                    icon: const Icon(Icons.add, size: 12),
                    style: IconButton.styleFrom(
                      backgroundColor: (_isConnected && _state.teamCount < 10)
                          ? Colors.green
                          : Colors.grey,
                      foregroundColor: Colors.white,
                      padding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const Spacer(),
        ],
      ),
    );
  }

  Widget _buildControlButton(
    String text,
    Color color,
    VoidCallback? onPressed,
  ) {
    return SizedBox(
      width: 65,
      height: 30,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: onPressed != null ? color : Colors.grey,
          foregroundColor: Colors.white,
          padding: EdgeInsets.zero,
        ),
        child: Text(text, style: const TextStyle(fontSize: 10)),
      ),
    );
  }

  Widget _buildTeamGrid() {
    if (!_isConnected) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.cloud_off, size: 64, color: Colors.white54),
            SizedBox(height: 16),
            Text(
              'サーバーに接続されていません',
              style: TextStyle(color: Colors.white, fontSize: 18),
            ),
            SizedBox(height: 8),
            Text(
              '右上の設定ボタンから接続してください',
              style: TextStyle(color: Colors.white54, fontSize: 14),
            ),
          ],
        ),
      );
    }

    if (_state.teamCount == 0) {
      return const Center(
        child: Text(
          'チームが設定されていません\n上部の「+」ボタンでチームを追加してください',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white, fontSize: 18),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(1.0), // パディングを最小限に
      child: GridView.builder(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 5,
          childAspectRatio: 0.85, // 少し縦長に調整
          crossAxisSpacing: 1.0, // 間隔を最小限に
          mainAxisSpacing: 1.0, // 間隔を最小限に
        ),
        itemCount: _state.teamCount,
        itemBuilder: (context, index) {
          return _buildTeamCard(index);
        },
      ),
    );
  }

  Widget _buildTeamCard(int teamIndex) {
    final team = _state.teams.length > teamIndex
        ? _state.teams[teamIndex]
        : null;
    final score = team?.score ?? 0;

    return Container(
      decoration: BoxDecoration(
        color: team != null ? Color(team.color) : const Color(0xFF5B9BD5),
        borderRadius: BorderRadius.circular(6),
      ),
      padding: const EdgeInsets.all(2.0),
      child: Column(
        children: [
          // チーム名入力（高さを削減）
          Expanded(
            flex: 0, // 2から1に削減
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 1.0), // パディング削減
              child: TextField(
                controller: teamIndex < _teamNameControllers.length
                    ? _teamNameControllers[teamIndex]
                    : null,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 30, // 20から12に削減
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
                maxLines: 1, // 1行に制限
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  hintText: 'Team Name',
                  hintStyle: TextStyle(
                    color: Colors.white70,
                    fontSize: 30,
                  ), // ヒントサイズ調整
                  contentPadding: EdgeInsets.zero,
                  isDense: true,
                ),
                onSubmitted: (value) {
                  if (_isConnected) {
                    _sendTeamNameUpdate(teamIndex, value);
                  }
                },
              ),
            ),
          ),

          // カラーコード入力（高さを削減）
          Expanded(
            flex: 0, // flexを維持、パディング調整
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 1.0), // 縦パディング削除
              child: TextField(
                controller: teamIndex < _teamColorControllers.length
                    ? _teamColorControllers[teamIndex]
                    : null,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20, // 12から10に削減
                  fontFamily: 'monospace',
                ),
                textAlign: TextAlign.center,
                maxLines: 1, // 1行に制限
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  hintText: '#FFFFFF',
                  hintStyle: TextStyle(
                    color: Colors.white70,
                    fontSize: 20,
                  ), // ヒントサイズ調整
                  contentPadding: EdgeInsets.zero,
                  isDense: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[#0-9A-Fa-f]')),
                  LengthLimitingTextInputFormatter(7),
                ],
                // 入力開始時に編集フラグを設定
                onTap: () {
                  if (teamIndex < _isUserEditingColor.length) {
                    setState(() {
                      _isUserEditingColor[teamIndex] = true;
                    });
                  }
                },
                // 入力変更時に編集フラグを維持
                onChanged: (value) {
                  if (teamIndex < _isUserEditingColor.length) {
                    _isUserEditingColor[teamIndex] = true;
                  }
                },
                // 入力完了時に送信して編集フラグをリセット
                onSubmitted: (value) {
                  if (_isConnected) {
                    _sendTeamColorUpdate(teamIndex, value);
                  }
                  // 編集完了後にフラグをリセット
                  if (teamIndex < _isUserEditingColor.length) {
                    setState(() {
                      _isUserEditingColor[teamIndex] = false;
                    });
                  }
                },
                // フォーカス失去時も編集フラグをリセット
                onEditingComplete: () {
                  if (teamIndex < _isUserEditingColor.length) {
                    setState(() {
                      _isUserEditingColor[teamIndex] = false;
                    });
                  }
                },
              ),
            ),
          ),

          // スコア表示（高さを拡大）
          Expanded(
            flex: 1, // 2から3に拡大してスコアを大きく表示
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 2.0), // 最小限のパディング
              child: FittedBox(
                fit: BoxFit.contain,
                child: Text(
                  '$score',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 75, // 40から50に拡大
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),

          // スコアボタン（高さを拡大）
          Expanded(
            flex: 5, // 4から5に拡大してボタンを大きく
            child: Column(
              children: _settings.scorePresets.map((value) {
                return Expanded(
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      vertical: 0.5,
                      horizontal: 0.5, // 横パディング削減
                    ),
                    child: Row(
                      children: [
                        // マイナスボタン
                        Expanded(
                          child: _buildScoreButton(
                            -value,
                            teamIndex,
                            isNegative: true,
                          ),
                        ),
                        const SizedBox(width: 0.5), // スペース削減
                        // プラスボタン
                        Expanded(
                          child: _buildScoreButton(
                            value,
                            teamIndex,
                            isNegative: false,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScoreButton(
    int value,
    int teamIndex, {
    required bool isNegative,
  }) {
    return SizedBox(
      width: double.infinity,
      height: double.infinity,
      child: ElevatedButton(
        onPressed: _isConnected
            ? () {
                _sendScoreUpdate(teamIndex, value);
              }
            : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: _isConnected
              ? (isNegative ? Colors.red.shade100 : Colors.green.shade100)
              : Colors.grey,
          foregroundColor: isNegative
              ? Colors.red.shade800
              : Colors.green.shade800,
          padding: EdgeInsets.zero,
          minimumSize: Size.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(2), // 1から2に少し拡大
          ),
        ),
        child: FittedBox(
          fit: BoxFit.contain,
          child: Text(
            '${value > 0 && !isNegative ? '+' : ''}$value',
            style: const TextStyle(
              fontSize: 12, // 10から12に拡大
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _disconnectFromServer();
    _timerController.dispose();
    _serverAddressController.dispose();
    for (final controller in _teamNameControllers) {
      controller.dispose();
    }
    for (final controller in _teamColorControllers) {
      controller.dispose();
    }
    super.dispose();
  }
}

// 設定ダイアログ
class _SettingsDialog extends StatefulWidget {
  final ConsoleSettings settings;
  final Function(ConsoleSettings) onSettingsChanged;

  const _SettingsDialog({
    required this.settings,
    required this.onSettingsChanged,
  });

  @override
  State<_SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<_SettingsDialog> {
  late List<int> _presets;
  final List<TextEditingController> _presetControllers = [];

  @override
  void initState() {
    super.initState();
    _presets = List.from(widget.settings.scorePresets);
    _updateControllers();
  }

  void _updateControllers() {
    // 既存のコントローラーを破棄
    for (final controller in _presetControllers) {
      controller.dispose();
    }
    _presetControllers.clear();

    // 新しいコントローラーを作成
    for (final preset in _presets) {
      _presetControllers.add(TextEditingController(text: preset.toString()));
    }
  }

  void _addPreset() {
    if (_presets.length < 5) {
      setState(() {
        _presets.add(1);
        _updateControllers();
      });
    }
  }

  void _removePreset(int index) {
    if (_presets.length > 1) {
      setState(() {
        _presets.removeAt(index);
        _updateControllers();
      });
    }
  }

  void _saveSettings() {
    // コントローラーの値を取得
    final newPresets = <int>[];
    for (final controller in _presetControllers) {
      final value = int.tryParse(controller.text) ?? 1;
      if (value > 0 && value <= 999) {
        newPresets.add(value);
      }
    }

    if (newPresets.isNotEmpty) {
      final newSettings = widget.settings.copyWith(scorePresets: newPresets);
      widget.onSettingsChanged(newSettings);
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('プリセット設定'),
      content: SizedBox(
        width: 300,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('スコアボタンのプリセット値を設定してください'),
            const SizedBox(height: 16),
            ..._presets.asMap().entries.map((entry) {
              final index = entry.key;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4.0),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _presetControllers[index],
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(3),
                        ],
                        decoration: InputDecoration(
                          labelText: 'プリセット ${index + 1}',
                          border: const OutlineInputBorder(),
                          suffixText: '点',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: _presets.length > 1
                          ? () => _removePreset(index)
                          : null,
                      icon: const Icon(Icons.remove_circle, color: Colors.red),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 8),
            if (_presets.length < 5)
              ElevatedButton.icon(
                onPressed: _addPreset,
                icon: const Icon(Icons.add),
                label: const Text('プリセット追加'),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('キャンセル'),
        ),
        ElevatedButton(onPressed: _saveSettings, child: const Text('保存')),
      ],
    );
  }

  @override
  void dispose() {
    for (final controller in _presetControllers) {
      controller.dispose();
    }
    super.dispose();
  }
}
