import 'dart:async';
import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase/supabase.dart';

/// Native Supabase Realtime Networking (v4.0.0)
/// Uses the EXACT same room-XXXX Broadcast & Presence wire protocol as the Web version
/// so iOS Native App, Android Native App, and Web browsers can play together seamlessly!
class LobbySeatInfo {
  final String clientId;
  final String name;
  bool online;
  final bool host;
  bool ready;

  LobbySeatInfo({
    required this.clientId,
    required this.name,
    this.online = true,
    this.host = false,
    this.ready = false,
  });

  Map<String, dynamic> toJson() => {
        'clientId': clientId,
        'name': name,
        'online': online,
        'host': host,
        'ready': ready,
      };

  factory LobbySeatInfo.fromJson(Map<String, dynamic> j) => LobbySeatInfo(
        clientId: (j['clientId'] as String?) ?? '',
        name: (j['name'] as String?) ?? '玩家',
        online: j['online'] != false,
        host: j['host'] == true,
        ready: j['ready'] == true,
      );
}

class NetworkCallbacks {
  final void Function(bool isHost, String roomCode)? onConnected;
  final void Function()? onChannelConnected;
  final void Function()? onChannelDisconnected;
  final void Function(int seconds)? onHostTemporaryGone;
  final void Function()? onHostRestored;
  final void Function()? onHostGone;
  final void Function(List<LobbySeatInfo?> seats, bool started)? onLobbyUpdate;
  final void Function(int seat)? onSeatAssigned;
  final void Function(Map<String, dynamic> snap)? onStateReceived;
  final void Function(List<int> hand, int? lastDrawn)? onHandReceived;
  final void Function(Map<String, dynamic> payload)? onGuestTurn;
  final void Function(Map<String, dynamic> payload)? onGuestClaim;
  final void Function(Map<String, dynamic> payload)? onGuestAction;
  final void Function(Map<String, dynamic> payload)? onGuestClaimAnswer;
  final void Function(Map<String, dynamic> payload)? onGuestBye;
  final void Function(int seat, bool isOnline, String name)? onPlayerOnlineChange;
  final int Function(String name, String clientId)? onGuestRejoin;
  final void Function(Map<String, dynamic> msg)? onChatReceived;
  final void Function()? onGameStarted;
  final void Function(String err)? onError;
  final void Function(String msg)? onToast;

  const NetworkCallbacks({
    this.onConnected,
    this.onChannelConnected,
    this.onChannelDisconnected,
    this.onHostTemporaryGone,
    this.onHostRestored,
    this.onHostGone,
    this.onLobbyUpdate,
    this.onSeatAssigned,
    this.onStateReceived,
    this.onHandReceived,
    this.onGuestTurn,
    this.onGuestClaim,
    this.onGuestAction,
    this.onGuestClaimAnswer,
    this.onGuestBye,
    this.onPlayerOnlineChange,
    this.onGuestRejoin,
    this.onChatReceived,
    this.onGameStarted,
    this.onError,
    this.onToast,
  });
}

class NetworkService {
  static const String _sbUrl = 'https://hlfnvlyouhsvwhufxxqu.supabase.co';
  static const String _sbKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImhsZm52bHlvdWhzdndodWZ4eHF1Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTExNzI5NDQsImV4cCI6MjEwNjc0ODk0NH0.k05JdhRfPDZYIe4ppkR8cUiXTIWJyrKQsMP5paiIvJg';
  static const String _codeChars = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  static const String webShareBaseUrl = 'https://qingtian6325-lang.github.io/mahjong/';

  SupabaseClient? _client;
  RealtimeChannel? _channel;
  NetworkCallbacks? _cb;

  String code = '';
  bool isHost = false;
  String myName = '玩家';
  String myId = '';
  int mySeat = -1;
  bool myReady = false;
  bool started = false;
  List<LobbySeatInfo?> seats = [null, null, null, null];
  Set<String> presenceKeys = {};
  bool _hostSeen = false;
  Timer? _hostGoneTimer;
  Timer? _joinRetryTimer;
  int _joinRetryCount = 0;

  bool get isConnected => _channel != null && code.isNotEmpty;

  /// Wraps outgoing broadcast payloads under `'payload'` so `realtime_client`
  /// emits `{type: 'broadcast', event: e, payload: data}` on the wire — byte-for-byte
  /// identical to `@supabase/supabase-js` on Web, while also preventing `realtime_client`
  /// from overwriting inner `'type'` fields (e.g. chat `'type': 'phrase'`).
  static Map<String, dynamic> wrapBroadcastPayload(Map<String, dynamic> data) {
    return {'payload': Map<String, dynamic>.from(data)};
  }

