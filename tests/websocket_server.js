// WebSocket test fixture (node, no deps): raw RFC 6455 server.
// Usage: node websocket_server.js <portfile> [key.pem cert.pem]
// Paths: /echo (echo + scripted replies), /bad-accept.
// Scripted text commands on /echo:
//   "fragment" -> fragmented text "frag" + "mented"
//   "ping-me"  -> ping "pp", then text "after-ping";
//                 the client's auto-pong triggers "pong-seen"
//   "big"      -> 70000-byte text, byte i = 65 + (i % 26)
//   "big20"    -> 20000-byte text, same pattern (wss: TLS
//                 crypto makes 70000-byte echoes minutes-slow)
//   "close-me" -> close frame code 1001
// Client ping -> text "pong:<payload>". Client frames must
// be masked; unmasked or bad handshake -> close 1002 / 400.
const net = require('net');
const tls = require('tls');
const fs = require('fs');
const crypto = require('crypto');

const portfile = process.argv[2];
const keyFile = process.argv[3];
const certFile = process.argv[4];

function acceptKey(key) {
  return crypto.createHash('sha1')
    .update(key + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11')
    .digest('base64');
}
function frame(opcode, payload, fin = true) {
  const len = payload.length;
  let head;
  if (len < 126) {
    head = Buffer.from([(fin ? 0x80 : 0) | opcode, len]);
  } else if (len <= 65535) {
    head = Buffer.alloc(4);
    head[0] = (fin ? 0x80 : 0) | opcode;
    head[1] = 126;
    head.writeUInt16BE(len, 2);
  } else {
    head = Buffer.alloc(10);
    head[0] = (fin ? 0x80 : 0) | opcode;
    head[1] = 127;
    head.writeBigUInt64BE(BigInt(len), 2);
  }
  return Buffer.concat([head, payload]);
}

function handle(sock) {
  let buf = Buffer.alloc(0);
  let upgraded = false;
  let fragOp = 0;
  let fragParts = [];
  sock.on('error', () => {});
  sock.on('data', (chunk) => {
    buf = Buffer.concat([buf, chunk]);
    if (!upgraded) {
      const end = buf.indexOf('\r\n\r\n');
      if (end < 0) return;
      const head = buf.slice(0, end).toString('latin1');
      buf = buf.slice(end + 4);
      const lines = head.split('\r\n');
      const path = (lines[0].split(' ')[1] || '/');
      const headers = {};
      for (const line of lines.slice(1)) {
        const i = line.indexOf(':');
        if (i > 0) headers[line.slice(0, i).trim().toLowerCase()] =
          line.slice(i + 1).trim();
      }
      const key = headers['sec-websocket-key'];
      if (!key || headers['sec-websocket-version'] !== '13' ||
          !/websocket/i.test(headers['upgrade'] || '') ||
          !/upgrade/i.test(headers['connection'] || '')) {
        sock.end('HTTP/1.1 400 Bad Request\r\n\r\n');
        return;
      }
      let accept = acceptKey(key);
      if (path.startsWith('/bad-accept')) accept = 'AAAAAAAAAAAAAAAAAAAAAAAAAAA=';
      let resp = 'HTTP/1.1 101 Switching Protocols\r\n' +
        'Upgrade: websocket\r\nConnection: Upgrade\r\n' +
        'Sec-WebSocket-Accept: ' + accept + '\r\n';
      if (headers['sec-websocket-protocol']) {
        resp += 'Sec-WebSocket-Protocol: ' +
          headers['sec-websocket-protocol'] + '\r\n';
      }
      resp += '\r\n';
      sock.write(resp);
      upgraded = true;
    }
    // frame loop
    for (;;) {
      if (buf.length < 2) return;
      const b0 = buf[0], b1 = buf[1];
      const fin = (b0 & 0x80) !== 0;
      const op = b0 & 0x0f;
      const masked = (b1 & 0x80) !== 0;
      let len = b1 & 0x7f;
      let hdr = 2;
      if (len === 126) { if (buf.length < 4) return; len = buf.readUInt16BE(2); hdr = 4; }
      if (len === 127) {
        if (buf.length < 10) return;
        len = Number(buf.readBigUInt64BE(2)); hdr = 10;
      }
      if (!masked) {
        sock.end(frame(8, Buffer.from([0x03, 0xea]))); // 1002
        return;
      }
      if (buf.length < hdr + 4 + len) return;
      const mask = buf.slice(hdr, hdr + 4);
      const payload = Buffer.from(buf.slice(hdr + 4, hdr + 4 + len));
      for (let i = 0; i < payload.length; i++) payload[i] ^= mask[i % 4];
      buf = buf.slice(hdr + 4 + len);
      if (op === 9) { // ping -> text pong:<payload>
        sock.write(frame(1, Buffer.concat([Buffer.from('pong:'), payload])));
        continue;
      }
      if (op === 10) { // pong (auto-reply to our ping)
        sock.write(frame(1, Buffer.from('pong-seen')));
        continue;
      }
      if (op === 8) { // close: echo and end
        sock.end(frame(8, payload));
        return;
      }
      if (op === 1 || op === 2) { fragOp = op; fragParts = [payload]; }
      if (op === 0) fragParts.push(payload);
      if (!fin) continue;
      const msg = Buffer.concat(fragParts);
      const msgOp = fragOp;
      fragParts = []; fragOp = 0;
      const text = msgOp === 1 ? msg.toString('latin1') : '';
      if (text === 'fragment') {
        sock.write(frame(1, Buffer.from('frag'), false));
        sock.write(frame(0, Buffer.from('mented'), true));
      } else if (text === 'ping-me') {
        sock.write(frame(9, Buffer.from('pp')));
        sock.write(frame(1, Buffer.from('after-ping')));
      } else if (text === 'big' || text === 'big20') {
        const big = Buffer.alloc(text === 'big' ? 70000 : 20000);
        for (let i = 0; i < big.length; i++) big[i] = 65 + (i % 26);
        sock.write(frame(1, big));
      } else if (text === 'close-me') {
        sock.write(frame(8, Buffer.from([0x03, 0xe9]))); // 1001
      } else {
        sock.write(frame(msgOp, msg));
      }
    }
  });
}

let server;
if (keyFile && certFile) {
  server = tls.createServer(
    { key: fs.readFileSync(keyFile), cert: fs.readFileSync(certFile) },
    handle);
} else {
  server = net.createServer(handle);
}
server.listen(Number(process.argv[5] || 0), '127.0.0.1', () => {
  fs.writeFileSync(portfile, String(server.address().port));
});
