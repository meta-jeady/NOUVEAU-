import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:shared_preferences/shared_preferences.dart';

/// Nom exact du mode "VLess • Websocket SSL/TLS • Proxy -> Target"
const String kModeVlessWsProxy =
    'VLess • Websocket SSL/TLS • Proxy -> Target';

/// Modèle contenant les paramètres du mode VLess WebSocket Proxy -> Target.
class VlessWsProxyConfig {
  final String targetServer;
  final String uuid;
  final String path;
  final String sni;
  final String headerHost;
  final String proxy;
  final String payload;
  /// Désactivé par défaut pour vérifier strictement les certificats TLS.
  /// Activé uniquement si le profil utilisateur le demande explicitement (`allowInsecure=1`).
  final bool allowInsecureTls;

  const VlessWsProxyConfig({
    this.targetServer = '',
    this.uuid = '',
    this.path = '',
    this.sni = '',
    this.headerHost = '',
    this.proxy = '',
    this.payload = '',
    this.allowInsecureTls = false,
  });

  static const String _prefTargetServer = 'vwp_target_server';
  static const String _prefUuid = 'vwp_uuid';
  static const String _prefPath = 'vwp_path';
  static const String _prefSni = 'vwp_sni';
  static const String _prefHeaderHost = 'vwp_header_host';
  static const String _prefProxy = 'vwp_proxy';
  static const String _prefPayload = 'vwp_payload';
  static const String _prefAllowInsecureTls = 'vwp_allow_insecure_tls';

  static const String uriScheme = 'vless-proxy://';
  static const int maxConfigLength = 65536;

  // Aucune donnée opérateur, IP proxy, UUID ou SNI privé n'est codé en dur.
  static const String defaultTargetServer = '';
  static const String defaultUuid = '';
  static const String defaultPath = '/';
  static const String defaultSni = '';
  static const String defaultHeaderHost = '';
  static const String defaultProxy = '';
  static const String defaultPayloadTemplate =
      'CONNECT [host_port] HTTP/1.1[crlf]Host: [host_port][crlf][crlf]';

  static const VlessWsProxyConfig defaultPreset = VlessWsProxyConfig();

  static bool isProxyUri(String raw) =>
      raw.trim().toLowerCase().startsWith(uriScheme);

  /// Encode la configuration Proxy -> Target en URI compacte `vless-proxy://...`
  /// stockable directement dans `vpn_clients.vlessConfig` sur Firestore.
  String toUri({String remark = 'VLess-WS-Proxy'}) {
    final target = parsedTarget;
    final cleanTarget = target != null
        ? '${target.host}:${target.port}'
        : targetServer.trim();
    final qp = <String, String>{
      'path': normalizedPath,
      'sni': effectiveSni,
      'host': effectiveHeaderHost,
      'proxy': proxy.trim(),
      'payload': payload.trim().isEmpty ? defaultPayloadTemplate : payload,
      if (allowInsecureTls) 'allowInsecure': '1',
    };
    final query = qp.entries
        .map((e) =>
            '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    final safeRemark = Uri.encodeComponent(remark.trim().isEmpty ? 'VLess-WS-Proxy' : remark.trim());
    return '$uriScheme${Uri.encodeComponent(uuid.trim())}@$cleanTarget?$query#$safeRemark';
  }

  /// Parse une URI `vless-proxy://uuid@target:port?path=...&sni=...&host=...&proxy=...&payload=...#tag`.
  static VlessWsProxyConfig? fromUri(String raw) {
    final trimmed = raw.trim();
    if (trimmed.length > maxConfigLength || !isProxyUri(trimmed)) return null;
    try {
      final body = trimmed.substring(uriScheme.length);
      final hashIdx = body.indexOf('#');
      final beforeHash = hashIdx >= 0 ? body.substring(0, hashIdx) : body;
      final qIdx = beforeHash.indexOf('?');
      final authority = qIdx >= 0 ? beforeHash.substring(0, qIdx) : beforeHash;
      final rawQuery = qIdx >= 0 ? beforeHash.substring(qIdx + 1) : '';
      final atIdx = authority.lastIndexOf('@');
      if (atIdx < 0) return null;

      final uuid = Uri.decodeComponent(authority.substring(0, atIdx)).trim();
      final targetServer =
          authority.substring(atIdx + 1).replaceAll(RegExp(r'/+$'), '').trim();
      if (uuid.isEmpty || targetServer.isEmpty) return null;

      final params = <String, String>{};
      if (rawQuery.isNotEmpty) {
        for (final pair in rawQuery.split('&')) {
          if (pair.isEmpty) continue;
          final eqIdx = pair.indexOf('=');
          final k = (eqIdx >= 0 ? pair.substring(0, eqIdx) : pair)
              .trim()
              .toLowerCase();
          final v = eqIdx >= 0 ? pair.substring(eqIdx + 1) : '';
          if (k.isNotEmpty) {
            params[k] = Uri.decodeQueryComponent(v);
          }
        }
      }

      final allowRaw = (params['allowinsecure'] ?? '').trim().toLowerCase();
      final allowInsecureTls = allowRaw == '1' || allowRaw == 'true';

      return VlessWsProxyConfig(
        targetServer: targetServer,
        uuid: uuid,
        path: (params['path'] ?? defaultPath).trim(),
        sni: (params['sni'] ?? defaultSni).trim(),
        headerHost: (params['host'] ?? params['headerhost'] ?? defaultHeaderHost)
            .trim(),
        proxy: (params['proxy'] ?? defaultProxy).trim(),
        payload: (params['payload'] ?? '').isNotEmpty
            ? params['payload']!
            : defaultPayloadTemplate,
        allowInsecureTls: allowInsecureTls,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<VlessWsProxyConfig> loadFromPrefs() async {
    final p = await SharedPreferences.getInstance();
    return VlessWsProxyConfig(
      targetServer: p.getString(_prefTargetServer) ?? '',
      uuid: p.getString(_prefUuid) ?? '',
      path: p.getString(_prefPath) ?? '',
      sni: p.getString(_prefSni) ?? '',
      headerHost: p.getString(_prefHeaderHost) ?? '',
      proxy: p.getString(_prefProxy) ?? '',
      payload: p.getString(_prefPayload) ?? '',
      allowInsecureTls: p.getBool(_prefAllowInsecureTls) ?? false,
    );
  }

  Future<void> saveToPrefs() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_prefTargetServer, targetServer.trim());
    await p.setString(_prefUuid, uuid.trim());
    await p.setString(_prefPath, path.trim());
    await p.setString(_prefSni, sni.trim());
    await p.setString(_prefHeaderHost, headerHost.trim());
    await p.setString(_prefProxy, proxy.trim());
    await p.setString(_prefPayload, payload);
    await p.setBool(_prefAllowInsecureTls, allowInsecureTls);
  }

  static Future<void> clearPrefs() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_prefTargetServer);
    await p.remove(_prefUuid);
    await p.remove(_prefPath);
    await p.remove(_prefSni);
    await p.remove(_prefHeaderHost);
    await p.remove(_prefProxy);
    await p.remove(_prefPayload);
    await p.remove(_prefAllowInsecureTls);
  }