  /// Unwraps Supabase Realtime broadcast envelopes (`{type: 'broadcast', event: ..., payload: {...}}`)
  /// emitted by Web (`supabase-js`), Native v4.3.2+, or REST fallback, while remaining
  /// backwards-compatible with legacy flat payloads.
  static Map<String, dynamic> unwrapBroadcastPayload(Map<String, dynamic> raw) {
    dynamic current = raw;
    for (var depth = 0; depth < 3; depth++) {
      if (current is Map &&
          current['payload'] is Map &&
          (current['type'] == 'broadcast' || current.containsKey('event'))) {
        current = current['payload'];
      } else {
        break;
      }
    }
    return current is Map ? Map<String, dynamic>.from(current) : <String, dynamic>{};
  }

  void _stopJoinRetry() {
    _joinRetryTimer?.cancel();
    _joinRetryTimer = null;
    _joinRetryCount = 0;
  }

  void _startJoinRetry() {
    _stopJoinRetry();
    if (isHost || mySeat >= 0) return;
    _joinRetryTimer = Timer.periodic(const Duration(milliseconds: 1800), (_) {
      if (!isConnected || isHost || mySeat >= 0 || _joinRetryCount >= 15) {
        _stopJoinRetry();
        return;
      }
      _joinRetryCount++;
      send('join', {'clientId': myId, 'name': myName});
    });
  }

  static String genRoomCode() {
    final rnd = Random();
    return List.generate(4, (_) => _codeChars[rnd.nextInt(_codeChars.length)]).join();
  }

  static String getShareLink(String roomCode) => '$webShareBaseUrl?room=$roomCode';

  static String cleanName(String s) {
    final cleaned = s.replaceAll(RegExp(r"""[<>&"'\s]"""), '');
    return cleaned.length > 8 ? cleaned.substring(0, 8) : cleaned;
  }

  Future<String> getMyClientId() async {
    if (myId.isNotEmpty) return myId;
    try {
      final prefs = await SharedPreferences.getInstance();
      var saved = prefs.getString('mj_client_id');
      if (saved == null || saved.isEmpty) {
        final rnd = Random();
        saved = 'c_${rnd.nextInt(999999).toRadixString(36)}${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
        await prefs.setString('mj_client_id', saved);
      }
      myId = saved;
      return myId;
    } catch (_) {
      myId = 'c_${Random().nextInt(9999999).toRadixString(36)}';
      return myId;
    }
  }

