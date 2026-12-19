// Pirbaba step50 TLS interop harness (design slice; no Pirbaba code
// is exercised unless a client command is supplied, see below).
//
// Spawns one `openssl s_server` per scenario, forcing a single
// TLS version / cipher suite / group (or client-cert, resumption,
// IPv6, OCSP-staple, negative) configuration, then runs a client
// against it and reports PASS/FAIL/SKIP per scenario.
//
// Client under test: set PIRBABA_TLS50_CLIENT_CMD (or
// TLS50_CLIENT_CMD) to a shell command template. Placeholders,
// each replaced by a shell-quoted value:
//   {host} {port} {ca} {cert} {key} {servername} {scenario}
//   {session} {url}
// The same values are exported as TLS50_HOST, TLS50_PORT,
// TLS50_CA, TLS50_CLIENT_CERT, TLS50_CLIENT_KEY,
// TLS50_SERVERNAME, TLS50_SCENARIO, TLS50_SESSION, TLS50_URL,
// plus TLS50_RUN (1-based; session-resumption-psk runs the
// client twice against one server with the same {session} path,
// which the client may use to persist its resumption state) and
// TLS50_EXPECT_FAIL=1 on negative scenarios.
// Contract: the client connects to {host}:{port}, verifies the
// server against {ca} for {servername}, presents {cert}/{key}
// only if the server requests a client certificate (they are
// empty on client-cert-missing-rejected), sends
// "GET / HTTP/1.0\r\n\r\n" (or equivalent), exits 0 on success
// and non-zero on any handshake/verification failure. It must
// not retry with a lower TLS version after a failure.
//
// Without a client command (or with --self-test) the harness
// self-tests the server side with `openssl s_client` instead:
// that proves the forced configurations are real and reachable,
// it does NOT prove anything about a Pirbaba client. Self-test
// additionally asserts the negotiated cipher/version printed by
// s_client, HelloRetryRequest (two ClientHello messages in the
// server -msg log) and session reuse ("Reused").
//
// Usage:
//   node tests/tls50_interop.js [--list] [--self-test]
//                               [--only name[,name...]] [name...]
// Env: TLS50_TIMEOUT_MS (per client run, default 10000),
//      TLS50_REQUIRE_HRR=1 (external client: hrr-* scenarios
//        fail unless the server log shows two ClientHellos),
//      TLS50_REQUIRE_RESUMPTION=1 (external client: second
//        resumption run must print reused/resumption/psk-accepted),
//      TLS50_KEEP_TMP=1 (keep generated certs/logs, print path).
// Exit status: 0 iff no scenario FAILs (SKIP is not a failure;
// it means this openssl could not force the configuration).
'use strict';
const { spawn, spawnSync } = require('child_process');
const fs = require('fs');
const net = require('net');
const os = require('os');
const path = require('path');

const TIMEOUT = parseInt(process.env.TLS50_TIMEOUT_MS || '10000', 10);
const clientCmd =
  process.env.PIRBABA_TLS50_CLIENT_CMD || process.env.TLS50_CLIENT_CMD || '';
const args = process.argv.slice(2);
const selfTest = args.includes('--self-test') || !clientCmd;
let only = null;
for (let i = 0; i < args.length; i++) {
  if (args[i] === '--only' && args[i + 1]) only = args[++i].split(',');
  else if (args[i].startsWith('--only=')) only = args[i].slice(7).split(',');
  else if (!args[i].startsWith('--')) (only = only || []).push(args[i]);
}

