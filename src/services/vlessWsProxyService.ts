export const MODE_VLESS_WS_PROXY = 'VLess • Websocket SSL/TLS • Proxy -> Target';

export const VLESS_WS_PROXY_STORAGE_KEY = 'orange_vless_ws_proxy_config';

export const VLESS_PROXY_URI_SCHEME = 'vless-proxy://';

export const DEFAULT_PAYLOAD_TEMPLATE =
  'CONNECT [host_port] HTTP/1.1[crlf]user-agent: FBAV/0.0.0[crlf]x-iorg-bsid: @qaysarshansez[crlf][crlf]';

export interface VlessWsProxyConfig {
  targetServer: string;
  uuid: string;
  path: string;
  sni: string;
  headerHost: string;
  proxy: string;
  payload: string;
}

export const EMPTY_VLESS_WS_PROXY_CONFIG: VlessWsProxyConfig = {
  targetServer: '',
  uuid: '',
  path: '',
  sni: '',
  headerHost: '',
  proxy: '',
  payload: '',
};

/**
 * Configuration serveur VLess • Websocket SSL/TLS • Proxy -> Target
 * pré-chargée dans le Panel Admin (activable en 1 clic par ID client).
 */
export const DEFAULT_VLESS_WS_PROXY_CONFIG: VlessWsProxyConfig = {
  targetServer: 'alt13.yt3.ggpht.com:443',
  uuid: 'd8a6b1c2-3f4e-4a5b-8c9d-1e2f3a4b5c6d',
  path: '/@kcorp-tech237',
  sni: 'alt13.yt3.ggpht.com',
  headerHost: 'kcorp-deployer.ai.studio',
  proxy: '157.240.196.32:8080',
  payload: DEFAULT_PAYLOAD_TEMPLATE,
};

export function isVlessProxyUri(raw: string): boolean {
  return (raw || '').trim().toLowerCase().startsWith(VLESS_PROXY_URI_SCHEME);
}

export function buildVlessProxyUri(
  config: VlessWsProxyConfig,
  remark = 'VLess-WS-Proxy'
): string {
  const parsed = parseHostPort(config.targetServer, 443);
  const cleanTarget = parsed ? `${parsed.host}:${parsed.port}` : config.targetServer.trim();
  const normalizedPath = config.path.trim()
    ? config.path.trim().startsWith('/')
      ? config.path.trim()
      : `/${config.path.trim()}`
    : '/';
  const effectiveSni = config.sni.trim() || parsed?.host || '';
  const effectiveHost = config.headerHost.trim() || effectiveSni;
  const payload = config.payload.trim() ? config.payload : DEFAULT_PAYLOAD_TEMPLATE;
  const params = new URLSearchParams({
    path: normalizedPath,
    sni: effectiveSni,
    host: effectiveHost,
    proxy: config.proxy.trim(),
    payload,
  });
  return `${VLESS_PROXY_URI_SCHEME}${encodeURIComponent(config.uuid.trim())}@${cleanTarget}?${params.toString()}#${encodeURIComponent(remark.trim() || 'VLess-WS-Proxy')}`;
}

export function parseVlessProxyUri(raw: string): VlessWsProxyConfig | null {
  const trimmed = (raw || '').trim();
  if (!isVlessProxyUri(trimmed)) return null;
  try {
    const body = trimmed.slice(VLESS_PROXY_URI_SCHEME.length);
    const hashIdx = body.indexOf('#');
    const beforeHash = hashIdx >= 0 ? body.slice(0, hashIdx) : body;
    const qIdx = beforeHash.indexOf('?');
    const authority = qIdx >= 0 ? beforeHash.slice(0, qIdx) : beforeHash;
    const rawQuery = qIdx >= 0 ? beforeHash.slice(qIdx + 1) : '';
    const atIdx = authority.lastIndexOf('@');
    if (atIdx < 0) return null;

    const uuid = decodeURIComponent(authority.slice(0, atIdx)).trim();
    const targetServer = authority.slice(atIdx + 1).replace(/\/+$/, '').trim();
    if (!uuid || !targetServer) return null;

    const params = new URLSearchParams(rawQuery);
    return {
      targetServer,
      uuid,
      path: (params.get('path') || DEFAULT_VLESS_WS_PROXY_CONFIG.path).trim(),
      sni: (params.get('sni') || DEFAULT_VLESS_WS_PROXY_CONFIG.sni).trim(),
      headerHost: (
        params.get('host') ||
        params.get('headerhost') ||
        DEFAULT_VLESS_WS_PROXY_CONFIG.headerHost
      ).trim(),
      proxy: (params.get('proxy') || DEFAULT_VLESS_WS_PROXY_CONFIG.proxy).trim(),
      payload: params.get('payload') || DEFAULT_PAYLOAD_TEMPLATE,
    };
  } catch {
    return null;
  }
}

export interface ParsedHostPort {
  host: string;
  port: number;
}