  Future<void> connect(
    String roomCode, {
    required bool asHost,
    required String name,
    required NetworkCallbacks callbacks,
  }) async {
    await leave();

    final cid = await getMyClientId();
    code = roomCode.toUpperCase();
    isHost = asHost;
    myName = cleanName(name).isNotEmpty ? cleanName(name) : (asHost ? '房主' : '玩家');
    mySeat = asHost ? 0 : -1;
    myReady = asHost;
    started = false;
    seats = [null, null, null, null];
    presenceKeys = {};
    _hostSeen = false;
    _cb = callbacks;

    if (asHost) {
      seats[0] = LobbySeatInfo(clientId: cid, name: myName, online: true, host: true, ready: true);
    }

    try {
      _client = SupabaseClient(_sbUrl, _sbKey);
      final ch = _client!.channel(
        'room-$code',
        opts: RealtimeChannelConfig(self: false, key: cid),
      );
      _channel = ch;

      ch
          .onPresenceSync((_) => _onPresenceSync())
          .onBroadcast(event: 'join', callback: (raw) {
            if (isHost) _onHostJoin(unwrapBroadcastPayload(raw));
          })
          .onBroadcast(event: 'ready', callback: (raw) {
            if (isHost) _onHostGuestReady(unwrapBroadcastPayload(raw));
          })
          .onBroadcast(event: 'start-game', callback: (_) {
            if (!isHost) {
              started = true;
              _stopJoinRetry();
              _cb?.onGameStarted?.call();
            }
          })
          .onBroadcast(event: 'lobby', callback: (raw) {
            if (!isHost) {
              final p = unwrapBroadcastPayload(raw);
              final rawSeats = (p['seats'] as List? ?? []);
              seats = List.generate(4, (i) {
                if (i >= rawSeats.length || rawSeats[i] == null) return null;
                return LobbySeatInfo.fromJson(Map<String, dynamic>.from(rawSeats[i] as Map));
              });
              started = p['started'] == true;
              // Redundant seat recovery from lobby snapshot in case 'assign' arrived out-of-order
              if (mySeat < 0) {
                for (var i = 0; i < seats.length; i++) {
                  if (seats[i]?.clientId == myId) {
                    mySeat = i;
                    _stopJoinRetry();
                    _cb?.onSeatAssigned?.call(mySeat);
                    break;
                  }
                }
              }
              if (mySeat >= 0 && mySeat < seats.length && seats[mySeat] != null) {
                myReady = seats[mySeat]!.ready;
              }
              _cb?.onLobbyUpdate?.call(seats, started);
            }
          })
          .onBroadcast(event: 'assign', callback: (raw) {
            final p = unwrapBroadcastPayload(raw);
            if (!isHost && p['to'] == myId && p['seat'] is num) {
              final newSeat = (p['seat'] as num).toInt();
              final changed = mySeat != newSeat;
              mySeat = newSeat;
              _stopJoinRetry();
              if (changed) _cb?.onSeatAssigned?.call(mySeat);
            }
          })
          .onBroadcast(event: 'state', callback: (raw) {
            if (!isHost) {
              _stopJoinRetry();
              _cb?.onStateReceived?.call(unwrapBroadcastPayload(raw));
            }
          })
          .onBroadcast(event: 'hand', callback: (raw) {
            final p = unwrapBroadcastPayload(raw);
            if (!isHost && p['to'] == myId) {
              final h = (p['hand'] as List? ?? []).map((e) => (e as num).toInt()).toList();
              final ld = p['lastDrawn'] != null ? (p['lastDrawn'] as num).toInt() : null;
              _cb?.onHandReceived?.call(h, ld);
            }
          })
          .onBroadcast(event: 'turn', callback: (raw) {
            final p = unwrapBroadcastPayload(raw);
            if (!isHost && p['to'] == myId) _cb?.onGuestTurn?.call(p);
          })
          .onBroadcast(event: 'claim', callback: (raw) {
            final p = unwrapBroadcastPayload(raw);
            if (!isHost && p['to'] == myId) _cb?.onGuestClaim?.call(p);
          })
          .onBroadcast(event: 'action', callback: (raw) {
            if (isHost) _cb?.onGuestAction?.call(unwrapBroadcastPayload(raw));
          })
          .onBroadcast(event: 'claim-answer', callback: (raw) {
            if (isHost) _cb?.onGuestClaimAnswer?.call(unwrapBroadcastPayload(raw));
          })
          .onBroadcast(event: 'bye', callback: (raw) {
            if (isHost) _cb?.onGuestBye?.call(unwrapBroadcastPayload(raw));
          })
          .onBroadcast(event: 'chat', callback: (raw) {
            _cb?.onChatReceived?.call(unwrapBroadcastPayload(raw));
          })
          .onBroadcast(event: 'room-note', callback: (raw) {
            final p = unwrapBroadcastPayload(raw);
            if (!isHost && p['to'] == myId && p['text'] is String) {
              _cb?.onToast?.call(p['text'] as String);
            }
          })
          .subscribe((status, [error]) {
        if (status == RealtimeSubscribeStatus.subscribed) {
          ch.track({'name': myName, 'role': asHost ? 'host' : 'guest'});
          if (asHost) {
            broadcastLobby();
          } else {
            send('join', {'clientId': myId, 'name': myName});
            _startJoinRetry();
          }
          _cb?.onConnected?.call(asHost, code);
          _cb?.onChannelConnected?.call();
        } else if (status == RealtimeSubscribeStatus.channelError ||
            status == RealtimeSubscribeStatus.timedOut ||
            status == RealtimeSubscribeStatus.closed) {
          _cb?.onChannelDisconnected?.call();
        }
      });
    } catch (e) {
      _cb?.onError?.call('联机连接失败，请检查网络：$e');
    }
  }

  void send(String event, Map<String, dynamic> payload) {
    _channel?.sendBroadcastMessage(
      event: event,
      payload: wrapBroadcastPayload(payload),
    );
  }

  void sendChat(String type, String content, String senderName, int senderSeat) {
    if (!isConnected) return;
    send('chat', {
      'type': type,
      'content': content,
      'name': senderName,
      'seat': senderSeat,
      'time': DateTime.now().millisecondsSinceEpoch,
    });
  }

