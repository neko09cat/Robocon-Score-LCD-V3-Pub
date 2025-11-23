import 'dart:io';
import 'dart:convert';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../models/server_state.dart';

class WebSocketServer {
  HttpServer? _server;
  final List<WebSocketChannel> _consoleClients = [];
  final List<WebSocketChannel> _viewerClients = [];
  final ServerState _state;
  String? _serverAddress;

  WebSocketServer(this._state) {
    // 状態変更時の自動ブロードキャストを設定
    _state.setOnStateChanged(() {
      broadcastState();
    });
  }

  String? get serverAddress => _serverAddress;

  Future<void> start({int port = 8080}) async {
    try {
      print('WebSocketサーバーの開始を試行中... (Port: $port)');

      final handler = webSocketHandler((WebSocketChannel webSocket) {
        print('新しいクライアントが接続しました');

        webSocket.stream.listen(
          (message) {
            _handleMessage(webSocket, message);
          },
          onDone: () {
            print('クライアントが切断しました');
            _removeClient(webSocket);
          },
          onError: (error) {
            print('WebSocketエラー: $error');
            _removeClient(webSocket);
          },
        );
      });

      _server = await serve(handler, InternetAddress.anyIPv4, port);

      // サーバーアドレス情報を取得・設定
      final address = _server!.address;
      final addressString = address.address == '0.0.0.0'
          ? 'localhost'
          : address.address;
      _serverAddress = 'ws://$addressString:$port';

      // コンソールに出力
      print('================================');
      print('✅ WebSocketサーバーが正常に開始されました');
      print('🌐 アドレス: $_serverAddress');
      print('📡 ポート: $port');
      print('================================');

      // ネットワークインターフェース情報も表示
      await _displayNetworkInterfaces(port);
    } catch (e) {
      print('❌ WebSocketサーバー開始エラー: $e');
      rethrow;
    }
  }

