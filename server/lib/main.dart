import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'models/server_state.dart';
import 'services/websocket_server.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Scoreboard Server',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: const ServerDashboard(),
    );
  }
}

class ServerDashboard extends StatefulWidget {
  const ServerDashboard({super.key});

  @override
  State<ServerDashboard> createState() => _ServerDashboardState();
}

class _ServerDashboardState extends State<ServerDashboard> {
  final ServerState _serverState = ServerState();
  WebSocketServer? _webSocketServer;
  bool _isServerRunning = false;

  @override
  void initState() {
    super.initState();
    _webSocketServer = WebSocketServer(_serverState);
    // デフォルトで5チーム設定
    _serverState.setTeamCount(5);
    // アプリ起動時に自動でサーバーを開始
    _startServerAutomatically();
    // 画面更新のみ定期実行（ブロードキャストは状態変更時のみ）
    _startPeriodicUIUpdate();
  }

  Future<void> _startServerAutomatically() async {
    // 少し遅延させてからサーバーを開始
    await Future.delayed(const Duration(milliseconds: 500));
    await _startServer();
  }

  void _startPeriodicUIUpdate() {
    // UI更新のみを1秒間隔で実行
    Future.delayed(const Duration(seconds: 1), () {
      if (mounted) {
        setState(() {});
        _startPeriodicUIUpdate();
      }
    });
  }