// Scenario table. `server` is extra s_server args; `cipher` and
// `version` are asserted against s_client output in self-test.
const S = (name, desc, o) => Object.assign({ name, desc }, o);
const SCENARIOS = [
  S('tls13-aes128-gcm-sha256', 'TLS1.3 TLS_AES_128_GCM_SHA256 (0x1301)',
    { server: ['-tls1_3', '-ciphersuites', 'TLS_AES_128_GCM_SHA256'],
      cipher: 'TLS_AES_128_GCM_SHA256', version: 'TLSv1.3' }),
  S('tls13-aes256-gcm-sha384', 'TLS1.3 TLS_AES_256_GCM_SHA384 (0x1302)',
    { server: ['-tls1_3', '-ciphersuites', 'TLS_AES_256_GCM_SHA384'],
      cipher: 'TLS_AES_256_GCM_SHA384', version: 'TLSv1.3' }),
  S('tls13-chacha20-poly1305-sha256', 'TLS1.3 TLS_CHACHA20_POLY1305_SHA256 (0x1303, step49 baseline)',
    { server: ['-tls1_3', '-ciphersuites', 'TLS_CHACHA20_POLY1305_SHA256'],
      cipher: 'TLS_CHACHA20_POLY1305_SHA256', version: 'TLSv1.3' }),
  S('tls13-ecdsa-p256-cert', 'TLS1.3 with ECDSA P-256 server certificate',
    { cert: 'ec', server: ['-tls1_3'],
      cipher: null, version: 'TLSv1.3' }),
  S('tls13-group-x25519', 'TLS1.3 group x25519 (29) only',
    { server: ['-tls1_3', '-groups', 'X25519'], version: 'TLSv1.3' }),
  S('tls13-group-secp256r1', 'TLS1.3 group secp256r1 (23) only',
    { server: ['-tls1_3', '-groups', 'secp256r1'], version: 'TLSv1.3' }),
  S('tls13-group-secp384r1', 'TLS1.3 group secp384r1 (24) only',
    { server: ['-tls1_3', '-groups', 'secp384r1'], version: 'TLSv1.3' }),
  S('tls13-group-x448', 'TLS1.3 group x448 (30) only',
    { server: ['-tls1_3', '-groups', 'X448'], version: 'TLSv1.3' }),
  // HRR: server accepts only a group the client advertises in
  // supported_groups but (per docs/TLS50_PROTOCOL.md) does not
  // send an initial key_share for, so the server must retry.
  // Self-test forces the same shape via s_client -groups.
  S('hrr-secp384r1', 'HelloRetryRequest selecting secp384r1',
    { server: ['-tls1_3', '-groups', 'secp384r1'], version: 'TLSv1.3',
      hrr: true, selfGroups: 'X25519:secp384r1' }),
  S('hrr-x448', 'HelloRetryRequest selecting x448',
    { server: ['-tls1_3', '-groups', 'X448'], version: 'TLSv1.3',
      hrr: true, selfGroups: 'X25519:X448' }),
  S('tls12-ecdhe-rsa-aes128-gcm-sha256', 'TLS1.2 ECDHE-RSA-AES128-GCM-SHA256 (0xc02f)',
    { server: ['-tls1_2', '-cipher', 'ECDHE-RSA-AES128-GCM-SHA256'],
      cipher: 'ECDHE-RSA-AES128-GCM-SHA256', version: 'TLSv1.2' }),
  S('tls12-ecdhe-rsa-aes256-gcm-sha384', 'TLS1.2 ECDHE-RSA-AES256-GCM-SHA384 (0xc030)',
    { server: ['-tls1_2', '-cipher', 'ECDHE-RSA-AES256-GCM-SHA384'],
      cipher: 'ECDHE-RSA-AES256-GCM-SHA384', version: 'TLSv1.2' }),
  S('tls12-ecdhe-rsa-chacha20-poly1305', 'TLS1.2 ECDHE-RSA-CHACHA20-POLY1305 (0xcca8)',
    { server: ['-tls1_2', '-cipher', 'ECDHE-RSA-CHACHA20-POLY1305'],
      cipher: 'ECDHE-RSA-CHACHA20-POLY1305', version: 'TLSv1.2' }),
  S('tls12-ecdhe-ecdsa-aes128-gcm-sha256', 'TLS1.2 ECDHE-ECDSA-AES128-GCM-SHA256 (0xc02b)',
    { cert: 'ec', server: ['-tls1_2', '-cipher', 'ECDHE-ECDSA-AES128-GCM-SHA256'],
      cipher: 'ECDHE-ECDSA-AES128-GCM-SHA256', version: 'TLSv1.2' }),
  S('tls12-ecdhe-ecdsa-aes256-gcm-sha384', 'TLS1.2 ECDHE-ECDSA-AES256-GCM-SHA384 (0xc02c)',
    { cert: 'ec', server: ['-tls1_2', '-cipher', 'ECDHE-ECDSA-AES256-GCM-SHA384'],
      cipher: 'ECDHE-ECDSA-AES256-GCM-SHA384', version: 'TLSv1.2' }),
  S('tls12-ecdhe-ecdsa-chacha20-poly1305', 'TLS1.2 ECDHE-ECDSA-CHACHA20-POLY1305 (0xcca9)',
    { cert: 'ec', server: ['-tls1_2', '-cipher', 'ECDHE-ECDSA-CHACHA20-POLY1305'],
      cipher: 'ECDHE-ECDSA-CHACHA20-POLY1305', version: 'TLSv1.2' }),
  S('tls12-group-secp384r1', 'TLS1.2 ECDHE group secp384r1 only',
    { server: ['-tls1_2', '-cipher', 'ECDHE-RSA-AES128-GCM-SHA256',
               '-groups', 'secp384r1'],
      cipher: 'ECDHE-RSA-AES128-GCM-SHA256', version: 'TLSv1.2' }),
  S('tls12-group-x448', 'TLS1.2 ECDHE group x448 only',
    { server: ['-tls1_2', '-cipher', 'ECDHE-RSA-AES128-GCM-SHA256',
               '-groups', 'X448'],
      cipher: 'ECDHE-RSA-AES128-GCM-SHA256', version: 'TLSv1.2' }),
  S('client-cert-required', 'TLS1.3 server requires a client certificate',
    { server: ['-tls1_3', '-Verify', '1'], clientCert: true,
      version: 'TLSv1.3' }),
  S('client-cert-missing-rejected', 'client without certificate is rejected (alert 116)',
    { server: ['-tls1_3', '-Verify', '1'], clientCert: false,
      expectFail: true }),
  S('session-resumption-psk', 'TLS1.3 NewSessionTicket then PSK resumption (2 runs, same session path)',
    { server: ['-tls1_3', '-num_tickets', '2'], runs: 2, session: true,
      version: 'TLSv1.3' }),
  S('ipv6-loopback-tls13', 'TLS1.3 over IPv6 ::1 (SAN IP:::1)',
    { host: '::1', server: ['-tls1_3',
      '-ciphersuites', 'TLS_AES_128_GCM_SHA256'],
      cipher: 'TLS_AES_128_GCM_SHA256', version: 'TLSv1.3' }),
  S('ocsp-stapled-good', 'TLS1.3 with stapled OCSP response (status good)',
    { server: ['-tls1_3', '-status_file', '@OCSP_DER@'], ocsp: true,
      version: 'TLSv1.3' }),
  S('wrong-ca-rejected', 'server chain under a different CA is rejected',
    { server: ['-tls1_3'], wrongCa: true, expectFail: true }),
  S('downgrade-tls11-only-rejected', 'TLS1.1-only server is rejected (no version fallback)',
    { server: ['-tls1_1', '-cipher', 'ALL:@SECLEVEL=0'], expectFail: true }),
];