  /// Normalise un chemin WebSocket (assure le `/` initial).
  String get normalizedPath {
    final p = path.trim();
    if (p.isEmpty) return '/';
    return p.startsWith('/') ? p : '/$p';
  }

  /// Parse "host:port" en supportant IPv6 `[::1]:443`.
  static ({String host, int port})? parseHostPort(
    String raw, {
    required int defaultPort,
  }) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    if (trimmed.startsWith('[')) {
      final closeIdx = trimmed.indexOf(']');
      if (closeIdx <= 1) return null;
      final host = trimmed.substring(1, closeIdx).trim();
      final rest = trimmed.substring(closeIdx + 1).trim();
      int port = defaultPort;
      if (rest.startsWith(':') && rest.length > 1) {
        final parsed = int.tryParse(rest.substring(1).trim());
        if (parsed == null || parsed <= 0 || parsed > 65535) return null;
        port = parsed;
      }
      if (host.isEmpty) return null;
      return (host: host, port: port);
    }

    final colonIdx = trimmed.lastIndexOf(':');
    if (colonIdx > 0 && colonIdx == trimmed.indexOf(':')) {
      final host = trimmed.substring(0, colonIdx).trim();
      final portStr = trimmed.substring(colonIdx + 1).trim();
      final port = int.tryParse(portStr);
      if (host.isEmpty || port == null || port <= 0 || port > 65535) {
        return null;
      }
      return (host: host, port: port);
    }

    return (host: trimmed, port: defaultPort);
  }

  ({String host, int port})? get parsedTarget =>
      parseHostPort(targetServer, defaultPort: 443);

  ({String host, int port})? get parsedProxy =>
      parseHostPort(proxy, defaultPort: 8080);

  String get effectiveSni {
    final s = sni.trim();
    if (s.isNotEmpty) return s;
    return parsedTarget?.host ?? '';
  }

  String get effectiveHeaderHost {
    final h = headerHost.trim();
    if (h.isNotEmpty) return h;
    return effectiveSni;
  }

  /// Remplace les marqueurs DarkTunnel du payload personnalisé :
  /// [host_port], [host], [port], [crlf]=\r\n, [lfcr]=\n\r, [lf]=\n, [cr]=\r,
  /// [protocol]=HTTP/1.1, [method]=CONNECT, [ua]=user-agent par défaut.
  String buildExpandedPayload({required String host, required int port}) {
    final template =
        payload.trim().isEmpty ? defaultPayloadTemplate : payload;
    return template
        .replaceAll('[netData]', 'CONNECT $host:$port HTTP/1.1')
        .replaceAll('[real_raw]', 'CONNECT $host:$port HTTP/1.1\r\nHost: $host:$port\r\n\r\n')
        .replaceAll('[raw]', 'CONNECT $host:$port HTTP/1.1\r\nHost: $host:$port\r\n\r\n')
        .replaceAll('[method]', 'CONNECT')
        .replaceAll('[host_port]', '$host:$port')
        .replaceAll('[host]', host)
        .replaceAll('[port]', '$port')
        .replaceAll('[protocol]', 'HTTP/1.1')
        .replaceAll('[ua]', 'Mozilla/5.0 (Linux; Android 13; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36')
        .replaceAll('[lfcr]', '\n\r')
        .replaceAll('[crlf]', '\r\n')
        .replaceAll('[lf]', '\n')
        .replaceAll('[cr]', '\r');
  }

  /// Découpe un payload contenant `[split]`, `[instant_split]` ou `[delay_split]`
  /// comme DarkTunnel afin de contourner les filtres DPI opérateurs.
  List<({String chunk, Duration delayAfter})> buildPayloadChunks({
    required String host,
    required int port,
  }) {
    final expanded = buildExpandedPayload(host: host, port: port);
    final markerRegex = RegExp(
      r'\[(delay_split|instant_split|split)\]',
      caseSensitive: false,
    );
    final matches = markerRegex.allMatches(expanded).toList();
    if (matches.isEmpty) {
      return [(chunk: expanded, delayAfter: Duration.zero)];
    }

    final chunks = <({String chunk, Duration delayAfter})>[];
    int cursor = 0;
    for (final m in matches) {
      final piece = expanded.substring(cursor, m.start);
      final tag = (m.group(1) ?? 'split').toLowerCase();
      final delay = tag == 'delay_split'
          ? const Duration(milliseconds: 350)
          : tag == 'split'
              ? const Duration(milliseconds: 120)
              : const Duration(milliseconds: 20);
      if (piece.isNotEmpty) {
        chunks.add((chunk: piece, delayAfter: delay));
      }
      cursor = m.end;
    }
    if (cursor < expanded.length) {
      final tail = expanded.substring(cursor);
      if (tail.isNotEmpty) {
        chunks.add((chunk: tail, delayAfter: Duration.zero));
      }
    }
    return chunks.isEmpty
        ? [(chunk: expanded, delayAfter: Duration.zero)]
        : chunks;
  }

  /// Valide la présence et le format des champs indispensables.
  String? validate() {
    if (parsedTarget == null) {
      return 'Champ "target server" invalide (format attendu : hote:port)';
    }
    if (uuid.trim().isEmpty) {
      return 'Champ "uuid" requis';
    }
    if (parsedProxy == null) {
      return 'Champ "proxy" invalide (format attendu : ip_ou_hote:port)';
    }
    if (payload.length > 8192) {
      return 'Champ "payload" trop volumineux (> 8 Ko)';
    }
    return null;
  }
}

/// Service dédié au mode "VLess • Websocket SSL/TLS • Proxy -> Target".
///
/// Utilise `RawSocket` + `RawSecureSocket.secure(..., subscription: sub)` pour
/// effectuer un véritable upgrade TLS sur le MÊME socket TCP après lecture de
/// la réponse `HTTP 200` (sans jamais fermer ni sur-lire le flux TCP).
class _ActiveRelayEntry {
  final void Function() forceClose;
  DateTime lastActivity = DateTime.now();

  _ActiveRelayEntry(this.forceClose);
}

class VlessWsProxyService {
  VlessWsProxyService._();
  static final VlessWsProxyService instance = VlessWsProxyService._();

