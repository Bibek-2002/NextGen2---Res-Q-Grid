// Durable Object WebSocket Hub for real-time broadcasts (incident-updated, resource-updated, vehicle-updated)

export class RealtimeHub {
  constructor(ctx, env) {
    this.ctx = ctx;
    this.env = env;
  }

  async fetch(request) {
    const url = new URL(request.url);

    if (request.headers.get('Upgrade') === 'websocket') {
      const pair = new WebSocketPair();
      const [client, server] = Object.values(pair);
      this.ctx.acceptWebSocket(server);
      server.send(JSON.stringify({ event: 'connected', timestamp: new Date().toISOString() }));
      return new Response(null, { status: 101, webSocket: client });
    }

    if (url.pathname === '/broadcast' && request.method === 'POST') {
      const payload = await request.text();
      const sockets = this.ctx.getWebSockets();
      let sent = 0;
      for (const ws of sockets) {
        try {
          ws.send(payload);
          sent++;
        } catch {
          try {
            ws.close(1011, 'Send failed');
          } catch {
            // ignore
          }
        }
      }
      return new Response(JSON.stringify({ ok: true, clients: sent }), {
        headers: { 'Content-Type': 'application/json' },
      });
    }

    return new Response('RealtimeHub active', { status: 200 });
  }

  webSocketMessage(ws, message) {
    if (message === 'ping') {
      ws.send(JSON.stringify({ event: 'pong', timestamp: new Date().toISOString() }));
    }
  }

  webSocketClose(ws) {
    try {
      ws.close();
    } catch {
      // ignore
    }
  }
}
