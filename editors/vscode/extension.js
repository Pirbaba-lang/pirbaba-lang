// Pirbaba VSCode extension: minimal LSP client (no npm deps).
// Spawns `pirbaba lsp`, maps publishDiagnostics/hover/completion.
const vscode = require('vscode');
const { spawn } = require('child_process');

let proc = null, buf = Buffer.alloc(0), nextId = 1;
const pending = new Map();
let diagnostics = null;

function send(obj) {
  const s = JSON.stringify(obj);
  proc.stdin.write(`Content-Length: ${Buffer.byteLength(s)}\r\n\r\n${s}`);
}
function request(method, params) {
  return new Promise(resolve => {
    const id = nextId++;
    pending.set(id, resolve);
    send({ jsonrpc: '2.0', id, method, params });
  });
}
function onData(d) {
  buf = Buffer.concat([buf, d]);
  while (true) {
    const s = buf.toString();
    const m = s.match(/Content-Length: (\d+)\r\n\r\n/);
    if (!m) return;
    const len = +m[1], start = m[0].length;
    if (buf.length < start + len) return;
    const msg = JSON.parse(buf.slice(start, start + len).toString());
    buf = buf.slice(start + len);
    if (msg.id !== undefined && pending.has(msg.id)) {
      pending.get(msg.id)(msg.result);
      pending.delete(msg.id);
    } else if (msg.method === 'textDocument/publishDiagnostics') {
      const uri = vscode.Uri.parse(msg.params.uri);
      const diags = msg.params.diagnostics.map(x => new vscode.Diagnostic(
        new vscode.Range(x.range.start.line, x.range.start.character,
                         x.range.end.line, x.range.end.character),
        x.message, vscode.DiagnosticSeverity.Error));
      diagnostics.set(uri, diags);
    }
  }
}
function syncDoc(doc, method) {
  if (doc.languageId !== 'pirbaba') return;
  if (method === 'textDocument/didOpen') {
    send({ jsonrpc: '2.0', method, params: { textDocument: {
      uri: doc.uri.toString(), languageId: 'pirbaba',
      version: doc.version, text: doc.getText() } } });
  } else if (method === 'textDocument/didChange') {
    send({ jsonrpc: '2.0', method, params: {
      textDocument: { uri: doc.uri.toString(), version: doc.version },
      contentChanges: [{ text: doc.getText() }] } });
  } else {
    send({ jsonrpc: '2.0', method, params: { textDocument: { uri: doc.uri.toString() } } });
  }
}
async function activate(ctx) {
  diagnostics = vscode.languages.createDiagnosticCollection('pirbaba');
  ctx.subscriptions.push(diagnostics);
  const serverPath = vscode.workspace.getConfiguration('pirbaba').get('serverPath') || 'pirbaba';
  proc = spawn(serverPath, ['lsp']);
  proc.stdout.on('data', onData);
  await request('initialize', { processId: process.pid, capabilities: {} });
  send({ jsonrpc: '2.0', method: 'initialized', params: {} });
  vscode.workspace.textDocuments.forEach(d => syncDoc(d, 'textDocument/didOpen'));
  ctx.subscriptions.push(
    vscode.workspace.onDidOpenTextDocument(d => syncDoc(d, 'textDocument/didOpen')),
    vscode.workspace.onDidChangeTextDocument(e => syncDoc(e.document, 'textDocument/didChange')),
    vscode.workspace.onDidCloseTextDocument(d => syncDoc(d, 'textDocument/didClose')),
    vscode.languages.registerHoverProvider('pirbaba', {
      async provideHover(doc, pos) {
        const r = await request('textDocument/hover', {
          textDocument: { uri: doc.uri.toString() },
          position: { line: pos.line, character: pos.character } });
        if (!r || !r.contents) return null;
        return new vscode.Hover(new vscode.MarkdownString(r.contents.value));
      }
    }),
    vscode.languages.registerCompletionItemProvider('pirbaba', {
      async provideCompletionItems(doc, pos) {
        const r = await request('textDocument/completion', {
          textDocument: { uri: doc.uri.toString() },
          position: { line: pos.line, character: pos.character } });
        if (!r) return [];
        return r.map(x => {
          const item = new vscode.CompletionItem(x.label, x.kind);
          item.detail = x.detail;
          return item;
        });
      }
    }, '.')
  );
}
async function deactivate() {
  if (!proc) return;
  try { await request('shutdown', null); send({ jsonrpc: '2.0', method: 'exit' }); } catch (e) {}
  proc.kill();
}
module.exports = { activate, deactivate };