  ServerSocket? _localRelay;
  Timer? _pingTimer;
  Timer? _watchdogTimer;
  bool _isRunning = false;
  int? _localRelayPort;
  int _localHttpPort = 10809;
  int _localSocksPort = 10808;
  final Set<Socket> _activeClientSockets = <Socket>{};
  final Set<RawSocket> _activeUpstreamSockets = <RawSocket>{};
  final List<_ActiveRelayEntry> _activeRelays = <_ActiveRelayEntry>[];
  void Function(String message)? _onLog;
  void Function(String reason)? _onConnectionLost;
  DateTime? _lastRelayErrorAt;
  bool _pingInFlight = false;
  int _consecutivePingFailures = 0;
  DateTime _rateLimitUntil = DateTime.fromMillisecondsSinceEpoch(0);
  bool _connectionLostNotified = false;

  // Cache DNS pour éviter une résolution à chaque nouveau relais TCP
  String? _cachedProxyHost;
  InternetAddress? _cachedProxyAddress;
  DateTime? _cachedProxyAt;
  static const Duration _dnsCacheTtl = Duration(minutes: 5);

  // Socket TLS pré-établi lors de prepareAndStart() afin d'être réutilisé
  // immédiatement par la première connexion Xray (uniquement s'il est récent).
  RawSecureSocket? _preWarmedTls;
  StreamSubscription<RawSocketEvent>? _preWarmedSub;
  DateTime? _preWarmedAt;
  bool _preWarmedClosed = false;
  final BytesBuilder _preWarmedEarlyBytes = BytesBuilder(copy: false);
  DateTime _lastAnyDataAt = DateTime.fromMillisecondsSinceEpoch(0);

  static const Duration _preWarmedMaxAge = Duration(seconds: 4);
  static const int _maxConcurrentRelays = 128;
  static const Duration _minEvictIdle = Duration(seconds: 10);
  static const Duration _relayIdleTimeout = Duration(seconds: 75);
  static const int _maxPendingWriteBytes = 1024 * 1024;
  static const int _maxConsecutivePingFailuresBeforeReconnect = 6;
  static const Duration _activeTrafficGraceWindow = Duration(seconds: 30);
  static const Duration _streamConnectTimeout = Duration(seconds: 15);
  static const int _maxStreamConnectAttempts = 4;

  bool get isRunning => _isRunning;
  int? get localRelayPort => _localRelayPort;
  int get localHttpPort => _localHttpPort;
  int get localSocksPort => _localSocksPort;

  void _logRelayError(
    String message, {
    Duration minInterval = const Duration(seconds: 3),
  }) {
    final cb = _onLog;
    if (cb == null) return;
    final now = DateTime.now();
    if (_lastRelayErrorAt != null &&
        now.difference(_lastRelayErrorAt!) < minInterval) {
      return;
    }
    _lastRelayErrorAt = now;
    cb(message);
  }

  /// Ferme les relais inactifs pour libérer les slots côté proxy (anti-zombie).
  int _purgeIdleRelays(Duration maxIdle) {
    final now = DateTime.now();
    final stale = _activeRelays
        .where((e) => now.difference(e.lastActivity) >= maxIdle)
        .toList(growable: false);
    for (final entry in stale) {
      entry.forceClose();
    }
    return stale.length;
  }