  void _onPresenceSync() {
    if (_channel == null) return;
    final states = _channel!.presenceState();
    final keys = <String>{};
    var hostHere = false;

    for (final s in states) {
      keys.add(s.key);
      for (final p in s.presences) {
        if (p.payload['role'] == 'host') hostHere = true;
      }
    }
    presenceKeys = keys;

    if (isHost) {
      var changed = false;
      for (var i = 1; i < 4; i++) {
        final s = seats[i];
        if (s == null) continue;
        final on = keys.contains(s.clientId);
        if (on == s.online) continue;
        s.online = on;
        changed = true;
        _cb?.onPlayerOnlineChange?.call(i, on, s.name);
      }
      if (changed) broadcastLobby();
    } else {
      if (hostHere) {
        final firstSight = !_hostSeen;
        _hostSeen = true;
        if (_hostGoneTimer != null) {
          _hostGoneTimer!.cancel();
          _hostGoneTimer = null;
          _cb?.onHostRestored?.call();
        }
        // If host just appeared and we haven't been seated yet, immediately send 'join'
        if (firstSight && mySeat < 0) {
          send('join', {'clientId': myId, 'name': myName});
        }
      } else if (_hostSeen && _hostGoneTimer == null) {
        _cb?.onHostTemporaryGone?.call(60);
        _hostGoneTimer = Timer(const Duration(seconds: 60), () {
          _hostGoneTimer = null;
          _hostSeen = false;
          _cb?.onHostGone?.call();
        });
      }
    }
  }

  void _onHostJoin(Map<String, dynamic> p) {
    final cid = p['clientId'] as String?;
    final rawName = p['name'] as String?;
    if (cid == null || rawName == null) return;
    final clean = cleanName(rawName).isNotEmpty ? cleanName(rawName) : '玩家';

    if (started && _cb?.onGuestRejoin != null) {
      final seat = _cb!.onGuestRejoin!(clean, cid);
      if (seat >= 0) {
        send('assign', {'to': cid, 'seat': seat});
        broadcastLobby();
        return;
      }
      send('room-note', {'to': cid, 'text': '这局游戏已经开始，座位不匹配'});
      return;
    }

    for (var i = 0; i < 4; i++) {
      final s = seats[i];
      if (s != null && s.clientId == cid) {
        s.online = true;
        send('assign', {'to': cid, 'seat': i});
        broadcastLobby();
        return;
      }
    }
    for (var j = 1; j < 4; j++) {
      final s2 = seats[j];
      if (s2 != null && s2.name == clean) {
        seats[j] = LobbySeatInfo(clientId: cid, name: clean, online: true, ready: s2.ready);
        send('assign', {'to': cid, 'seat': j});
        broadcastLobby();
        return;
      }
    }
    for (var k = 1; k < 4; k++) {
      if (seats[k] == null) {
        seats[k] = LobbySeatInfo(clientId: cid, name: clean, online: true, ready: false);
        send('assign', {'to': cid, 'seat': k});
        broadcastLobby();
        return;
      }
    }
    send('room-note', {'to': cid, 'text': '房间已满（4人），无法加入'});
  }

  void _onHostGuestReady(Map<String, dynamic> p) {
    final cid = p['clientId'] as String?;
    if (cid == null) return;
    for (var i = 1; i < 4; i++) {
      final s = seats[i];
      if (s != null && s.clientId == cid) {
        s.ready = p['ready'] == true;
        broadcastLobby();
        return;
      }
    }
  }

  void setMyReady(bool ready) {
    myReady = ready;
    if (isHost) {
      broadcastLobby();
    } else {
      send('ready', {'clientId': myId, 'seat': mySeat, 'ready': myReady});
    }
  }

  void broadcastStartGame() {
    if (!isHost) return;
    started = true;
    send('start-game', {'code': code, 'time': DateTime.now().millisecondsSinceEpoch});
    broadcastLobby();
  }

  void resetAllReady() {
    if (!isHost) return;
    for (var i = 1; i < 4; i++) {
      seats[i]?.ready = false;
    }
    broadcastLobby();
  }

  void broadcastLobby() {
    if (!isHost) return;
    final seatPayload = List.generate(4, (i) {
      final s = seats[i];
      if (s == null) return null;
      return {
        'name': s.name,
        'clientId': s.clientId,
        'online': i == 0 || presenceKeys.contains(s.clientId),
        'host': i == 0,
        'ready': i == 0 ? true : s.ready,
      };
    });
    send('lobby', {'code': code, 'started': started, 'seats': seatPayload});
    _cb?.onLobbyUpdate?.call(seats, started);
  }

  Future<void> leave() async {
    _stopJoinRetry();
    _hostGoneTimer?.cancel();
    _hostGoneTimer = null;
    if (!isHost && _channel != null && myId.isNotEmpty) {
      send('bye', {'from': myId});
    }
    try {
      await _channel?.untrack();
      if (_channel != null && _client != null) {
        await _client!.removeChannel(_channel!);
      }
    } catch (_) {}
    _channel = null;
    _client?.dispose();
    _client = null;
    code = '';
    mySeat = -1;
    myReady = false;
    started = false;
    seats = [null, null, null, null];
  }
}