if (args.includes('--list')) {
  for (const s of SCENARIOS) console.log(`${s.name}\t${s.desc}`);
  process.exit(0);
}

function sh(cmd, argv, opts) {
  const r = spawnSync(cmd, argv, Object.assign({ encoding: 'utf8' }, opts));
  if (r.error) throw r.error;
  return r;
}
function must(cmd, argv, opts) {
  const r = sh(cmd, argv, opts);
  if (r.status !== 0)
    throw new Error(`${cmd} ${argv.join(' ')} failed: ${r.stderr || r.stdout}`);
  return r;
}
function freePort(host) {
  return new Promise((resolve, reject) => {
    const srv = net.createServer();
    srv.once('error', reject);
    srv.listen(0, host, () => {
      const p = srv.address().port;
      srv.close(() => resolve(p));
    });
  });
}
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const quote = (v) => `'${String(v).replace(/'/g, `'\\''`)}'`;

let tmp, certs;
function makeCerts() {
  tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'tls50-interop-'));
  const cnf = path.join(tmp, 'ca.cnf');
  fs.writeFileSync(cnf, [
    '[req]', 'distinguished_name=dn', 'x509_extensions=v3_ca', 'prompt=no',
    '[dn]', 'CN=tls50-ca',
    '[v3_ca]', 'basicConstraints=critical,CA:TRUE',
    'keyUsage=critical,keyCertSign,cRLSign', 'subjectKeyIdentifier=hash',
    '[leaf]', 'basicConstraints=critical,CA:FALSE',
    'keyUsage=critical,digitalSignature,keyEncipherment',
    'extendedKeyUsage=serverAuth,clientAuth',
    'subjectAltName=DNS:localhost,IP:127.0.0.1,IP:::1',
    'subjectKeyIdentifier=hash', 'authorityKeyIdentifier=keyid',
    '[ocsp]', 'basicConstraints=critical,CA:FALSE',
    'keyUsage=critical,digitalSignature',
    'extendedKeyUsage=critical,OCSPSigning',
    'subjectKeyIdentifier=hash', 'authorityKeyIdentifier=keyid',
    '1.3.6.1.5.5.7.48.1.5=DER:05:00', '',
  ].join('\n'));
  const p = (n) => path.join(tmp, n);
  const ca = (name, cn) => {
    must('openssl', ['req', '-x509', '-newkey', 'rsa:2048', '-keyout',
      p(name + '.key'), '-out', p(name + '.crt'), '-days', '2', '-nodes',
      '-subj', `/CN=${cn}`, '-config', cnf]);
  };
  const leaf = (name, cn, ext, keyArgs) => {
    must('openssl', ['req', '-newkey', ...keyArgs, '-keyout', p(name + '.key'),
      '-out', p(name + '.csr'), '-nodes', '-subj', `/CN=${cn}`]);
    must('openssl', ['x509', '-req', '-in', p(name + '.csr'), '-CA',
      p('ca.crt'), '-CAkey', p('ca.key'), '-CAcreateserial', '-out',
      p(name + '.crt'), '-days', '2', '-extensions', ext, '-extfile', cnf]);
  };
  ca('ca', 'tls50-ca');
  ca('other-ca', 'tls50-other-ca');
  leaf('srv-rsa', 'localhost', 'leaf', ['rsa:2048']);
  leaf('srv-ec', 'localhost', 'leaf', ['ec', '-pkeyopt', 'ec_paramgen_curve:P-256']);
  leaf('client', 'tls50-client', 'leaf', ['rsa:2048']);
  leaf('ocsp', 'tls50-ocsp', 'ocsp', ['rsa:2048']);
  certs = {
    ca: p('ca.crt'), otherCa: p('other-ca.crt'),
    rsa: { crt: p('srv-rsa.crt'), key: p('srv-rsa.key') },
    ec: { crt: p('srv-ec.crt'), key: p('srv-ec.key') },
    client: { crt: p('client.crt'), key: p('client.key') },
    ocspDer: null,
  };
  return makeOcsp(p);
}

// Best-effort stapled response: run a one-shot OCSP responder and
// capture its signed "good" response for the RSA server cert.
async function makeOcsp(p) {
  try {
    const serial = must('openssl', ['x509', '-in', certs.rsa.crt,
      '-noout', '-serial']).stdout.trim().split('=')[1];
    fs.writeFileSync(p('index.txt'),
      `V\t270101000000Z\t\t${serial}\tunknown\t/CN=localhost\n`);
    const port = await freePort('127.0.0.1');
    const responder = spawn('openssl', ['ocsp', '-port', String(port),
      '-index', p('index.txt'), '-CA', certs.ca, '-rsigner', p('ocsp.crt'),
      '-rkey', p('ocsp.key'), '-nrequest', '1'],
      { stdio: ['ignore', 'pipe', 'pipe'] });
    let log = '';
    responder.stdout.on('data', (d) => { log += d; });
    responder.stderr.on('data', (d) => { log += d; });
    await sleep(700);
    const r = sh('openssl', ['ocsp', '-issuer', certs.ca, '-cert',
      certs.rsa.crt, '-url', `http://127.0.0.1:${port}`, '-respout',
      p('ocsp.der'), '-CAfile', certs.ca], { timeout: 8000 });
    try { responder.kill('SIGKILL'); } catch (e) { /* already gone */ }
    if (r.status === 0 && fs.existsSync(p('ocsp.der')))
      certs.ocspDer = p('ocsp.der');
    else certs.ocspError = (r.stderr || r.stdout || log).trim().split('\n')[0];
  } catch (e) {
    certs.ocspError = String(e.message || e);
  }
}