  Future<void> _displayNetworkInterfaces(int port) async {
    print('\n📱 利用可能な接続アドレス:');
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      );
      for (final interface in interfaces) {
        for (final address in interface.addresses) {
          print('  📍 ${interface.name}: ws://${address.address}:$port');
        }
      }
    } catch (e) {
      print('⚠️ ネットワークインターフェース取得エラー: $e');
    }
    print('================================\n');
  }

  void _handleMessage(WebSocketChannel webSocket, dynamic message) {
    try {
      final data = jsonDecode(message);
      final type = data['type'] as String;

      print('📨 受信メッセージ: $type');

      switch (type) {
        case 'register':
          _handleRegister(webSocket, data);
          break;
        case 'timer':
          _handleTimerMessage(data, webSocket);
          // ブロードキャストは自動で実行される
          break;
        case 'score':
          _handleScoreMessage(data);
          // ブロードキャストは自動で実行される
          break;
        case 'team':
          _handleTeamMessage(data);
          // ブロードキャストは自動で実行される
          break;
        case 'config':
          _handleConfigMessage(data);
          // ブロードキャストは自動で実行される
          break;
        default:
          print('⚠️ 不明なメッセージタイプ: $type');
      }
    } catch (e) {
      print('❌ メッセージ処理エラー: $e');
    }
  }

  void _handleRegister(WebSocketChannel webSocket, Map<String, dynamic> data) {
    final clientType = data['clientType'] as String;
    if (clientType == 'console') {
      _consoleClients.add(webSocket);
      _state.setConsoleConnections(_consoleClients.length);
      print('🖥️ Console クライアントが登録されました (合計: ${_consoleClients.length}台)');
    } else if (clientType == 'viewer') {
      _viewerClients.add(webSocket);
      _state.setViewerConnections(_viewerClients.length);
      print('📺 Viewer クライアントが登録されました (合計: ${_viewerClients.length}台)');
    }
    _sendStateToClient(webSocket);
  }

  void _handleTimerMessage(
    Map<String, dynamic> message,
    WebSocketChannel webSocket,
  ) {
    final action = message['action'];
    final durationSeconds = message['duration'] as int?;
    final duration = durationSeconds != null
        ? Duration(seconds: durationSeconds)
        : null;

    switch (action) {
      case 'start':
        _state.startTimer();
        break;
      case 'pause':
        _state.pauseTimer();
        break;
      case 'reset':
        _state.resetTimer(duration); // 秒数指定でリセット
        break;
      case 'setTime':
        if (duration != null) {
          _state.setTimerDuration(duration); // 時間のみ設定
        }
        break;
      case 'setAndStart':
        if (duration != null) {
          _state.setAndStartTimer(duration); // 時間設定と同時にスタート
        }
        break;
      default:
        print('不明なタイマーアクション: $action');
        return;
    }

    print(
      'タイマー操作: $action${duration != null ? " (${duration.inMinutes}:${(duration.inSeconds % 60).toString().padLeft(2, '0')})" : ""}',
    );
    // broadcastState()は自動で呼ばれる（setOnStateChanged経由）
  }

  void _handleScoreMessage(Map<String, dynamic> data) {
    final action = data['action'] as String;
    if (action == 'update') {
      final teamId = data['teamId'] as int;
      final scoreChange = data['scoreChange'] as int;
      print(
        '🎯 スコア更新: チーム${teamId + 1} に ${scoreChange > 0 ? '+' : ''}$scoreChange',
      );
      _state.updateTeamScore(teamId, scoreChange);
    }
  }

  void _handleTeamMessage(Map<String, dynamic> data) {
    final action = data['action'] as String;
    if (action == 'updateName') {
      final teamId = data['teamId'] as int;
      final teamName = data['teamName'] as String;
      print('✏️ チーム名更新: チーム${teamId + 1} -> "$teamName"');
      _state.updateTeamName(teamId, teamName);
    } else if (action == 'updateColor') {
      final teamId = data['teamId'] as int;
      final color = data['color'] as int;
      print(
        '🎨 チームカラー更新: チーム${teamId + 1} -> 0x${color.toRadixString(16).toUpperCase()}',
      );
      _state.updateTeamColor(teamId, color);
    }
  }

  void _handleConfigMessage(Map<String, dynamic> data) {
    final action = data['action'] as String;
    if (action == 'setTeamCount') {
      final teamCount = data['teamCount'] as int;
      print('👥 チーム数変更: ${_state.teamCount} -> $teamCount');
      _state.setTeamCount(teamCount);
    }
  }

  void _removeClient(WebSocketChannel webSocket) {
    final wasConsole = _consoleClients.remove(webSocket);
    final wasViewer = _viewerClients.remove(webSocket);

    if (wasConsole) {
      _state.setConsoleConnections(_consoleClients.length);
      print('❌ Console クライアントが切断されました (残り: ${_consoleClients.length}台)');
    }
    if (wasViewer) {
      _state.setViewerConnections(_viewerClients.length);
      print('❌ Viewer クライアントが切断されました (残り: ${_viewerClients.length}台)');
    }
  }

  void _sendStateToClient(WebSocketChannel webSocket) {
    try {
      final state = {
        'type': 'state',
        'data': {
          'teamCount': _state.teamCount,
          'timer': _state.timerString,
          'timerState': _state.timerState.toString(),
          'timerPhase': _state.timerPhase.toString(),
          'timerColor': _state.timerColor.toString(),
          'soundEvent': _state.currentSoundEvent.toString(),
          'teams': _state.teams
              .map(
                (team) => {
                  'id': team.id,
                  'teamName': team.teamName,
                  'score': team.score,
                  'color': team.color,
                },
              )
              .toList(),
        },
      };
      webSocket.sink.add(jsonEncode(state));
    } catch (e) {
      print('❌ 状態送信エラー: $e');
    }
  }

  void broadcastState() {
    final deadClients = <WebSocketChannel>[];
    final totalClients = _consoleClients.length + _viewerClients.length;

    if (totalClients == 0) return; // クライアントがいない場合は送信しない

    for (final client in [..._consoleClients, ..._viewerClients]) {
      try {
        _sendStateToClient(client);
      } catch (e) {
        print('❌ ブロードキャストエラー: $e');
        deadClients.add(client);
      }
    }

    // 無効なクライアントを削除
    for (final client in deadClients) {
      _removeClient(client);
    }
  }

  Future<void> stop() async {
    print('🛑 WebSocketサーバーを停止しています...');

    try {
      // 全クライアントに切断通知
      for (final client in [..._consoleClients, ..._viewerClients]) {
        try {
          await client.sink.close();
        } catch (e) {
          print('⚠️ クライアント切断エラー: $e');
        }
      }

      await _server?.close();

      _consoleClients.clear();
      _viewerClients.clear();

      _state.setConsoleConnections(0);
      _state.setViewerConnections(0);

      print('✅ WebSocketサーバーが正常に停止されました');
      _serverAddress = null;
    } catch (e) {
      print('❌ サーバー停止エラー: $e');
    }
  }
}
