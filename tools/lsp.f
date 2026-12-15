// tools/lsp.f -- minimal Ferrum language server, written in Ferrum.
// Speaks JSON-RPC over stdio: initialize -> capabilities,
// shutdown -> null, exit -> exit 0.
mod ../std/io;
mod ../std/alloc;

fn contains(buf: i64, n: i64, word: &str) -> bool {
    let mut i: i64 = 0;
    while i + word.len() <= n {
        let mut same: bool = true;
        let mut j: i64 = 0;
        while j < word.len() {
            unsafe {
                let p: *mut i64 = (buf + i + j) as *mut i64;
                if (*p & 255) != word[j] {
                    same = false;
                }
            }
            j += 1;
        }
        if same {
            return true;
        }
        i += 1;
    }
    return false;
}

fn reply(body: &str) -> i64 {
    write_str("Content-Length: ");
    print_int(body.len());
    write_str("\r\n\r\n");
    write_str(body);
    return 0;
}

fn main() -> i64 {
    let mut arena: Arena = Arena { base: 0, cap: 0, used: 0 };
    if !arena_init(&mut arena, 1048576) {
        return 1;
    }
    let buf: *mut i64 = arena_alloc(&mut arena, 262144);
    loop {
        unsafe {
            let n: i64 = syscall(0, 0, buf as i64, 262144);
            if n <= 0 {
                return 0;
            }
            if contains(buf as i64, n, "\"exit\"") {
                return 0;
            }
            if contains(buf as i64, n, "\"initialize\"") {
                reply("{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"capabilities\":{\"textDocumentSync\":1},\"serverInfo\":{\"name\":\"ferrum-lsp\",\"version\":\"0.1.0\"}}}");
            }
            if contains(buf as i64, n, "\"shutdown\"") {
                reply("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":null}");
            }
        }
    }
}
