// Test fixture: minimal Pirbaba HTTP(S) registry server (// auth/owners/TLS ).
// Usage: node tests/registry_http_server.js <root> <portfile> [prefix]
// Implements the documented endpoints (see LANGUAGE.md registry):
//   GET  /index/<name>  (ver yanked checksum sig description...)
//   GET  /search/<query> (name ver yanked description...; latest)
//   GET|PUT /packages/<name>/<ver>/meta
//   GET  /packages/<name>/<ver>/files
//   GET|PUT /packages/<name>/<ver>/files/<rel>
//   PUT  /packages/<name>/<ver>/complete
//   PUT  /packages/<name>/<ver>/prebuilt-meta (add prebuilt to an
//        existing version, or sign-later signature update)
//   PUT  /packages/<name>/<ver>/prebuilt-complete
//   PUT  /packages/<name>/<ver>/yank
//   GET|PUT /owners/<name>   (owner usernames, one per line)
// Storage: <root>/<name>/<ver>/ package files plus .pirbaba-meta,
// .pirbaba-complete, .pirbaba-yanked metadata and
// <root>/<name>/.pirbaba-owners. Loopback only.
// Auth: if PIRBABA_TEST_TOKENS="alice:tok-a,bob:tok-b" is
// set, every request needs `Authorization: Bearer <token>` (401
// otherwise) and the token decides the user. Without it, the user is
// the X-Pirbaba-User header (may be absent = anonymous legacy mode).
// Owners enforcement: first publish claims the package for the
// publisher; publish/files/complete/yank/owners edits by a non-owner
// get 403. Any authenticated user may read (fetch).
// TLS: PIRBABA_TEST_TLS_CERT + PIRBABA_TEST_TLS_KEY (PEM
// paths) switch the fixture to HTTPS. Tokens are never logged.
const http = require('http');
const https = require('https');
const fs = require('fs');
const path = require('path');

const root = process.argv[2];
const portfile = process.argv[3];
const prefix = process.argv[4] || '';
fs.mkdirSync(root, { recursive: true });

const tokens = new Map();
for (const pair of (process.env.PIRBABA_TEST_TOKENS || '').split(',')) {
  const i = pair.indexOf(':');
  if (i > 0) tokens.set(pair.slice(i + 1), pair.slice(0, i));
}