  Future<void> _startServer() async {
    try {
      print('WebSocketサーバーを開始しています...');
      await _webSocketServer?.start(port: 8080);
      setState(() {
        _isServerRunning = true;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('サーバーが開始されました'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      print('サーバー開始エラー: $e');
      setState(() {
        _isServerRunning = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('サーバー開始エラー: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _stopServer() async {
    print('WebSocketサーバーを停止しています...');
    await _webSocketServer?.stop();
    setState(() {
      _isServerRunning = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('サーバーが停止されました'),
        backgroundColor: Colors.orange,
      ),
    );
  }

  void _copyAddressToClipboard() {
    final address = _webSocketServer?.serverAddress;
    if (address != null) {
      Clipboard.setData(ClipboardData(text: address));
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('アドレスをクリップボードにコピーしました')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: const Text('Scoreboard Server Dashboard'),
        actions: [
          // サーバー状態インジケーター
          Container(
            margin: const EdgeInsets.only(right: 8),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: _isServerRunning ? Colors.green : Colors.red,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _isServerRunning ? Icons.wifi : Icons.wifi_off,
                  color: Colors.white,
                  size: 16,
                ),
                const SizedBox(width: 4),
                Text(
                  _isServerRunning ? 'ON' : 'OFF',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: _isServerRunning ? _stopServer : _startServer,
            icon: Icon(_isServerRunning ? Icons.stop : Icons.play_arrow),
            tooltip: _isServerRunning ? 'サーバー停止' : 'サーバー開始',
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // サーバー状況
            _buildServerStatusCard(),
            const SizedBox(height: 16),
            // タイマー状況
            _buildTimerCard(),
            const SizedBox(height: 16),
            // チーム情報
            Expanded(child: _buildTeamsCard()),
          ],
        ),
      ),
    );
  }

  Widget _buildServerStatusCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  _isServerRunning ? Icons.dns : Icons.dns_outlined,
                  color: _isServerRunning ? Colors.green : Colors.red,
                ),
                const SizedBox(width: 8),
                Text('サーバー状況', style: Theme.of(context).textTheme.titleLarge),
              ],
            ),
            const SizedBox(height: 8),
            Table(
              columnWidths: const {
                0: FlexColumnWidth(2),
                1: FlexColumnWidth(4),
              },
              children: [
                TableRow(
                  children: [
                    const Text(
                      'サーバー状態:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: _isServerRunning ? Colors.green : Colors.red,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(_isServerRunning ? '稼働中 (Port: 8080)' : '停止中'),
                      ],
                    ),
                  ],
                ),
                if (_isServerRunning &&
                    _webSocketServer?.serverAddress != null) ...[
                  TableRow(
                    children: [
                      const Text(
                        'WebSocket URL:',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: SelectableText(
                              _webSocketServer!.serverAddress!,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                color: Colors.blue,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: _copyAddressToClipboard,
                            icon: const Icon(Icons.copy, size: 16),
                            tooltip: 'コピー',
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
                TableRow(
                  children: [
                    const Text(
                      'Console接続数:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Row(
                      children: [
                        Icon(Icons.computer, size: 16, color: Colors.grey[600]),
                        const SizedBox(width: 4),
                        Text('${_serverState.consoleConnections} 台'),
                      ],
                    ),
                  ],
                ),
                TableRow(
                  children: [
                    const Text(
                      'Viewer接続数:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Row(
                      children: [
                        Icon(Icons.tv, size: 16, color: Colors.grey[600]),
                        const SizedBox(width: 4),
                        Text('${_serverState.viewerConnections} 台'),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimerCard() {
    // タイマーの文字色を決定
    Color timerTextColor;
    switch (_serverState.timerColor) {
      case TimerColor.red:
        timerTextColor = Colors.red;
        break;
      case TimerColor.yellow:
        timerTextColor = Colors.orange;
        break;
      case TimerColor.white:
      default:
        timerTextColor = Colors.black;
        break;
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.timer,
                      color: _serverState.timerState == TimerState.running
                          ? Colors.green
                          : Colors.grey,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'タイマー状況',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ],
                ),
                // タイマー制御ボタン
                Wrap(
                  spacing: 8,
                  children: [
                    ElevatedButton(
                      onPressed:
                          _serverState.timerState == TimerState.stopped ||
                              _serverState.timerState == TimerState.paused
                          ? () {
                              _serverState.startTimer();
                              if (_isServerRunning) {
                                _webSocketServer?.broadcastState();
                              }
                            }
                          : null,
                      child: const Text('開始'),
                    ),
                    ElevatedButton(
                      onPressed:
                          _serverState.timerState == TimerState.running ||
                              _serverState.timerState == TimerState.countdown
                          ? () {
                              _serverState.pauseTimer();
                              if (_isServerRunning) {
                                _webSocketServer?.broadcastState();
                              }
                            }
                          : null,
                      child: const Text('一時停止'),
                    ),
                    ElevatedButton(
                      onPressed: () {
                        _serverState.resetTimer();
                        if (_isServerRunning) {
                          _webSocketServer?.broadcastState();
                        }
                      },
                      child: const Text('リセット'),
                    ),
                    // 時間設定ボタンを追加
                    ElevatedButton(
                      onPressed: () => _showTimerSettingsDialog(),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.orange,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('時間設定'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Table(
              columnWidths: const {
                0: FlexColumnWidth(2),
                1: FlexColumnWidth(3),
              },
              children: [
                TableRow(
                  children: [
                    const Text(
                      'フェーズ:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(_serverState.phaseString),
                  ],
                ),
                TableRow(
                  children: [
                    const Text(
                      '残り時間:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      _serverState.timerString,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: timerTextColor,
                      ),
                    ),
                  ],
                ),
                TableRow(
                  children: [
                    const Text(
                      'タイマー状態:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Row(
                      children: [
                        Text(_getTimerStateText()),
                        if (_serverState.currentSoundEvent != SoundEvent.none)
                          Padding(
                            padding: const EdgeInsets.only(left: 8.0),
                            child: Icon(
                              Icons.volume_up,
                              color:
                                  _serverState.currentSoundEvent ==
                                      SoundEvent.beep
                                  ? Colors.orange
                                  : Colors.red,
                              size: 16,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                TableRow(
                  children: [
                    const Text(
                      'メイン時間:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(_getMainTimeString()),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // タイマー設定ダイアログを表示
  void _showTimerSettingsDialog() {
    final minutes = _serverState.mainTime.inMinutes;
    final seconds = _serverState.mainTime.inSeconds % 60;
    final TextEditingController minutesController = TextEditingController(
      text: minutes.toString(),
    );
    final TextEditingController secondsController = TextEditingController(
      text: seconds.toString(),
    );

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('タイマー時間設定'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: minutesController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(2),
                      ],
                      decoration: const InputDecoration(
                        labelText: '分',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    ':',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: secondsController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(2),
                      ],
                      decoration: const InputDecoration(
                        labelText: '秒',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text('現在の設定時間が変更されます'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('キャンセル'),
            ),
            ElevatedButton(
              onPressed: () {
                final newMinutes = int.tryParse(minutesController.text) ?? 0;
                final newSeconds = int.tryParse(secondsController.text) ?? 0;
                final newDuration = Duration(
                  minutes: newMinutes,
                  seconds: newSeconds,
                );

                if (newDuration.inSeconds > 0) {
                  _serverState.setTimerDuration(newDuration);
                  if (_isServerRunning) {
                    _webSocketServer?.broadcastState();
                  }
                  Navigator.of(context).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'タイマー時間を${newMinutes}:${newSeconds.toString().padLeft(2, '0')}に設定しました',
                      ),
                    ),
                  );
                }
              },
              child: const Text('設定'),
            ),
          ],
        );
      },
    ).then((_) {
      minutesController.dispose();
      secondsController.dispose();
    });
  }

  Widget _buildTeamsCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.groups, color: Colors.blue),
                    const SizedBox(width: 8),
                    Text(
                      'チーム情報 (${_serverState.teamCount} チーム)',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ],
                ),
                // チーム数制御ボタン
                Row(
                  children: [
                    ElevatedButton.icon(
                      onPressed: _serverState.teamCount > 0
                          ? () {
                              _serverState.setTeamCount(
                                _serverState.teamCount - 1,
                              );
                              // 状態変更時にブロードキャスト
                              if (_isServerRunning) {
                                _webSocketServer?.broadcastState();
                              }
                            }
                          : null,
                      icon: const Icon(Icons.remove, size: 16),
                      label: const Text('削除'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: _serverState.teamCount < 10
                          ? () {
                              _serverState.setTeamCount(
                                _serverState.teamCount + 1,
                              );
                              // 状態変更時にブロードキャスト
                              if (_isServerRunning) {
                                _webSocketServer?.broadcastState();
                              }
                            }
                          : null,
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('追加'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _serverState.teamCount == 0
                  ? const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.groups_outlined,
                            size: 64,
                            color: Colors.grey,
                          ),
                          SizedBox(height: 16),
                          Text('チームが設定されていません'),
                          Text('上の「追加」ボタンでチームを追加してください'),
                        ],
                      ),
                    )
                  : SingleChildScrollView(
                      child: Table(
                        columnWidths: const {
                          0: FlexColumnWidth(1),
                          1: FlexColumnWidth(3),
                          2: FlexColumnWidth(2),
                          3: FlexColumnWidth(2),
                        },
                        border: TableBorder.all(color: Colors.grey),
                        children: [
                          const TableRow(
                            decoration: BoxDecoration(color: Colors.grey),
                            children: [
                              Padding(
                                padding: EdgeInsets.all(8.0),
                                child: Text(
                                  'ID',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ),
                              Padding(
                                padding: EdgeInsets.all(8.0),
                                child: Text(
                                  'チーム名',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ),
                              Padding(
                                padding: EdgeInsets.all(8.0),
                                child: Text(
                                  'スコア',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ),
                              Padding(
                                padding: EdgeInsets.all(8.0),
                                child: Text(
                                  '背景色',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                          ..._serverState.teams.map(
                            (team) => TableRow(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.all(8.0),
                                  child: Text('${team.id + 1}'),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(8.0),
                                  child: Text(team.teamName),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(8.0),
                                  child: Text(
                                    '${team.score}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: team.score > 0
                                          ? Colors.green
                                          : team.score < 0
                                          ? Colors.red
                                          : Colors.black,
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(8.0),
                                  child: Container(
                                    width: 30,
                                    height: 20,
                                    decoration: BoxDecoration(
                                      color: Color(team.color),
                                      border: Border.all(color: Colors.black),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  String _getTimerStateText() {
    switch (_serverState.timerState) {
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

  String _getMainTimeString() {
    final minutes = _serverState.mainTime.inMinutes;
    final seconds = _serverState.mainTime.inSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    print('サーバーダッシュボードを終了しています...');
    _webSocketServer?.stop();
    super.dispose();
  }
}