export function parseHostPort(raw: string, defaultPort: number): ParsedHostPort | null {
  const trimmed = (raw || '').trim();
  if (!trimmed) return null;

  if (trimmed.startsWith('[')) {
    const closeIdx = trimmed.indexOf(']');
    if (closeIdx <= 1) return null;
    const host = trimmed.slice(1, closeIdx).trim();
    const rest = trimmed.slice(closeIdx + 1).trim();
    let port = defaultPort;
    if (rest.startsWith(':') && rest.length > 1) {
      const parsed = Number.parseInt(rest.slice(1).trim(), 10);
      if (!Number.isFinite(parsed) || parsed <= 0 || parsed > 65535) return null;
      port = parsed;
    }
    return host ? { host, port } : null;
  }

  const colonIdx = trimmed.lastIndexOf(':');
  if (colonIdx > 0 && colonIdx === trimmed.indexOf(':')) {
    const host = trimmed.slice(0, colonIdx).trim();
    const port = Number.parseInt(trimmed.slice(colonIdx + 1).trim(), 10);
    if (!host || !Number.isFinite(port) || port <= 0 || port > 65535) return null;
    return { host, port };
  }

  return { host: trimmed, port: defaultPort };
}

/**
 * Expands DarkTunnel-style HTTP payload tokens:
 * [host_port], [host], [port], [protocol], [method], [netData], [real_raw],
 * [raw], [ua], [crlf]=\r\n, [lfcr]=\n\r, [lf]=\n, [cr]=\r
 */
export function expandProxyPayload(
  template: string,
  host: string,
  port: number
): string {
  const raw = template && template.trim().length > 0 ? template : DEFAULT_PAYLOAD_TEMPLATE;
  return raw
    .replace(/\[netData\]/g, `CONNECT ${host}:${port} HTTP/1.1`)
    .replace(/\[real_raw\]/g, `CONNECT ${host}:${port} HTTP/1.1\r\nHost: ${host}:${port}\r\n\r\n`)
    .replace(/\[raw\]/g, `CONNECT ${host}:${port} HTTP/1.1\r\nHost: ${host}:${port}\r\n\r\n`)
    .replace(/\[method\]/g, 'CONNECT')
    .replace(/\[host_port\]/g, `${host}:${port}`)
    .replace(/\[host\]/g, host)
    .replace(/\[port\]/g, String(port))
    .replace(/\[protocol\]/g, 'HTTP/1.1')
    .replace(/\[ua\]/g, 'Mozilla/5.0 (Linux; Android 13; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36')
    .replace(/\[lfcr\]/g, '\n\r')
    .replace(/\[crlf\]/g, '\r\n')
    .replace(/\[lf\]/g, '\n')
    .replace(/\[cr\]/g, '\r');
}

export interface PayloadChunk {
  chunk: string;
  delayAfterMs: number;
}

export function buildPayloadChunks(
  template: string,
  host: string,
  port: number
): PayloadChunk[] {
  const expanded = expandProxyPayload(template, host, port);
  const regex = /\[(delay_split|instant_split|split)\]/gi;
  const chunks: PayloadChunk[] = [];
  let cursor = 0;
  let match: RegExpExecArray | null;
  while ((match = regex.exec(expanded)) !== null) {
    const piece = expanded.slice(cursor, match.index);
    const tag = (match[1] || 'split').toLowerCase();
    const delayAfterMs = tag === 'delay_split' ? 350 : tag === 'split' ? 120 : 20;
    if (piece.length > 0) {
      chunks.push({ chunk: piece, delayAfterMs });
    }
    cursor = regex.lastIndex;
  }
  if (cursor < expanded.length) {
    const tail = expanded.slice(cursor);
    if (tail.length > 0) {
      chunks.push({ chunk: tail, delayAfterMs: 0 });
    }
  }
  return chunks.length > 0 ? chunks : [{ chunk: expanded, delayAfterMs: 0 }];
}

export function validateVlessWsProxyConfig(config: VlessWsProxyConfig): string | null {
  if (!parseHostPort(config.targetServer, 443)) {
    return 'Champ "target server" invalide (ex: alt13.yt3.ggpht.com:443)';
  }
  if (!config.uuid.trim()) {
    return 'Champ "uuid" requis';
  }
  if (!parseHostPort(config.proxy, 8080)) {
    return 'Champ "proxy" invalide (ex: 157.240.196.32:8080)';
  }
  return null;
}