function send(res, code, body) {
  const buf = Buffer.isBuffer(body) ? body : Buffer.from(body || '');
  res.writeHead(code, {
    'Content-Length': buf.length,
    'Connection': 'close',
    'Content-Type': 'application/octet-stream',
  });
  res.end(buf);
}
function safeName(s) { return /^[a-z0-9][a-z0-9_-]*$/.test(s); }
function safeUser(s) { return /^[a-z0-9][a-z0-9._-]*$/.test(s); }
function safeVer(s) { return /^[0-9]+(\.[0-9]+)*$/.test(s); }
function safeRel(s) {
  return s.length > 0 && !s.startsWith('/') &&
    s.split('/').every((p) => p !== '' && p !== '.' && p !== '..') &&
    /^[A-Za-z0-9._/-]+$/.test(s);
}
function pkgDir(name, ver) { return path.join(root, name, ver); }
function ownersPath(name) { return path.join(root, name, '.pirbaba-owners'); }
function readOwners(name) {
  const p = ownersPath(name);
  if (!fs.existsSync(p)) return [];
  return fs.readFileSync(p, 'utf8').split('\n')
    .map((x) => x.trim()).filter((x) => safeUser(x));
}
function writeOwners(name, list) {
  fs.mkdirSync(path.join(root, name), { recursive: true });
  fs.writeFileSync(ownersPath(name), list.join('\n') + '\n');
}
// requester user, or null when auth is configured and token is bad
function requester(req) {
  if (tokens.size > 0) {
    const auth = req.headers.authorization || '';
    if (!auth.startsWith('Bearer ')) return null;
    return tokens.get(auth.slice(7)) || null;
  }
  const u = req.headers['x-pirbaba-user'] || '';
  return safeUser(u) ? u : '';
}
// may `user` mutate package `name`? Unclaimed = anyone (claims on
// publish); claimed = owners only.
function mayMutate(name, user) {
  const owners = readOwners(name);
  if (owners.length === 0) return true;
  return user !== '' && owners.includes(user);
}
function readMeta(name, ver) {
  const dir = pkgDir(name, ver);
  if (!fs.existsSync(path.join(dir, '.pirbaba-complete'))) return null;
  const meta = {};
  const raw = fs.readFileSync(path.join(dir, '.pirbaba-meta'), 'utf8');
  for (const line of raw.split('\n')) {
    const eq = line.indexOf('=');
    if (eq > 0) meta[line.slice(0, eq)] = line.slice(eq + 1).trim();
  }
  const yankFile = path.join(dir, '.pirbaba-yanked');
  if (fs.existsSync(yankFile)) {
    meta.yanked = fs.readFileSync(yankFile, 'utf8').trim() === '1' ? '1' : '0';
  }
  if (!meta.yanked) meta.yanked = '0';
  if (!meta.signature) meta.signature = '-';
  if (!meta.checksum) meta.checksum = '-';
  const owners = readOwners(name);
  meta.owners = owners.length > 0 ? owners.join(',') : (meta.owners || '-');
  const pmetaPath = path.join(dir, '.pirbaba-prebuilt-meta');
  const pcomplete = fs.existsSync(path.join(dir, '.pirbaba-prebuilt-complete'));
  if (pcomplete && fs.existsSync(pmetaPath)) {
    for (const line of fs.readFileSync(pmetaPath, 'utf8').split('\n')) {
      const eq = line.indexOf('=');
      if (eq > 0) meta[line.slice(0, eq)] = line.slice(eq + 1).trim();
    }
  }
  return meta;
}
function listFiles(dir, rel, out, hidePrebuilt) {
  for (const ent of fs.readdirSync(dir, { withFileTypes: true })) {
    if (ent.name.startsWith('.pirbaba-')) continue;
    if (hidePrebuilt && rel === 'prebuilt') continue;
    const childRel = rel ? rel + '/' + ent.name : ent.name;
    if (ent.isDirectory()) listFiles(path.join(dir, ent.name), childRel, out, hidePrebuilt);
    else out.push(childRel);
  }
  return out;
}

const PRL_TARGETS = [
  'x86_64-linux-elf', 'aarch64-linux', 'wasm32',
  'x86_64-windows', 'x86_64-macos',
];
function prlTargetForRel(rel) {
  for (const t of PRL_TARGETS) {
    if (rel === `prebuilt/${t}-abi1.prlib`) return t;
  }
  return null;
}
function validPrlSig(sig) {
  return sig === '-' ||
    /^hmac-sha256:[0-9a-f]{64}$/.test(sig) ||
    /^ed25519:[0-9a-f]{64}:[0-9a-f]{128}$/.test(sig);
}
function parseMetaBody(body) {
  const out = {};
  for (const line of body.toString('utf8').split('\n')) {
    const eq = line.indexOf('=');
    if (eq > 0) out[line.slice(0, eq)] = line.slice(eq + 1).trim();
  }
  return out;
}
// Validate prlib.<target>.* entries in a meta object. Returns an
// error string or null. Unknown prlib targets/fields are rejected.
function validatePrlMeta(meta) {
  for (const k of Object.keys(meta)) {
    if (!k.startsWith('prlib.')) continue;
    const m = k.match(/^prlib\.(.+)\.(abi|checksum|signature|compiler)$/);
    if (!m || !PRL_TARGETS.includes(m[1])) return 'bad prlib key';
  }
  for (const t of PRL_TARGETS) {
    const ck = meta[`prlib.${t}.checksum`];
    const sig = meta[`prlib.${t}.signature`];
    const abi = meta[`prlib.${t}.abi`];
    const compiler = meta[`prlib.${t}.compiler`];
    if (ck === undefined) {
      if (sig !== undefined && sig !== '-') return 'prlib signature without checksum';
      if (abi !== undefined || compiler !== undefined) {
        return 'prlib meta without checksum';
      }
      continue;
    }
    if (!/^sha256:[0-9a-f]{64}$/.test(ck)) return 'bad prlib checksum';
    if (sig !== undefined && !validPrlSig(sig)) return 'bad prlib signature';
    if (abi !== undefined && abi !== '1') return 'bad prlib abi';
    if (compiler !== undefined && compiler === '') return 'bad prlib compiler';
  }
  return null;
}