function startServer(scn, host, port) {
  const cert = certs[scn.cert || 'rsa'];
  const accept = host.includes(':') ? `[${host}]:${port}` : String(port);
  const extra = scn.server.map((a) => (a === '@OCSP_DER@' ? certs.ocspDer : a));
  const argv = ['s_server', '-accept', accept, '-cert', cert.crt,
    '-key', cert.key, '-CAfile', certs.ca, '-www', '-msg', ...extra];
  const proc = spawn('openssl', argv, { stdio: ['ignore', 'pipe', 'pipe'] });
  let log = '';
  proc.stdout.on('data', (d) => { log += d; });
  proc.stderr.on('data', (d) => { log += d; });
  const ready = new Promise((resolve) => {
    const t0 = Date.now();
    const tick = () => {
      if (/\bACCEPT\b/.test(log)) return resolve(true);
      if (proc.exitCode !== null) return resolve(false);
      if (Date.now() - t0 > 6000) return resolve(false);
      setTimeout(tick, 40);
    };
    tick();
  });
  return { proc, ready, log: () => log };
}

function runExternal(scn, ctx, run) {
  const vals = {
    host: ctx.host, port: ctx.port, ca: ctx.ca,
    cert: ctx.clientCert ? certs.client.crt : '',
    key: ctx.clientCert ? certs.client.key : '',
    servername: 'localhost', scenario: scn.name,
    session: ctx.session,
    url: `https://${ctx.host.includes(':') ? `[${ctx.host}]` : ctx.host}:${ctx.port}/`,
  };
  const cmd = clientCmd.replace(/\{(\w+)\}/g, (m, k) =>
    (k in vals ? quote(vals[k]) : m));
  const env = Object.assign({}, process.env, {
    TLS50_HOST: ctx.host, TLS50_PORT: String(ctx.port), TLS50_CA: ctx.ca,
    TLS50_CLIENT_CERT: vals.cert, TLS50_CLIENT_KEY: vals.key,
    TLS50_SERVERNAME: 'localhost', TLS50_SCENARIO: scn.name,
    TLS50_SESSION: ctx.session, TLS50_URL: vals.url,
    TLS50_RUN: String(run),
    TLS50_EXPECT_FAIL: scn.expectFail ? '1' : '0',
  });
  return new Promise((resolve) => {
    const proc = spawn('/bin/sh', ['-c', cmd],
      { env, stdio: ['ignore', 'pipe', 'pipe'] });
    let out = '';
    proc.stdout.on('data', (d) => { out += d; });
    proc.stderr.on('data', (d) => { out += d; });
    const timer = setTimeout(() => {
      try { proc.kill('SIGKILL'); } catch (e) { /* gone */ }
    }, TIMEOUT);
    proc.on('close', (code) => {
      clearTimeout(timer);
      resolve({ code: code === null ? -1 : code, out });
    });
    proc.on('error', (e) => {
      clearTimeout(timer);
      resolve({ code: -1, out: out + String(e) });
    });
  });
}

