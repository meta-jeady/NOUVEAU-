import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:kco4p_vpn/vless_ws_proxy_service.dart';

void main() {
  group('VlessWsProxyConfig.parseHostPort', () {
    test('parse un domaine et un port valides', () {
      final res = VlessWsProxyConfig.parseHostPort('vpn.example.com:443', defaultPort: 80);
      expect(res, isNotNull);
      expect(res!.host, 'vpn.example.com');
      expect(res.port, 443);
    });

    test('utilise le port par défaut quand il est absent', () {
      final res = VlessWsProxyConfig.parseHostPort('vpn.example.com', defaultPort: 8080);
      expect(res, isNotNull);
      expect(res!.host, 'vpn.example.com');
      expect(res.port, 8080);
    });

    test('supporte les adresses IPv6 avec et sans port', () {
      final withPort = VlessWsProxyConfig.parseHostPort('[2001:db8::1]:8443', defaultPort: 443);
      expect(withPort, isNotNull);
      expect(withPort!.host, '2001:db8::1');
      expect(withPort.port, 8443);

      final withoutPort = VlessWsProxyConfig.parseHostPort('[::1]', defaultPort: 443);
      expect(withoutPort, isNotNull);
      expect(withoutPort!.host, '::1');
      expect(withoutPort.port, 443);
    });

    test('rejette les ports invalides ou hors bornes', () {
      expect(VlessWsProxyConfig.parseHostPort('vpn.example.com:0', defaultPort: 443), isNull);
      expect(VlessWsProxyConfig.parseHostPort('vpn.example.com:70000', defaultPort: 443), isNull);
      expect(VlessWsProxyConfig.parseHostPort('vpn.example.com:abc', defaultPort: 443), isNull);
      expect(VlessWsProxyConfig.parseHostPort('[::1', defaultPort: 443), isNull);
      expect(VlessWsProxyConfig.parseHostPort('', defaultPort: 443), isNull);
    });
  });

  group('VlessWsProxyConfig URI et sécurité TLS', () {
    test('defaultPreset ne contient aucune donnée opérateur codée en dur', () {
      expect(VlessWsProxyConfig.defaultPreset.targetServer, isEmpty);
      expect(VlessWsProxyConfig.defaultPreset.uuid, isEmpty);
      expect(VlessWsProxyConfig.defaultPreset.proxy, isEmpty);
      expect(VlessWsProxyConfig.defaultPreset.allowInsecureTls, isFalse);
    });

    test('fromUri conserve allowInsecureTls à false par défaut', () {
      const uri =
          'vless-proxy://11111111-2222-3333-4444-555555555555@server.example.com:443?path=%2Fws&sni=cdn.example.com&host=cdn.example.com&proxy=127.0.0.1:8080#Test';
      final parsed = VlessWsProxyConfig.fromUri(uri);
      expect(parsed, isNotNull);
      expect(parsed!.targetServer, 'server.example.com:443');
      expect(parsed.uuid, '11111111-2222-3333-4444-555555555555');
      expect(parsed.path, '/ws');
      expect(parsed.sni, 'cdn.example.com');
      expect(parsed.proxy, '127.0.0.1:8080');
      expect(parsed.allowInsecureTls, isFalse);
    });

    test('fromUri active allowInsecureTls uniquement sur allowInsecure=1 explicite', () {
      const uri =
          'vless-proxy://11111111-2222-3333-4444-555555555555@server.example.com:443?proxy=127.0.0.1:8080&allowInsecure=1#OptIn';
      final parsed = VlessWsProxyConfig.fromUri(uri);
      expect(parsed, isNotNull);
      expect(parsed!.allowInsecureTls, isTrue);

      final roundTrip = VlessWsProxyConfig.fromUri(parsed.toUri(remark: 'OptIn'));
      expect(roundTrip, isNotNull);
      expect(roundTrip!.allowInsecureTls, isTrue);
    });

    test('fromUri rejette une URI malformée ou trop volumineuse (> 64 Ko)', () {
      expect(VlessWsProxyConfig.fromUri('http://not-a-proxy'), isNull);
      expect(VlessWsProxyConfig.fromUri('vless-proxy://missing-at-sign'), isNull);
      final huge = 'vless-proxy://id@host:443?payload=${'A' * 70000}';
      expect(VlessWsProxyConfig.fromUri(huge), isNull);
    });

    test('validate() exige targetServer, uuid, proxy et limite le payload', () {
      expect(const VlessWsProxyConfig().validate(), isNotNull);
      const valid = VlessWsProxyConfig(
        targetServer: 'server.example.com:443',
        uuid: '11111111-2222-3333-4444-555555555555',
        proxy: '127.0.0.1:8080',
      );
      expect(valid.validate(), isNull);

      final tooBigPayload = VlessWsProxyConfig(
        targetServer: 'server.example.com:443',
        uuid: '11111111-2222-3333-4444-555555555555',
        proxy: '127.0.0.1:8080',
        payload: 'X' * 9000,
      );
      expect(tooBigPayload.validate(), isNotNull);
    });
  });

  group('VlessWsProxyConfig.buildPayloadChunks & buildLocalXrayConfig', () {
    test('découpe les marqueurs [split] et expanse [host_port]', () {
      const cfg = VlessWsProxyConfig(
        payload: 'CONNECT [host_port] HTTP/1.1[split][crlf]Host: [host][crlf][crlf]',
      );
      final chunks = cfg.buildPayloadChunks(host: 'server.example.com', port: 443);
      expect(chunks.length, 2);
      expect(chunks[0].chunk, 'CONNECT server.example.com:443 HTTP/1.1');
      expect(chunks[0].delayAfter, const Duration(milliseconds: 120));
      expect(chunks[1].chunk, '\r\nHost: server.example.com\r\n\r\n');
    });

    test('buildLocalXrayConfig rend le blocage UDP 443 (QUIC) configurable', () {
      final svc = VlessWsProxyService.instance;
      final blocked = jsonDecode(
        svc.buildLocalXrayConfig(
          relayPort: 12345,
          uuid: '11111111-2222-3333-4444-555555555555',
          path: '/ws',
          headerHost: 'server.example.com',
          blockUdp443: true,
        ),
      ) as Map<String, dynamic>;
      final blockedRules = (blocked['routing'] as Map)['rules'] as List;
      expect(
        blockedRules.any((r) => r is Map && r['network'] == 'udp' && r['port'] == '443'),
        isTrue,
      );

      final allowed = jsonDecode(
        svc.buildLocalXrayConfig(
          relayPort: 12345,
          uuid: '11111111-2222-3333-4444-555555555555',
          path: '/ws',
          headerHost: 'server.example.com',
          blockUdp443: false,
        ),
      ) as Map<String, dynamic>;
      final allowedRules = (allowed['routing'] as Map)['rules'] as List;
      expect(
        allowedRules.any((r) => r is Map && r['network'] == 'udp' && r['port'] == '443'),
        isFalse,
      );
    });
  });
}