function handler(req, res) {
  let url = decodeURIComponent(req.url.split('?')[0]);
  if (prefix) {
    if (!url.startsWith(prefix + '/')) return send(res, 404, 'not found\n');
    url = url.slice(prefix.length);
  }
  const chunks = [];
  req.on('data', (c) => chunks.push(c));
  req.on('end', () => {
    const body = Buffer.concat(chunks);
    const user = requester(req);
    if (user === null) return send(res, 401, 'unauthorized\n');
    let m = url.match(/^\/index\/([^/]+)$/);
    if (m && req.method === 'GET') {
      const name = m[1];
      if (!safeName(name)) return send(res, 400, 'bad name\n');
      const nameDir = path.join(root, name);
      if (!fs.existsSync(nameDir)) return send(res, 404, 'not found\n');
      const lines = [];
      for (const ver of fs.readdirSync(nameDir).sort()) {
        if (!safeVer(ver)) continue;
        const meta = readMeta(name, ver);
        if (meta) lines.push(`${ver} ${meta.yanked} ${meta.checksum} ${meta.signature}` +
          (meta.description ? ' ' + meta.description : ''));
      }
      if (lines.length === 0) return send(res, 404, 'not found\n');
      return send(res, 200, lines.join('\n') + '\n');
    }
    m = url.match(/^\/search\/([^/]+)$/);
    if (m && req.method === 'GET') {
      const q = m[1].toLowerCase();
      if (!/^[a-z0-9][a-z0-9_-]*$/.test(q)) return send(res, 400, 'bad query\n');
      const verCmp = (a, b) => {
        const pa = a.split('.').map(Number), pb = b.split('.').map(Number);
        for (let i = 0; i < 3; i++) if ((pa[i]||0) !== (pb[i]||0)) return (pa[i]||0) - (pb[i]||0);
        return 0;
      };
      const lines = [];
      if (fs.existsSync(root)) {
        for (const name of fs.readdirSync(root).sort()) {
          if (!safeName(name)) continue;
          const nameDir = path.join(root, name);
          if (!fs.statSync(nameDir).isDirectory()) continue;
          const vers = fs.readdirSync(nameDir).filter(safeVer)
            .filter((v) => readMeta(name, v)).sort(verCmp);
          if (vers.length === 0) continue;
          let pick = vers[vers.length - 1];
          for (let i = vers.length - 1; i >= 0; i--) {
            if (readMeta(name, vers[i]).yanked !== '1') { pick = vers[i]; break; }
          }
          const meta = readMeta(name, pick);
          const desc = meta.description || '';
          if (name.includes(q) || desc.toLowerCase().includes(q)) {
            lines.push(`${name} ${pick} ${meta.yanked}` + (desc ? ' ' + desc : ''));
          }
        }
      }
      return send(res, 200, lines.length ? lines.join('\n') + '\n' : '');
    }
    m = url.match(/^\/owners\/([^/]+)$/);
    if (m) {
      const name = m[1];
      if (!safeName(name)) return send(res, 400, 'bad name\n');
      if (req.method === 'GET') {
        const owners = readOwners(name);
        if (owners.length === 0) return send(res, 404, 'not found\n');
        return send(res, 200, owners.join('\n') + '\n');
      }
      if (req.method === 'PUT') {
        const list = body.toString('utf8').split('\n')
          .map((x) => x.trim()).filter((x) => x !== '');
        if (list.length === 0 || !list.every(safeUser)) {
          return send(res, 400, 'bad owners\n');
        }
        const existing = readOwners(name);
        if (existing.length > 0 && !existing.includes(user)) {
          return send(res, 403, 'not an owner\n');
        }
        if (existing.length === 0 && user !== '' && !list.includes(user)) {
          return send(res, 403, 'first owner must include yourself\n');
        }
        writeOwners(name, list);
        return send(res, 200, 'ok\n');
      }
      return send(res, 405, 'method not allowed\n');
    }
    m = url.match(/^\/packages\/([^/]+)\/([^/]+)\/(meta|files|complete|yank|prebuilt-meta|prebuilt-complete)$/);
    if (m) {
      const [, name, ver, what] = m;
      if (!safeName(name) || !safeVer(ver)) return send(res, 400, 'bad package\n');
      const dir = pkgDir(name, ver);
      if (what === 'meta' && req.method === 'GET') {
        const meta = readMeta(name, ver);
        if (!meta) return send(res, 404, 'not found\n');
        let body = `checksum=${meta.checksum}\nsignature=${meta.signature}\nyanked=${meta.yanked}\nowners=${meta.owners}\n`;
        if (meta.description) body += `description=${meta.description}\n`;
        if (meta.license) body += `license=${meta.license}\n`;
        for (const k of Object.keys(meta).sort()) {
          if (k.startsWith('prlib.')) body += `${k}=${meta[k]}\n`;
        }
        return send(res, 200, body);
      }
      if (req.method === 'PUT' && !mayMutate(name, user)) {
        return send(res, 403, 'not an owner\n');
      }
      if (what === 'meta' && req.method === 'PUT') {
        const metaPath = path.join(dir, '.pirbaba-meta');
        if (fs.existsSync(metaPath)) return send(res, 409, 'already published\n');
        const freshMeta = parseMetaBody(body);
        const freshErr = validatePrlMeta(freshMeta);
        if (freshErr) return send(res, 400, freshErr + '\n');
        fs.mkdirSync(dir, { recursive: true });
        fs.writeFileSync(metaPath, body);
        if (readOwners(name).length === 0 && user !== '') {
          writeOwners(name, [user]);
        }
        return send(res, 201, 'created\n');
      }
      if (what === 'files' && req.method === 'GET') {
        const meta = readMeta(name, ver);
        if (!meta) return send(res, 404, 'not found\n');
        const files = listFiles(dir, '', [], false).filter((rel) => {
          const t = prlTargetForRel(rel);
          if (t) return Boolean(meta[`prlib.${t}.checksum`]);
          if (rel.startsWith('prebuilt/')) return false;
          return true;
        });
        return send(res, 200, files.sort().join('\n') + '\n');
      }
      if (what === 'prebuilt-meta' && req.method === 'PUT') {
        if (!readMeta(name, ver)) return send(res, 404, 'not found\n');
        const incoming = parseMetaBody(body);
        const err = validatePrlMeta(incoming);
        if (err) return send(res, 400, err + '\n');
        const cur = readMeta(name, ver);
        let changed = false;
        for (const t of PRL_TARGETS) {
          const ck = incoming[`prlib.${t}.checksum`];
          const sig = incoming[`prlib.${t}.signature`] || '-';
          const curCk = cur[`prlib.${t}.checksum`];
          if (ck === undefined) {
            // omitting an existing target would drop it: reject
            if (curCk) return send(res, 409, 'prebuilt already published\n');
            continue;
          }
          if (!curCk) { changed = true; continue; }
          if (curCk !== ck) {
            return send(res, 409, 'prebuilt already published\n');
          }
          const curSig = cur[`prlib.${t}.signature`] || '-';
          if (curSig !== '-') {
            if (sig !== curSig) {
              return send(res, 409, 'prebuilt already published\n');
            }
          } else if (sig !== '-') {
            changed = true;
          }
        }
        if (!changed) return send(res, 409, 'prebuilt already published\n');
        // store the combined meta; readMeta overlays it on the
        // initial meta, so targets added later merge correctly.
        fs.writeFileSync(path.join(dir, '.pirbaba-prebuilt-meta'), body);
        return send(res, 201, 'created\n');
      }
      if (what === 'prebuilt-complete' && req.method === 'PUT') {
        if (!fs.existsSync(path.join(dir, '.pirbaba-prebuilt-meta'))) {
          return send(res, 404, 'not found\n');
        }
        fs.writeFileSync(path.join(dir, '.pirbaba-prebuilt-complete'), '1\n');
        return send(res, 200, 'ok\n');
      }
      if (what === 'complete' && req.method === 'PUT') {
        if (!fs.existsSync(path.join(dir, '.pirbaba-meta'))) {
          return send(res, 404, 'not found\n');
        }
        fs.writeFileSync(path.join(dir, '.pirbaba-complete'), '1\n');
        return send(res, 200, 'ok\n');
      }
      if (what === 'yank' && req.method === 'PUT') {
        if (!readMeta(name, ver)) return send(res, 404, 'not found\n');
        const v = body.toString('utf8').trim() === '1' ? '1\n' : '0\n';
        fs.writeFileSync(path.join(dir, '.pirbaba-yanked'), v);
        return send(res, 200, 'ok\n');
      }
      return send(res, 405, 'method not allowed\n');
    }
    m = url.match(/^\/packages\/([^/]+)\/([^/]+)\/files\/(.+)$/);
    if (m) {
      const [, name, ver, rel] = m;
      if (!safeName(name) || !safeVer(ver) || !safeRel(rel)) {
        return send(res, 400, 'bad path\n');
      }
      const filePath = path.join(pkgDir(name, ver), rel);
      if (req.method === 'PUT') {
        if (!mayMutate(name, user)) return send(res, 403, 'not an owner\n');
        if (!fs.existsSync(path.join(pkgDir(name, ver), '.pirbaba-meta'))) {
          return send(res, 404, 'not found\n');
        }
        const putTarget = prlTargetForRel(rel);
        if (putTarget && fs.existsSync(filePath)) {
          const meta = readMeta(name, ver);
          if (meta && meta[`prlib.${putTarget}.checksum`]) {
            return send(res, 409, 'prebuilt already published\n');
          }
        }
        if (rel.startsWith('prebuilt/') && !putTarget) {
          return send(res, 400, 'bad prebuilt path\n');
        }
        fs.mkdirSync(path.dirname(filePath), { recursive: true });
        fs.writeFileSync(filePath, body);
        return send(res, 201, 'created\n');
      }
      if (req.method === 'GET') {
        const meta = readMeta(name, ver);
        if (!meta || !fs.existsSync(filePath)) {
          return send(res, 404, 'not found\n');
        }
        if (rel.startsWith('prebuilt/')) {
          const getTarget = prlTargetForRel(rel);
          if (!getTarget || !meta[`prlib.${getTarget}.checksum`]) {
            return send(res, 404, 'not found\n');
          }
        }
        return send(res, 200, fs.readFileSync(filePath));
      }
      return send(res, 405, 'method not allowed\n');
    }
    return send(res, 404, 'not found\n');
  });
}
let server;
if (process.env.PIRBABA_TEST_TLS_CERT && process.env.PIRBABA_TEST_TLS_KEY) {
  server = https.createServer({
    cert: fs.readFileSync(process.env.PIRBABA_TEST_TLS_CERT),
    key: fs.readFileSync(process.env.PIRBABA_TEST_TLS_KEY),
  }, handler);
} else {
  server = http.createServer(handler);
}
server.listen(0, '127.0.0.1', () => {
  fs.writeFileSync(portfile, String(server.address().port) + '\n');
});