  void _startWatchdog() {
    _watchdogTimer?.cancel();
    _watchdogTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!_isRunning) return;
      _purgeIdleRelays(_relayIdleTimeout);
    });
  }

  /// Résout l'adresse IP du proxy une seule fois (TTL 5 min) pour un débit
  /// instantané sur chaque nouveau socket TCP.
  Future<Object> _resolveProxyTarget(String host) async {
    final trimmed = host.trim();
    final parsedIp = InternetAddress.tryParse(trimmed);
    if (parsedIp != null) return parsedIp;

    final now = DateTime.now();
    if (_cachedProxyHost == trimmed &&
        _cachedProxyAddress != null &&
        _cachedProxyAt != null &&
        now.difference(_cachedProxyAt!) < _dnsCacheTtl) {
      return _cachedProxyAddress!;
    }
    try {
      final results = await InternetAddress.lookup(trimmed)
          .timeout(const Duration(seconds: 5));
      if (results.isNotEmpty) {
        final ipv4 = results.firstWhere(
          (a) => a.type == InternetAddressType.IPv4,
          orElse: () => results.first,
        );
        _cachedProxyHost = trimmed;
        _cachedProxyAddress = ipv4;
        _cachedProxyAt = now;
        return ipv4;
      }
    } catch (_) {}
    return trimmed;
  }

  void _invalidateProxyDnsCache() {
    _cachedProxyHost = null;
    _cachedProxyAddress = null;
    _cachedProxyAt = null;
  }

  /// Attend uniquement si le proxy a renvoyé `HTTP 429` récemment.
  /// En régime normal, les connexions parallèles partent immédiatement
  /// (même réactivité que DarkTunnel).
  Future<void> _waitRateLimitCooldownIfNeeded() async {
    final now = DateTime.now();
    if (now.isBefore(_rateLimitUntil)) {
      await Future<void>.delayed(_rateLimitUntil.difference(now));
    }
  }

  /// Établit la chaîne TCP -> Payload -> 200 OK -> TLS(SNI) -> WS -> VLESS,
  /// démarre le relais local et retourne la configuration JSON Xray à passer
  /// à `v2ray.startV2Ray(...)` pour le branchement sur le TUN existant.
  Future<String> prepareAndStart({
    required VlessWsProxyConfig config,
    required void Function(String message) onLog,
    void Function(String reason)? onConnectionLost,
    String dnsServer = '1.1.1.1',
    bool blockUdp443 = true,
    int preferredHttpPort = 10809,
    int preferredSocksPort = 10808,
    Duration connectTimeout = const Duration(seconds: 15),
  }) async {
    await stop();
    _onLog = onLog;
    _onConnectionLost = onConnectionLost;
    _connectionLostNotified = false;
    _lastRelayErrorAt = null;
    _pingInFlight = false;
    _consecutivePingFailures = 0;
    _rateLimitUntil = DateTime.fromMillisecondsSinceEpoch(0);
    _lastAnyDataAt = DateTime.now();

    final validationError = config.validate();
    if (validationError != null) {
      throw Exception(validationError);
    }

    final target = config.parsedTarget!;
    final proxy = config.parsedProxy!;
    final sni = config.effectiveSni;
    final headerHost = config.effectiveHeaderHost;
    final wsPath = config.normalizedPath;
    final cleanUuid = config.uuid.trim();

    // 1. Pré-chauffe rapide (non bloquante comme DarkTunnel) : si le serveur
    //    est lent ou renvoie un timeout temporaire, on démarre quand même le
    //    relais local et le TUN VPN afin que les connexions passent dès que
    //    le serveur répond.
    RawSocket? probeRaw;
    RawSecureSocket? probeTls;
    final Duration softProbeTimeout =
        connectTimeout > const Duration(seconds: 6)
            ? const Duration(seconds: 6)
            : connectTimeout;
    try {
      onLog('Connexion au serveur...');
      final resolvedProxy = await _resolveProxyTarget(proxy.host);
      probeRaw = await RawSocket.connect(
        resolvedProxy,
        proxy.port,
        timeout: softProbeTimeout,
      );
      try {
        probeRaw.setOption(SocketOption.tcpNoDelay, true);
      } catch (_) {}

      await _sendPayloadChunks(
        probeRaw,
        config,
        target.host,
        target.port,
        timeout: softProbeTimeout,
      );

      final effectiveTlsSni = sni.isNotEmpty
          ? sni
          : (headerHost.isNotEmpty ? headerHost : target.host);
      final upgraded = await _waitForHttp200AndUpgradeTls(
        rawSocket: probeRaw,
        sni: effectiveTlsSni,
        allowInsecureTls: config.allowInsecureTls,
        timeout: softProbeTimeout,
      );
      probeRaw = null; // Désormais géré par probeTls
      probeTls = upgraded.tlsSocket;
      onLog('Tunnel chiffré prêt');
    } catch (e) {
      if (e is SocketException) {
        _invalidateProxyDnsCache();
      }
      try {
        probeTls?.shutdown(SocketDirection.both);
        probeTls?.close();
      } catch (_) {}
      try {
        probeRaw?.shutdown(SocketDirection.both);
        probeRaw?.close();
      } catch (_) {}
      probeTls = null;
      probeRaw = null;
      final errMsg = e.toString();
      if (_isHardProxyRejection(errMsg)) {
        // Ne pas démarrer un faux tunnel "CONNECTÉ" si le proxy refuse
        // explicitement (ex: HTTP 302 Found / portail captif / 403 / 407).
        rethrow;
      }
      // Mode résilient DarkTunnel : même en cas de timeout initial, on garde
      // le VPN actif et chaque flux Xray se reconnectera automatiquement.
      if (errMsg.toLowerCase().contains('timeout')) {
        onLog('Connexion timeout — tunnel maintenu actif, reconnexion en cours...');
      } else {
        onLog('Serveur lent — maintien du tunnel actif...');
      }
    }

    // Conserve ce socket TLS uniquement s'il a réussi et reste frais (< 4s).
    _preWarmedClosed = false;
    _preWarmedEarlyBytes.clear();
    _preWarmedTls = null;
    _preWarmedSub = null;
    _preWarmedAt = null;
    if (probeTls != null) {
      final warmedTls = probeTls;
      _preWarmedTls = warmedTls;
      _preWarmedAt = DateTime.now();
      _activeUpstreamSockets.add(warmedTls);
      _preWarmedSub = warmedTls.listen(
        (RawSocketEvent event) {
          if (event == RawSocketEvent.read) {
            while (true) {
              final chunk = warmedTls.read();
              if (chunk == null || chunk.isEmpty) break;
              _preWarmedEarlyBytes.add(chunk);
            }
          } else if (event == RawSocketEvent.readClosed ||
              event == RawSocketEvent.closed) {
            _preWarmedClosed = true;
          }
        },
        onError: (_) => _preWarmedClosed = true,
        onDone: () => _preWarmedClosed = true,
        cancelOnError: true,
      );
    }

    // 2. Relais TCP loopback branché directement sous Xray/V2Ray (WS + VLESS + TUN).
    _localRelay = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    _localRelayPort = _localRelay!.port;
    _localHttpPort = preferredHttpPort;
    _localSocksPort = preferredSocksPort;
    _isRunning = true;

    _localRelay!.listen(
      (Socket clientSocket) {
        unawaited(_handleLocalClient(clientSocket, config, target, proxy, sni));
      },
      onError: (_) {},
      cancelOnError: false,
    );
    _startWatchdog();

    // 3. Génère la configuration Xray optimisée pointant vers le relais local
    return buildLocalXrayConfig(
      relayPort: _localRelayPort!,
      uuid: cleanUuid,
      path: wsPath,
      headerHost: headerHost,
      httpPort: _localHttpPort,
      socksPort: _localSocksPort,
      proxyHost: proxy.host,
      dnsServer: dnsServer,
      blockUdp443: blockUdp443,
    );
  }

  /// Construit la configuration JSON Xray optimisée haute vitesse
  /// (buffers 512 KB, TCP NoDelay, blocage QUIC UDP 443 configurable, DNS en cache).
  String buildLocalXrayConfig({
    required int relayPort,
    required String uuid,
    required String path,
    required String headerHost,
    int httpPort = 10809,
    int socksPort = 10808,
    String? proxyHost,
    String dnsServer = '1.1.1.1',
    bool blockUdp443 = true,
  }) {
    final directIps = <String>[
      '127.0.0.0/8',
      '10.0.0.0/8',
      '172.16.0.0/12',
      '192.168.0.0/16',
      '::1/128',
    ];
    final cleanProxy = proxyHost?.trim();
    if (cleanProxy != null && cleanProxy.isNotEmpty) {
      final parsedIp = InternetAddress.tryParse(cleanProxy);
      if (parsedIp != null) {
        final suffix = parsedIp.type == InternetAddressType.IPv6 ? '/128' : '/32';
        directIps.add('${parsedIp.address}$suffix');
      }
    }
    if (_cachedProxyAddress != null) {
      final suffix =
          _cachedProxyAddress!.type == InternetAddressType.IPv6 ? '/128' : '/32';
      final cachedCidr = '${_cachedProxyAddress!.address}$suffix';
      if (!directIps.contains(cachedCidr)) {
        directIps.add(cachedCidr);
      }
    }

    final dnsList = <String>[
      if (dnsServer.trim().isNotEmpty) dnsServer.trim(),
      '1.1.1.1',
      '8.8.8.8',
    ].toSet().toList();

    final cfg = <String, dynamic>{
      'log': {'loglevel': 'warning'},
      'policy': {
        'levels': {
          '0': {
            'handshake': 15,
            'connIdle': 300,
            'uplinkOnly': 5,
            'downlinkOnly': 5,
            'bufferSize': 512,
          },
        },
      },
      'dns': {
        'queryStrategy': 'UseIPv4',
        'disableCache': false,
        'servers': dnsList,
      },
      'inbounds': [
        {
          'tag': 'socks-in',
          'port': socksPort,
          'listen': '127.0.0.1',
          'protocol': 'socks',
          'settings': {'auth': 'noauth', 'udp': true},
          'sniffing': {
            'enabled': true,
            'destOverride': ['http', 'tls', 'quic'],
            'routeOnly': true,
          },
        },
        {
          'tag': 'http-hotspot',
          'port': httpPort,
          'listen': '127.0.0.1',
          'protocol': 'http',
          'settings': {'allowTransparent': false},
          'sniffing': {
            'enabled': true,
            'destOverride': ['http', 'tls', 'quic'],
            'routeOnly': true,
          },
        },
      ],
      'outbounds': [
        {
          'tag': 'proxy',
          'protocol': 'vless',
          'settings': {
            'vnext': [
              {
                'address': '127.0.0.1',
                'port': relayPort,
                'users': [
                  {
                    'id': uuid,
                    'encryption': 'none',
                  },
                ],
              },
            ],
          },
          'streamSettings': {
            'network': 'ws',
            'security': 'none',
            'sockopt': {
              'tcpNoDelay': true,
              'tcpKeepAliveInterval': 10,
              'tcpFastOpen': false,
            },
            'wsSettings': {
              'path': path,
              'headers': {
                'Host': headerHost,
                'User-Agent':
                    'Mozilla/5.0 (Linux; Android 13; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
              },
            },
          },
        },
        {
          'tag': 'direct',
          'protocol': 'freedom',
          'settings': {'domainStrategy': 'UseIPv4'},
        },
        {
          'tag': 'block',
          'protocol': 'blackhole',
          'settings': {},
        },
      ],
      'routing': {
        'domainStrategy': 'AsIs',
        'rules': [
          if (blockUdp443)
            {
              'type': 'field',
              'network': 'udp',
              'port': '443',
              'outboundTag': 'block',
            },
          {
            'type': 'field',
            'ip': directIps,
            'outboundTag': 'direct',
          },
        ],
      },
    };
    return jsonEncode(cfg);
  }

  /// Démarre le HTTP Ping périodique tolérant (façon DarkTunnel) :
  /// ne coupe JAMAIS un tunnel qui transfère encore du trafic réel et loggue
  /// simplement « Connexion timeout » sur les serveurs lents.
  void startHttpPing({
    required void Function(String message) onLog,
    void Function(String reason)? onConnectionLost,
    String pingUrl = 'http://connectivitycheck.gstatic.com/generate_204',
  }) {
    if (onConnectionLost != null) {
      _onConnectionLost = onConnectionLost;
    }
    _pingTimer?.cancel();
    _consecutivePingFailures = 0;
    _connectionLostNotified = false;
    _pingTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      if (!_isRunning) return;
      unawaited(_executeSingleHttpPing(onLog: onLog, pingUrl: pingUrl));
    });
  }

  Future<void> _executeSingleHttpPing({
    required void Function(String message) onLog,
    required String pingUrl,
  }) async {
    if (_pingInFlight || !_isRunning) return;
    _pingInFlight = true;
    final sw = Stopwatch()..start();
    HttpClient? client;
    try {
      client = HttpClient();
      client.connectionTimeout = const Duration(seconds: 10);
      client.findProxy = (_) => 'PROXY 127.0.0.1:$_localHttpPort';
      final req = await client.getUrl(Uri.parse(pingUrl)).timeout(
            const Duration(seconds: 10),
          );
      req.headers.set(HttpHeaders.connectionHeader, 'close');
      final resp = await req.close().timeout(const Duration(seconds: 10));
      await resp.drain<void>();
      sw.stop();
      _consecutivePingFailures = 0;
      _connectionLostNotified = false;
      _lastAnyDataAt = DateTime.now();
      if (_isRunning) {
        onLog('Ping: ${sw.elapsedMilliseconds} ms');
      }
    } catch (_) {
      sw.stop();
      if (!_isRunning) return;
      // Si du trafic réel passe encore à travers un relais, on ignore le timeout
      // du ping exactement comme DarkTunnel (ne jamais couper un tunnel vivant).
      if (DateTime.now().difference(_lastAnyDataAt) < _activeTrafficGraceWindow) {
        _consecutivePingFailures = 0;
        _connectionLostNotified = false;
        return;
      }
      _consecutivePingFailures++;
      _logRelayError('Connexion timeout (tunnel maintenu actif)');
      if (_consecutivePingFailures == 2) {
        final closedCount = _purgeIdleRelays(const Duration(seconds: 25));
        if (closedCount > 0) {
          onLog('Auto-récupération : $closedCount connexion(s) inactive(s) libérée(s)');
        }
      } else if (_consecutivePingFailures >= _maxConsecutivePingFailuresBeforeReconnect &&
          !_connectionLostNotified) {
        _connectionLostNotified = true;
        final cb = _onConnectionLost;
        if (cb != null) {
          cb('Connexion timeout prolongée ($_consecutivePingFailures échecs sans trafic)');
        }
      }
    } finally {
      try {
        client?.close(force: true);
      } catch (_) {}
      _pingInFlight = false;
    }
  }

  /// Relaye chaque connexion locale Xray à travers :
  /// RawSocket TCP Proxy -> Payload personnalisé -> HTTP 200 -> RawSecureSocket(SNI).
  Future<void> _handleLocalClient(
    Socket clientSocket,
    VlessWsProxyConfig config,
    ({String host, int port}) target,
    ({String host, int port}) proxy,
    String sni,
  ) async {
    _activeClientSockets.add(clientSocket);
    RawSocket? rawUpstream;
    RawSecureSocket? tlsUpstream;
    StreamSubscription<Uint8List>? clientSub;
    StreamSubscription<RawSocketEvent>? tlsSub;
    Timer? writeStallTimer;
    bool closed = false;
    late final _ActiveRelayEntry relayEntry;

    void cleanup({bool graceful = false}) {
      if (closed) return;
      closed = true;
      writeStallTimer?.cancel();
      writeStallTimer = null;
      _activeRelays.remove(relayEntry);
      clientSub?.cancel();
      tlsSub?.cancel();
      _activeClientSockets.remove(clientSocket);
      final tls = tlsUpstream;
      if (tls != null) {
        _activeUpstreamSockets.remove(tls);
        try {
          tls.shutdown(SocketDirection.both);
          tls.close();
        } catch (_) {}
      }
      final raw = rawUpstream;
      if (raw != null) {
        _activeUpstreamSockets.remove(raw);
        try {
          raw.shutdown(SocketDirection.both);
          raw.close();
        } catch (_) {}
      }
      try {
        if (graceful) {
          clientSocket.close();
        } else {
          clientSocket.destroy();
        }
      } catch (_) {}
    }

    relayEntry = _ActiveRelayEntry(() => cleanup());
    // Libère uniquement les relais réellement inactifs (>= 10s), sans jamais
    // couper une connexion active qui transfère du trafic.
    if (_activeRelays.length >= _maxConcurrentRelays) {
      final now = DateTime.now();
      final idleEntries = _activeRelays
          .where((e) => now.difference(e.lastActivity) >= _minEvictIdle)
          .toList()
        ..sort((a, b) => a.lastActivity.compareTo(b.lastActivity));
      if (idleEntries.isNotEmpty) {
        idleEntries.first.forceClose();
      }
    }
    _activeRelays.add(relayEntry);

    try {
      try {
        clientSocket.setOption(SocketOption.tcpNoDelay, true);
      } catch (_) {}
      unawaited(clientSocket.done.catchError((_) {}));

      // 1) Réutilise le socket TLS pré-établi si disponible et encore vivant
      RawSecureSocket? establishedTls;
      StreamSubscription<RawSocketEvent>? reusedSub;
      Uint8List? earlyServerBytes;

      if (_preWarmedTls != null) {
        final candidateTls = _preWarmedTls!;
        final candidateSub = _preWarmedSub;
        final warmedAt = _preWarmedAt;
        final wasClosed = _preWarmedClosed;
        final isFresh = warmedAt != null &&
            DateTime.now().difference(warmedAt) < _preWarmedMaxAge;
        final early = _preWarmedEarlyBytes.takeBytes();
        _preWarmedTls = null;
        _preWarmedSub = null;
        _preWarmedAt = null;
        _preWarmedClosed = false;
        if (!wasClosed && isFresh && candidateSub != null) {
          establishedTls = candidateTls;
          reusedSub = candidateSub;
          if (early.isNotEmpty) earlyServerBytes = early;
          final now = DateTime.now();
          relayEntry.lastActivity = now;
          _lastAnyDataAt = now;
        } else {
          _activeUpstreamSockets.remove(candidateTls);
          try {
            await candidateSub?.cancel();
          } catch (_) {}
          try {
            candidateTls.shutdown(SocketDirection.both);
            candidateTls.close();
          } catch (_) {}
        }
      }

      // 2) Sinon ouvre une nouvelle connexion proxy en parallèle avec DNS en
      //    cache, 4 tentatives et timeouts de 15s (tolérant aux serveurs lents).
      if (establishedTls == null) {
        for (int attempt = 0; attempt < _maxStreamConnectAttempts; attempt++) {
          if (!_isRunning || closed) {
            cleanup();
            return;
          }
          await _waitRateLimitCooldownIfNeeded();
          if (!_isRunning || closed) {
            cleanup();
            return;
          }

          RawSocket? candidateRaw;
          try {
            final resolvedProxy = await _resolveProxyTarget(proxy.host);
            candidateRaw = await RawSocket.connect(
              resolvedProxy,
              proxy.port,
              timeout: _streamConnectTimeout,
            );
            try {
              candidateRaw.setOption(SocketOption.tcpNoDelay, true);
            } catch (_) {}
            rawUpstream = candidateRaw;
            _activeUpstreamSockets.add(candidateRaw);

            await _sendPayloadChunks(
              candidateRaw,
              config,
              target.host,
              target.port,
              timeout: _streamConnectTimeout,
            );

            final effectiveTlsSni = sni.isNotEmpty
                ? sni
                : (config.effectiveHeaderHost.isNotEmpty
                    ? config.effectiveHeaderHost
                    : target.host);
            final upgraded = await _waitForHttp200AndUpgradeTls(
              rawSocket: candidateRaw,
              sni: effectiveTlsSni,
              allowInsecureTls: config.allowInsecureTls,
              timeout: _streamConnectTimeout,
            );
            _activeUpstreamSockets.remove(candidateRaw);
            rawUpstream = null;
            establishedTls = upgraded.tlsSocket;
            final now = DateTime.now();
            relayEntry.lastActivity = now;
            _lastAnyDataAt = now;
            break;
          } catch (err) {
            if (err is SocketException) {
              _invalidateProxyDnsCache();
            }
            if (candidateRaw != null) {
              _activeUpstreamSockets.remove(candidateRaw);
              try {
                candidateRaw.shutdown(SocketDirection.both);
                candidateRaw.close();
              } catch (_) {}
              rawUpstream = null;
            }
            // Libère immédiatement les relais zombies pour ouvrir un slot proxy.
            _purgeIdleRelays(const Duration(seconds: 20));
            final errText = err.toString();
            final isRateLimited = errText.contains('429');
            final isHardRejection = _isHardProxyRejection(errText);
            final isTimeout = errText.toLowerCase().contains('timeout');
            if (isRateLimited) {
              final cooldown = Duration(milliseconds: 900 + attempt * 700);
              final candidateUntil = DateTime.now().add(cooldown);
              if (candidateUntil.isAfter(_rateLimitUntil)) {
                _rateLimitUntil = candidateUntil;
              }
              _logRelayError(
                'Serveur occupé (429), nouvelle tentative dans ${cooldown.inMilliseconds} ms...',
              );
            } else if (isHardRejection) {
              const cooldown = Duration(seconds: 6);
              final candidateUntil = DateTime.now().add(cooldown);
              if (candidateUntil.isAfter(_rateLimitUntil)) {
                _rateLimitUntil = candidateUntil;
              }
              _logRelayError(
                'Proxy a refusé la connexion : $errText',
                minInterval: const Duration(seconds: 10),
              );
              rethrow;
            } else if (isTimeout) {
              _logRelayError('Connexion timeout — nouvelle tentative...');
            }
            final canRetry =
                attempt < (_maxStreamConnectAttempts - 1) && _isRunning && !closed;
            if (canRetry) {
              if (!isRateLimited) {
                const retryDelaysMs = [120, 280, 550];
                await Future<void>.delayed(
                  Duration(milliseconds: retryDelaysMs[attempt.clamp(0, 2)]),
                );
              }
              continue;
            }
            if (!isTimeout) {
              _logRelayError('Relais interrompu: $errText');
            }
            rethrow;
          }
        }
      }

      if (establishedTls == null || closed) {
        cleanup();
        return;
      }

      tlsUpstream = establishedTls;
      _activeUpstreamSockets.add(establishedTls);

      final activeTls = establishedTls;
      final pendingQueue = ListQueue<Uint8List>();
      int pendingOffset = 0;
      int pendingBytes = 0;
      bool clientHalfClosed = false;
      bool serverHalfClosed = false;
      bool tlsWriteShutdownSent = false;

      DateTime lastWriteProgressAt = DateTime.now();

      void resetWriteStallTimer() {
        writeStallTimer?.cancel();
        writeStallTimer = Timer(const Duration(seconds: 45), () {
          if (!closed &&
              pendingBytes > 0 &&
              DateTime.now().difference(lastWriteProgressAt) >=
                  const Duration(seconds: 45)) {
            cleanup();
          }
        });
      }

      void finishClientWriteSide() {
        if (closed || tlsWriteShutdownSent) return;
        tlsWriteShutdownSent = true;
        try {
          activeTls.shutdown(SocketDirection.send);
        } catch (_) {}
        if (serverHalfClosed) {
          cleanup(graceful: true);
        }
      }

      void flushPendingToTls() {
        if (closed) return;
        while (pendingQueue.isNotEmpty) {
          final current = pendingQueue.first;
          final remaining = current.length - pendingOffset;
          if (remaining <= 0) {
            pendingQueue.removeFirst();
            pendingOffset = 0;
            continue;
          }
          try {
            final written = activeTls.write(current, pendingOffset, remaining);
            if (written > 0) {
              final now = DateTime.now();
              relayEntry.lastActivity = now;
              _lastAnyDataAt = now;
              lastWriteProgressAt = now;
              pendingOffset += written;
              pendingBytes -= written;
              if (pendingOffset >= current.length) {
                pendingQueue.removeFirst();
                pendingOffset = 0;
              }
            } else {
              activeTls.writeEventsEnabled = true;
              if (pendingBytes >= _maxPendingWriteBytes &&
                  clientSub?.isPaused == false) {
                clientSub?.pause();
              }
              if (writeStallTimer == null) {
                resetWriteStallTimer();
              }
              return;
            }
          } catch (_) {
            cleanup();
            return;
          }
        }

        // File vide : désactive les événements d'écriture et libère la lecture client
        activeTls.writeEventsEnabled = false;
        writeStallTimer?.cancel();
        writeStallTimer = null;
        if (clientHalfClosed) {
          finishClientWriteSide();
          return;
        }
        if (clientSub?.isPaused == true) {
          clientSub?.resume();
        }
      }

      void writeDirectToTls(Uint8List data) {
        if (closed || data.isEmpty) return;
        pendingQueue.addLast(data);
        pendingBytes += data.length;
        flushPendingToTls();
        if (pendingBytes > 0) {
          if (pendingBytes >= _maxPendingWriteBytes &&
              clientSub?.isPaused == false) {
            clientSub?.pause();
          }
          if (writeStallTimer == null) {
            resetWriteStallTimer();
          }
        }
      }

      void drainTlsReads() {
        while (!closed) {
          Uint8List? chunk;
          try {
            chunk = activeTls.read();
          } catch (_) {
            cleanup();
            return;
          }
          if (chunk == null || chunk.isEmpty) break;
          final now = DateTime.now();
          relayEntry.lastActivity = now;
          _lastAnyDataAt = now;
          try {
            clientSocket.add(chunk);
          } catch (_) {
            cleanup();
            return;
          }
        }
      }

      void onTlsEvent(RawSocketEvent event) {
        if (event == RawSocketEvent.read) {
          drainTlsReads();
        } else if (event == RawSocketEvent.write) {
          flushPendingToTls();
        } else if (event == RawSocketEvent.readClosed) {
          drainTlsReads();
          serverHalfClosed = true;
          try {
            clientSocket.close();
          } catch (_) {}
          if (clientHalfClosed && pendingBytes == 0) {
            cleanup(graceful: true);
          }
        } else if (event == RawSocketEvent.closed) {
          drainTlsReads();
          cleanup(graceful: true);
        }
      }

      if (reusedSub != null) {
        tlsSub = reusedSub;
        reusedSub.onData(onTlsEvent);
        reusedSub.onError((_) => cleanup());
        reusedSub.onDone(() {
          drainTlsReads();
          cleanup(graceful: true);
        });
        if (reusedSub.isPaused) {
          reusedSub.resume();
        }
        if (earlyServerBytes != null && earlyServerBytes.isNotEmpty) {
          try {
            clientSocket.add(earlyServerBytes);
          } catch (_) {
            cleanup();
            return;
          }
        }
        drainTlsReads();
      } else {
        tlsSub = activeTls.listen(
          onTlsEvent,
          onError: (_) => cleanup(),
          onDone: () {
            drainTlsReads();
            cleanup(graceful: true);
          },
          cancelOnError: true,
        );
      }

      clientSub = clientSocket.listen(
        (Uint8List data) {
          if (data.isEmpty || closed) return;
          relayEntry.lastActivity = DateTime.now();
          writeDirectToTls(data);
        },
        onError: (_) => cleanup(),
        onDone: () {
          clientHalfClosed = true;
          if (pendingBytes == 0) {
            finishClientWriteSide();
          } else {
            flushPendingToTls();
          }
        },
        cancelOnError: true,
      );
    } catch (_) {
      cleanup();
    }
  }

  Future<void> stop() async {
    _isRunning = false;
    _pingInFlight = false;
    _consecutivePingFailures = 0;
    _connectionLostNotified = false;
    _onLog = null;
    _onConnectionLost = null;
    _pingTimer?.cancel();
    _pingTimer = null;
    _watchdogTimer?.cancel();
    _watchdogTimer = null;
    _activeRelays.clear();

    final preSub = _preWarmedSub;
    final preTls = _preWarmedTls;
    _preWarmedSub = null;
    _preWarmedTls = null;
    _preWarmedAt = null;
    _preWarmedClosed = false;
    _preWarmedEarlyBytes.clear();
    if (preSub != null) {
      try {
        await preSub.cancel();
      } catch (_) {}
    }
    if (preTls != null) {
      _activeUpstreamSockets.remove(preTls);
      try {
        preTls.shutdown(SocketDirection.both);
        preTls.close();
      } catch (_) {}
    }

    final clients = List<Socket>.from(_activeClientSockets);
    _activeClientSockets.clear();
    for (final s in clients) {
      try {
        s.destroy();
      } catch (_) {}
    }

    final upstreams = List<RawSocket>.from(_activeUpstreamSockets);
    _activeUpstreamSockets.clear();
    for (final s in upstreams) {
      try {
        s.shutdown(SocketDirection.both);
        s.close();
      } catch (_) {}
    }

    try {
      await _localRelay?.close();
    } catch (_) {}
    _localRelay = null;
    _localRelayPort = null;
  }

  /// Lit la réponse HTTP octet par octet jusqu'à `\r\n\r\n` pour ne jamais
  /// consommer d'octets du handshake TLS suivant, vérifie `HTTP 200`, puis
  /// reprend la subscription avec des handlers neutres juste avant de la passer
  /// à `RawSecureSocket.secure(...)` (qui exige une subscription active).
  static Future<({String statusLine, RawSecureSocket tlsSocket})>
      _waitForHttp200AndUpgradeTls({
    required RawSocket rawSocket,
    required String sni,
    required bool allowInsecureTls,
    required Duration timeout,
  }) async {
    final completer = Completer<({String statusLine, String rawHeader})>();
    final headerBytes = <int>[];
    Timer? timer;
    late final StreamSubscription<RawSocketEvent> sub;

    timer = Timer(timeout, () {
      if (!completer.isCompleted) {
        completer.completeError(
          TimeoutException('Timeout en attente de la réponse HTTP 200 du proxy'),
        );
      }
    });

    sub = rawSocket.listen(
      (RawSocketEvent event) {
        if (completer.isCompleted) return;
        if (event == RawSocketEvent.read) {
          while (true) {
            final one = rawSocket.read(1);
            if (one == null || one.isEmpty) break;
            headerBytes.add(one[0]);
            final n = headerBytes.length;
            if (n > 16384) {
              timer?.cancel();
              sub.pause();
              if (!completer.isCompleted) {
                completer.completeError(
                  Exception('En-tête HTTP du proxy trop volumineux (>16 KB)'),
                );
              }
              return;
            }
            final endedWithCrlf = n >= 4 &&
                headerBytes[n - 4] == 13 &&
                headerBytes[n - 3] == 10 &&
                headerBytes[n - 2] == 13 &&
                headerBytes[n - 1] == 10;
            final endedWithLf = n >= 2 &&
                headerBytes[n - 2] == 10 &&
                headerBytes[n - 1] == 10;
            if (endedWithCrlf || endedWithLf) {
              timer?.cancel();
              sub.pause();
              final headerEnd = endedWithCrlf ? n - 4 : n - 2;
              final rawHeader = latin1.decode(
                headerBytes.sublist(0, headerEnd),
                allowInvalid: true,
              );
              final statusLine =
                  rawHeader.split(RegExp(r'\r?\n')).first.trim();
              if (!completer.isCompleted) {
                completer.complete(
                  (statusLine: statusLine, rawHeader: rawHeader),
                );
              }
              return;
            }
          }
        } else if (event == RawSocketEvent.readClosed ||
            event == RawSocketEvent.closed) {
          timer?.cancel();
          if (!completer.isCompleted) {
            final rawHeader = latin1.decode(headerBytes, allowInvalid: true);
            final statusLine = rawHeader.split(RegExp(r'\r?\n')).first.trim();
            completer.completeError(
              Exception(
                'Connexion fermée par le proxy : ${statusLine.isEmpty ? "réponse vide" : statusLine}',
              ),
            );
          }
        }
      },
      onError: (Object err) {
        timer?.cancel();
        if (!completer.isCompleted) {
          completer.completeError(err);
        }
      },
      cancelOnError: true,
    );

    ({String statusLine, String rawHeader}) response;
    try {
      response = await completer.future;
    } catch (e) {
      timer?.cancel();
      await sub.cancel();
      rethrow;
    }

    final statusLine = response.statusLine;
    if (!_isHttp200Status(statusLine)) {
      await sub.cancel();
      final location = _extractHeaderValue(response.rawHeader, 'location');
      final baseMsg = statusLine.isEmpty ? 'réponse vide' : statusLine;
      final details = location != null ? '$baseMsg → $location' : baseMsg;
      throw Exception('Connexion refusée par le proxy : $details');
    }

    // `RawSecureSocket.secure(..., subscription: sub)` lève ArgumentError si
    // `sub.isPaused == true`. On neutralise nos handlers, on reprend `sub`,
    // puis on transfère immédiatement le contrôle sans aucun `await` entre les
    // deux pour ne jamais sur-lire d'octets du handshake TLS.
    sub.onData((_) {});
    sub.onError((Object _) {});
    sub.onDone(() {});
    if (sub.isPaused) {
      sub.resume();
    }

    // Force ALPN `http/1.1` (comme DarkTunnel) pour éviter la négociation `h2`
    // qui ferait échouer l'Upgrade WebSocket `101 Switching Protocols`.
    RawSecureSocket tlsSocket;
    try {
      tlsSocket = await RawSecureSocket.secure(
        rawSocket,
        subscription: sub,
        host: sni,
        supportedProtocols: const ['http/1.1'],
        onBadCertificate: allowInsecureTls ? (_) => true : null,
      ).timeout(timeout);
    } catch (_) {
      try {
        await sub.cancel();
      } catch (_) {}
      rethrow;
    }

    return (statusLine: statusLine, tlsSocket: tlsSocket);
  }

  /// Envoie le payload en 1 bloc ou en plusieurs paquets si `[split]` /
  /// `[delay_split]` / `[instant_split]` est présent.
  static Future<void> _sendPayloadChunks(
    RawSocket socket,
    VlessWsProxyConfig config,
    String host,
    int port, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final chunks = config.buildPayloadChunks(host: host, port: port);
    for (final item in chunks) {
      await _writeAllRaw(
        socket,
        Uint8List.fromList(utf8.encode(item.chunk)),
        timeout: timeout,
      );
      if (item.delayAfter > Duration.zero) {
        await Future<void>.delayed(item.delayAfter);
      }
    }
  }

  /// Écrit un buffer complet sur un `RawSocket` (gère les écritures partielles
  /// et attend l'ouverture du tampon TCP si `write()` retourne 0).
  static Future<void> _writeAllRaw(
    RawSocket socket,
    Uint8List data, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
    int offset = 0;
    final deadline = DateTime.now().add(timeout);
    while (offset < data.length) {
      final written = socket.write(data, offset, data.length - offset);
      if (written > 0) {
        offset += written;
        continue;
      }
      if (DateTime.now().isAfter(deadline)) {
        throw TimeoutException('Timeout lors de l\'envoi du payload HTTP');
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  static bool _isHttp200Status(String statusLine) {
    return RegExp(r'^HTTP\/\d(?:\.\d)?\s+200\b', caseSensitive: false)
        .hasMatch(statusLine.trim());
  }

  static bool _isHardProxyRejection(String errText) {
    return RegExp(
      r'HTTP\/\d(?:\.\d)?\s+(?:301|302|303|307|308|400|401|403|407|451)\b',
      caseSensitive: false,
    ).hasMatch(errText);
  }

  static String? _extractHeaderValue(String rawHeader, String headerName) {
    final match = RegExp(
      '^${RegExp.escape(headerName)}\\s*:\\s*(.+)\$',
      multiLine: true,
      caseSensitive: false,
    ).firstMatch(rawHeader);
    final value = match?.group(1)?.trim();
    return (value != null && value.isNotEmpty) ? value : null;
  }
}