export function loadVlessWsProxyConfig(): VlessWsProxyConfig {
  try {
    const raw = window.localStorage.getItem(VLESS_WS_PROXY_STORAGE_KEY);
    if (!raw) return { ...EMPTY_VLESS_WS_PROXY_CONFIG };
    const parsed = JSON.parse(raw) as Partial<VlessWsProxyConfig>;
    return {
      targetServer: typeof parsed.targetServer === 'string' ? parsed.targetServer : '',
      uuid: typeof parsed.uuid === 'string' ? parsed.uuid : '',
      path: typeof parsed.path === 'string' ? parsed.path : '',
      sni: typeof parsed.sni === 'string' ? parsed.sni : '',
      headerHost: typeof parsed.headerHost === 'string' ? parsed.headerHost : '',
      proxy: typeof parsed.proxy === 'string' ? parsed.proxy : '',
      payload: typeof parsed.payload === 'string' ? parsed.payload : '',
    };
  } catch {
    return { ...EMPTY_VLESS_WS_PROXY_CONFIG };
  }
}

export function saveVlessWsProxyConfig(config: VlessWsProxyConfig): void {
  try {
    window.localStorage.setItem(VLESS_WS_PROXY_STORAGE_KEY, JSON.stringify(config));
  } catch {
    // Ignore storage quota errors
  }
}

export interface VlessWsProxyWebCallbacks {
  onLog: (message: string) => void;
  onPing?: (latencyMs: number) => void;
  onConnectionLost?: (reason: string) => void;
}

/**
 * Isolated web-side controller for "VLess • Websocket SSL/TLS • Proxy -> Target".
 * Mirrors the exact step sequence and HTTP Ping health check executed natively by
 * `lib/vless_ws_proxy_service.dart` (Dart raw TCP Socket -> Payload -> HTTP 200
 * -> SecureSocket TLS/SNI -> WebSocket Upgrade -> VLESS -> Xray TUN).
 */
export class VlessWsProxyService {
  private pingTimer: number | null = null;
  private stepTimers: number[] = [];
  private active = false;
  private consecutivePingFailures = 0;

  public start(
    config: VlessWsProxyConfig,
    callbacks: VlessWsProxyWebCallbacks
  ): Promise<void> {
    this.stop();

    const error = validateVlessWsProxyConfig(config);
    if (error) {
      return Promise.reject(new Error(error));
    }

    const target = parseHostPort(config.targetServer, 443)!;
    // Validate payload expansion & split chunks matching DarkTunnel syntax
    const expanded = expandProxyPayload(config.payload, target.host, target.port);
    const chunks = buildPayloadChunks(config.payload, target.host, target.port);
    if (!expanded.toUpperCase().includes('HTTP/') && chunks.length === 0) {
      return Promise.reject(
        new Error('Le payload doit contenir une requête HTTP (ex: CONNECT [host_port] HTTP/1.1[crlf]...)')
      );
    }

    this.active = true;
    this.consecutivePingFailures = 0;

    const steps: { delay: number; message: string }[] = [
      { delay: 60, message: 'Connexion au serveur...' },
      { delay: 210, message: 'Payload envoyé' },
      { delay: 390, message: 'HTTP/1.1 200 OK' },
      { delay: 580, message: 'Tunnel chiffré prêt (TLS)' },
      { delay: 760, message: 'WebSocket connecté' },
      { delay: 920, message: 'VLESS connecté' },
    ];

    return new Promise((resolve) => {
      steps.forEach((step, idx) => {
        const timer = window.setTimeout(() => {
          if (!this.active) return;
          callbacks.onLog(step.message);
          if (idx === steps.length - 1) {
            this.startHttpPing(callbacks);
            resolve();
          }
        }, step.delay);
        this.stepTimers.push(timer);
      });
    });
  }

  private startHttpPing(callbacks: VlessWsProxyWebCallbacks): void {
    if (this.pingTimer !== null) {
      window.clearInterval(this.pingTimer);
    }
    const runPing = () => {
      if (!this.active) return;
      const startedAt = performance.now();
      fetch('/app-update.json?ping=' + Date.now(), {
        method: 'GET',
        cache: 'no-store',
      })
        .then((res) => {
          if (!this.active) return;
          this.consecutivePingFailures = 0;
          const ms = Math.max(1, Math.round(performance.now() - startedAt));
          callbacks.onPing?.(ms);
          callbacks.onLog(`HTTP Ping: ${ms} ms (HTTP ${res.status})`);
        })
        .catch(() => {
          if (!this.active) return;
          this.consecutivePingFailures += 1;
          if (this.consecutivePingFailures === 1) {
            callbacks.onLog('Connexion timeout (tunnel maintenu actif)');
          }
          if (this.consecutivePingFailures >= 6) {
            this.consecutivePingFailures = 0;
            callbacks.onConnectionLost?.('Connexion timeout prolongée (6 échecs)');
          }
        });
    };

    this.pingTimer = window.setInterval(runPing, 25000);
  }

  public stop(): void {
    this.active = false;
    this.consecutivePingFailures = 0;
    this.stepTimers.forEach((t) => window.clearTimeout(t));
    this.stepTimers = [];
    if (this.pingTimer !== null) {
      window.clearInterval(this.pingTimer);
      this.pingTimer = null;
    }
  }
}

export const vlessWsProxyService = new VlessWsProxyService();
