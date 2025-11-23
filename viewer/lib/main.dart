import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'dart:math';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:team/team.dart';
import 'models/viewer_state.dart';
import 'models/sound_manager.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Scoreboard Viewer',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: const ViewerPage(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class ViewerPage extends StatefulWidget {
  const ViewerPage({super.key});

  @override
  State<ViewerPage> createState() => _ViewerPageState();
}

class _ViewerPageState extends State<ViewerPage> {
  final ViewerState _state = ViewerState();
  final SoundManager _soundManager = SoundManager();
  WebSocketChannel? _channel;
  bool _isConnected = false;
  String _connectionStatus = '未接続';
  String _serverAddress = 'ws://localhost:8080';

  final TextEditingController _serverAddressController =
      TextEditingController();

  @override
  void initState() {
    super.initState();
    _serverAddressController.text = _serverAddress;
    // 自動接続を試行
    _autoConnect();
  }

  void _autoConnect() async {
    // 少し遅延してから自動接続
    await Future.delayed(const Duration(milliseconds: 1000));
    _connectToServer();
  }

  void _connectToServer() async {
    final address = _serverAddressController.text.trim();
    if (address.isEmpty) return;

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
        jsonEncode({'type': 'register', 'clientType': 'viewer'}),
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
            _connectionStatus = 'エラー';
          });
          // 5秒後に再接続を試行
          Future.delayed(const Duration(seconds: 5), _connectToServer);
        },
        onDone: () {
          print('WebSocket 接続が切断されました');
          setState(() {
            _isConnected = false;
            _connectionStatus = '切断';
          });
          // 3秒後に再接続を試行
          Future.delayed(const Duration(seconds: 3), _connectToServer);
        },
      );

      setState(() {
        _isConnected = true;
        _connectionStatus = '接続済み';
        _serverAddress = address;
      });
    } catch (e) {
      print('接続エラー: $e');
      setState(() {
        _isConnected = false;
        _connectionStatus = 'エラー';
      });
      // 5秒後に再接続を試行
      Future.delayed(const Duration(seconds: 5), _connectToServer);
    }
  }

  Future<void> _disconnectFromServer() async {
    if (_channel != null) {
      await _channel?.sink.close();
      _channel = null;
    }
    setState(() {
      _isConnected = false;
      _connectionStatus = '切断';
    });
  }

  void _updateStateFromServer(Map<String, dynamic> data) {
    final previousSoundEvent = _state.soundEvent;

    setState(() {
      _state.updateFromServer(data);
    });

    // 音声イベントが変化した場合に音を再生
    if (_state.soundEvent != SoundEvent.none &&
        _state.soundEvent != previousSoundEvent) {
      _soundManager.playSound(_state.soundEvent);
      // 音声イベントを消費
      _state.consumeSoundEvent();
    }
  }

  void _showConnectionDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('設定'),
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
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '接続状態: $_connectionStatus',
                      style: TextStyle(
                        color: _isConnected ? Colors.green : Colors.red,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Text('音声: '),
                  Switch(
                    value: _soundManager.soundEnabled,
                    onChanged: (value) {
                      setState(() {
                        _soundManager.setSoundEnabled(value);
                      });
                    },
                  ),
                  Text(_soundManager.soundEnabled ? 'ON' : 'OFF'),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('キャンセル'),
            ),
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
      body: Stack(
        children: [
          // メインコンテンツ
          _state.teamCount == 0
              ? _buildCenteredTimerDisplay() // チーム数0の場合は中央タイマー表示
              : Column(
                  children: [
                    _buildTimerDisplay(),
                    Expanded(child: _buildTeamGrid()),
                  ],
                ),
          // 設定ボタン（右上）
          Positioned(
            top: 20,
            right: 20,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 音声状態インジケーター
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color:
                        _soundManager.soundEnabled ? Colors.green : Colors.grey,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    _soundManager.soundEnabled
                        ? Icons.volume_up
                        : Icons.volume_off,
                    color: Colors.white,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 8),
                // 接続状態・設定ボタン
                GestureDetector(
                  onTap: _showConnectionDialog,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _isConnected ? Colors.green : Colors.red,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _isConnected ? Icons.wifi : Icons.wifi_off,
                          color: Colors.white,
                          size: 16,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _connectionStatus,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // 中央にタイマーを大きく表示するウィジェット
  Widget _buildCenteredTimerDisplay() {
    // タイマーの文字色を決定
    Color timerTextColor;
    switch (_state.timerColor) {
      case TimerColor.red:
        timerTextColor = Colors.red;
        break;
      case TimerColor.yellow:
        timerTextColor = Colors.orange;
        break;
      case TimerColor.white:
      default:
        timerTextColor = Colors.white;
        break;
    }

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // 大きなタイマー表示
          FittedBox(
            fit: BoxFit.contain,
            child: Text(
              _state.timer,
              style: TextStyle(
                fontSize: 300, // 120→300に大幅に拡大
                fontWeight: FontWeight.bold,
                color: timerTextColor,
                shadows: [
                  Shadow(
                    blurRadius: 20.0, // 影も大きく
                    color: timerTextColor.withOpacity(0.5),
                    offset: const Offset(0, 0),
                  ),
                  Shadow(
                    blurRadius: 40.0, // さらに大きな影を追加
                    color: timerTextColor.withOpacity(0.3),
                    offset: const Offset(0, 0),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 40), // スペースを拡大

          // フェーズ・状態表示
          Text(
            '${_state.phaseString} - ${_state.timerStateString}',
            style: const TextStyle(
              fontSize: 48, // 24→48に拡大
              color: Colors.white70,
              fontWeight: FontWeight.w500,
              shadows: [
                Shadow(
                  blurRadius: 8.0,
                  color: Colors.black54,
                  offset: Offset(2, 2),
                ),
              ],
            ),
            textAlign: TextAlign.center,
          ),

          const SizedBox(height: 60), // 下部にスペース追加

          // 接続状態メッセージ（チーム数0の場合）
          if (!_isConnected)
            const Text(
              'サーバーに接続されていません',
              style: TextStyle(
                color: Colors.white54,
                fontSize: 24,
                fontWeight: FontWeight.w400,
              ),
              textAlign: TextAlign.center,
            )
          else
            const Text(
              'チームを追加してください',
              style: TextStyle(
                color: Colors.white54,
                fontSize: 24,
                fontWeight: FontWeight.w400,
              ),
              textAlign: TextAlign.center,
            ),
        ],
      ),
    );
  }

  Widget _buildTimerDisplay() {
    // タイマーの文字色を決定
    Color timerTextColor;
    switch (_state.timerColor) {
      case TimerColor.red:
        timerTextColor = Colors.red;
        break;
      case TimerColor.yellow:
        timerTextColor = Colors.orange;
        break;
      case TimerColor.white:
      default:
        timerTextColor = Colors.white;
        break;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        children: [
          // タイマー表示
          Text(
            _state.timer,
            style: TextStyle(
              fontSize: 120,
              fontWeight: FontWeight.bold,
              color: timerTextColor,
              shadows: [
                Shadow(
                  blurRadius: 10.0,
                  color: timerTextColor.withOpacity(0.5),
                  offset: const Offset(0, 0),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // フェーズ・状態表示
        ],
      ),
    );
  }

  Widget _buildTeamGrid() {
    if (!_isConnected) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.cloud_off, size: 128, color: Colors.white54),
            SizedBox(height: 32),
            Text(
              'サーバーに接続されていません',
              style: TextStyle(color: Colors.white, fontSize: 32),
            ),
            SizedBox(height: 16),
            Text(
              'しばらくお待ちください...',
              style: TextStyle(color: Colors.white54, fontSize: 20),
            ),
          ],
        ),
      );
    }

    // チーム数が0の場合はここに到達しない（buildメソッドで分岐済み）
    return Padding(
      padding: const EdgeInsets.all(4.0),
      child: _buildFlexibleGrid(),
    );
  }

  Widget _buildFlexibleGrid() {
    final screenSize = MediaQuery.of(context).size;
    final isLandscape = screenSize.width > screenSize.height;

    // チーム数に応じた最適な配置を計算
    final gridConfig =
        _calculateOptimalGrid(_state.teamCount, screenSize, isLandscape);

    return GridView.builder(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: gridConfig.columns,
        childAspectRatio: gridConfig.aspectRatio,
        crossAxisSpacing: 2.0, // 8.0→2.0に削減
        mainAxisSpacing: 2.0, // 8.0→2.0に削減
      ),
      itemCount: _state.teamCount,
      itemBuilder: (context, index) {
        return _buildTeamCard(index);
      },
    );
  }

  GridConfig _calculateOptimalGrid(
      int teamCount, Size screenSize, bool isLandscape) {
    if (teamCount <= 0) return GridConfig(1, 1.0);

    // 利用可能な高さを計算（タイマー表示部分を除く）
    final timerHeight = 200.0; // タイマー表示の概算高さ
    final availableHeight = screenSize.height - timerHeight - 80; // 余裕を見て80を引く
    final availableWidth = screenSize.width - 8.0; // パディング分を引く

    // 画面の向きとチーム数に応じて最適な配置を決定
    int columns;
    double aspectRatio;

    if (isLandscape) {
      // 横画面の場合
      if (teamCount <= 2) {
        columns = teamCount;
        aspectRatio = 1.2; // 少し縦長に調整
      } else if (teamCount <= 4) {
        columns = 2;
        aspectRatio = 1.3; // より縦長に
      } else if (teamCount <= 6) {
        columns = 3;
        aspectRatio = 1.1;
      } else if (teamCount <= 8) {
        columns = 4;
        aspectRatio = 1.0;
      } else {
        columns = 5;
        aspectRatio = 0.9;
      }
    } else {
      // 縦画面の場合
      if (teamCount <= 1) {
        columns = 1;
        aspectRatio = 1.8; // 1チームの場合はより縦長に
      } else if (teamCount <= 2) {
        columns = 1;
        aspectRatio = 1.6; // 2チームでも1列で表示
      } else if (teamCount <= 4) {
        columns = 2;
        aspectRatio = 1.4;
      } else if (teamCount <= 9) {
        columns = 3;
        aspectRatio = 1.2;
      } else {
        columns = 4;
        aspectRatio = 1.0;
      }
    }

    // 計算されたアスペクト比で実際のカードサイズを確認
    final cardWidth = (availableWidth - (columns - 1) * 2.0) /
        columns; // 2.0はcrossAxisSpacing
    final cardHeight = cardWidth / aspectRatio;

    // 必要な行数を計算
    final rows = (teamCount / columns).ceil();
    final totalGridHeight =
        rows * cardHeight + (rows - 1) * 2.0; // 2.0はmainAxisSpacing

    // グリッドが利用可能な高さを超える場合、アスペクト比を調整
    if (totalGridHeight > availableHeight && availableHeight > 0) {
      final maxCardHeight = (availableHeight - (rows - 1) * 2.0) / rows;
      final newAspectRatio = cardWidth / maxCardHeight;
      // アスペクト比の範囲を設定
      aspectRatio = newAspectRatio.clamp(0.6, 3.0);
    }

    print('チーム数: $teamCount, 列数: $columns, アスペクト比: $aspectRatio');
    print('利用可能高さ: $availableHeight, 必要高さ: $totalGridHeight');

    return GridConfig(columns, aspectRatio);
  }

  Widget _buildTeamCard(int teamIndex) {
    final team =
        _state.teams.length > teamIndex ? _state.teams[teamIndex] : null;
    if (team == null) return Container();

    return Container(
      decoration: BoxDecoration(
        color: Color(team.color),
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(8.0), // 4.0→8.0に増加
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // チーム名
            Expanded(
              flex: 1, // 0→1に修正
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    team.teamName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 32, // 65→32に調整
                      fontWeight: FontWeight.bold,
                      shadows: [
                        Shadow(
                          blurRadius: 2.0,
                          color: Colors.black54,
                          offset: Offset(1, 1),
                        ),
                      ],
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 8), // チーム名とスコアの間にスペース追加

            // スコア
            Expanded(
              flex: 3, // 0→3に修正（スコアをより大きく表示）
              child: Center(
                child: FittedBox(
                  fit: BoxFit.contain,
                  child: Text(
                    '${team.score}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 120, // 100→120に戻す
                      fontWeight: FontWeight.bold,
                      shadows: [
                        Shadow(
                          blurRadius: 4.0,
                          color: Colors.black54,
                          offset: Offset(2, 2),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _disconnectFromServer();
    _serverAddressController.dispose();
    _soundManager.dispose();
    super.dispose();
  }
}

class GridConfig {
  final int columns;
  final double aspectRatio;

  GridConfig(this.columns, this.aspectRatio);
}