function runSelf(scn, ctx, run) {
  const connect = ctx.host.includes(':')
    ? `[${ctx.host}]:${ctx.port}` : `${ctx.host}:${ctx.port}`;
  const argv = ['s_client', '-connect', connect, '-servername', 'localhost',
    '-CAfile', ctx.ca, '-verify_return_error', '-verify_hostname',
    'localhost', '-ign_eof', '-msg'];
  if (ctx.clientCert) argv.push('-cert', certs.client.crt, '-key', certs.client.key);
  if (scn.selfGroups) argv.push('-groups', scn.selfGroups);
  if (scn.ocsp) argv.push('-status');
  if (scn.session) {
    if (run > 1 && fs.existsSync(ctx.session))
      argv.push('-sess_in', ctx.session);
    argv.push('-sess_out', ctx.session);
  }
  return new Promise((resolve) => {
    const proc = spawn('openssl', argv, { stdio: ['pipe', 'pipe', 'pipe'] });
    let out = '', done = false, httpAt = 0;
    const finish = (code) => {
      if (done) return;
      done = true;
      clearTimeout(timer);
      try { proc.kill('SIGKILL'); } catch (e) { /* gone */ }
      resolve({ code, out });
    };
    const timer = setTimeout(() => finish(-2), TIMEOUT);
    const onData = (d) => {
      out += d;
      if (!httpAt && out.includes('HTTP/1.0 200')) httpAt = Date.now();
      // Give a resumption ticket time to arrive on run 1.
      const grace = scn.session && run === 1 ? 700 : 150;
      if (httpAt && Date.now() - httpAt > grace) finish(0);
    };
    proc.stdout.on('data', onData);
    proc.stderr.on('data', onData);
    const poll = setInterval(() => {
      if (done) return clearInterval(poll);
      onData('');
    }, 100);
    proc.on('close', (code) => {
      clearInterval(poll);
      // HTTP already seen means the handshake+data plane worked,
      // whatever s_client exits with after we close stdin.
      finish(httpAt ? 0 : (code === null ? -1 : code));
    });
    proc.on('error', (e) => { out += String(e); finish(-1); });
    proc.stdin.write('GET / HTTP/1.0\r\nHost: localhost\r\n\r\n');
  });
}

async function runScenario(scn) {
  if (scn.ocsp && !certs.ocspDer)
    return ['SKIP', `no OCSP response generated (${certs.ocspError || 'unknown'})`];
  const host = scn.host || '127.0.0.1';
  let port;
  try { port = await freePort(host); }
  catch (e) { return ['SKIP', `cannot bind ${host}: ${e.message}`]; }
  const srv = startServer(scn, host, port);
  try {
    if (!(await srv.ready)) {
      const log = srv.log();
      if (/unknown|no cipher|unsupported|invalid/i.test(log))
        return ['SKIP', 'openssl cannot force this configuration: ' +
          log.trim().split('\n').slice(-1)[0]];
      return ['FAIL', 'server did not start: ' +
        log.trim().split('\n').slice(-2).join(' | ')];
    }
    const ctx = {
      host, port,
      ca: scn.wrongCa ? certs.otherCa : certs.ca,
      clientCert: scn.clientCert !== false,
      session: path.join(tmp, `${scn.name}.session`),
    };
    const runs = scn.runs || 1;
    const results = [];
    for (let run = 1; run <= runs; run++) {
      results.push(selfTest ? await runSelf(scn, ctx, run)
                            : await runExternal(scn, ctx, run));
      await sleep(120);
    }
    const log = srv.log();
    const hellos = (log.match(/ClientHello/g) || []).length;
    const last = results[results.length - 1];
    const tail = (last.out || '').trim().split('\n').slice(-3).join(' | ');
    if (scn.expectFail) {
      if (hellos === 0)
        return ['FAIL', 'inconclusive: server saw no ClientHello'];
      return last.code !== 0
        ? ['PASS', `client rejected as required (exit ${last.code})`]
        : ['FAIL', 'client accepted a handshake it must reject'];
    }
    for (let i = 0; i < results.length; i++) {
      if (results[i].code !== 0)
        return ['FAIL', `run ${i + 1} exit ${results[i].code}: ` +
          (results[i].out || '').trim().split('\n').slice(-3).join(' | ')];
    }
    if (hellos === 0)
      return ['FAIL', 'client exited 0 but server saw no ClientHello'];
    const notes = [];
    if (selfTest) {
      if (!/Verify return code: 0/.test(last.out))
        return ['FAIL', `s_client verification not ok: ${tail}`];
      if (scn.version && !last.out.includes(scn.version))
        return ['FAIL', `expected ${scn.version}: ${tail}`];
      if (scn.cipher && !last.out.includes(scn.cipher))
        return ['FAIL', `expected cipher ${scn.cipher}: ${tail}`];
      if (scn.cipher) notes.push(scn.cipher);
      if (scn.ocsp && !/Cert Status: good/.test(last.out))
        return ['FAIL', 'stapled OCSP status not good / not presented'];
      if (scn.ocsp) notes.push('ocsp=good');
    }
    if (scn.hrr) {
      const observed = hellos >= 2;
      notes.push(`hrr=${observed ? 'observed' : 'NOT-observed'}`);
      if ((selfTest || process.env.TLS50_REQUIRE_HRR === '1') && !observed)
        return ['FAIL', 'handshake ok but no HelloRetryRequest happened'];
    }
    if (scn.session) {
      const reused = /Reused,|resumption|psk[^\n]*accept/i.test(last.out);
      notes.push(`resumed=${reused ? 'observed' : 'NOT-observed'}`);
      if ((selfTest || process.env.TLS50_REQUIRE_RESUMPTION === '1') && !reused)
        return ['FAIL', 'second run ok but session was not reused'];
    }
    return ['PASS', notes.join(' ') || scn.desc];
  } finally {
    try { srv.proc.kill('SIGKILL'); } catch (e) { /* gone */ }
  }
}

(async () => {
  const ver = sh('openssl', ['version']);
  if (ver.status !== 0) {
    console.error('FAIL openssl CLI not available');
    process.exit(1);
  }
  console.log(`# tls50 interop: ${ver.stdout.trim()}; client=` +
    (selfTest ? 'openssl s_client (SELF-TEST, server side only)'
              : 'PIRBABA_TLS50_CLIENT_CMD'));
  await makeCerts();
  const selected = SCENARIOS.filter((s) => !only || only.includes(s.name));
  if (only) {
    const known = new Set(SCENARIOS.map((s) => s.name));
    for (const n of only)
      if (!known.has(n)) console.log(`SKIP ${n} — unknown scenario`);
  }
  let pass = 0, fail = 0, skip = 0;
  for (const scn of selected) {
    let status, detail;
    try { [status, detail] = await runScenario(scn); }
    catch (e) { status = 'FAIL'; detail = String(e.message || e); }
    if (status === 'PASS') pass++;
    else if (status === 'SKIP') skip++;
    else fail++;
    console.log(`${status} ${scn.name} — ${detail}`);
  }
  console.log(`# ${pass} pass, ${fail} fail, ${skip} skip, ` +
    `${selected.length} scenarios`);
  if (process.env.TLS50_KEEP_TMP === '1') console.log(`# tmp kept: ${tmp}`);
  else fs.rmSync(tmp, { recursive: true, force: true });
  process.exit(fail ? 1 : 0);
})().catch((e) => {
  console.error(`FAIL harness: ${e.stack || e}`);
  process.exit(1);
});
