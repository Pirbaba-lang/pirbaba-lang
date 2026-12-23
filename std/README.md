# Pirbaba core std

`use std;` / `byabohar std;` / `ব্যবহার std;` — or one module:
`use vec;`, `use std::vec;`, `mod vec;` (same splice, deduped, cycle-safe).
Search: input dir, input dir/std, cwd/std, input dir/../std.

Every public name exists in English, Bangla script and Banglish 1:1:1
(e.g. `Vec`/`ভেক্টর`/`vektor`, `vec_push`/`ভেক্টর_ঢোকাও`/`vektor_dhokao`,
`println`/`ছাপাও_লাইন`/`chhapao_line`).

| Module | Types | Functions |
|---|---|---|
| alloc | — | std_alloc, std_free, std_extend (bump arena over brk, in-place brk-top grow) |
| io | — | print, println, print_i64, println_i64, eprint, eprintln, print_f64, println_f64, parse_f64 (দশমিক৬৪_ছাপাও/ছাপাও_লাইন/পড়ো, doshomik64_chhapao/chhapao_line/poro) |
| vec | Vec<T> | vec_init/push/get/at/set/len/pop/clear/free + push_ref/get_ref/set_ref/pop_ref (at = bounds-trap, exit 101 OOB); ref API is move semantics (CL25): push_ref/set_ref take &mut T and zero the source, get_ref/pop_ref move out zeroing the slot and dropping dst's old value, clear/free/scope-exit drop remaining droppable elements exactly once; scalar API is scalar-only |
| string | String | string_init/push_str/push_byte/len/as_str (borrowed &str view, no copy)/byte/eq_str/clear/free, char_count/char_at/push_char + str_char_count/str_char_at (UTF-8, ), print_string, println_string |
| unicode | — | unicode_is_alpha/is_digit/is_alnum/is_space/is_upper/is_lower/is_mark/is_word(cp), unicode_to_lower/to_upper(cp) (simple 1:1 case mapping), unicode_utf8_len(cp), unicode_version() = "15.0.0", char_width(cp) (Wide/Fullwidth 2, marks/format/controls 0, else 1), grapheme_next(t, start)/grapheme_count(t)/grapheme_width(t, start)/str_width(t) (UAX #29 subset: extend/ZWJ/RI-pair/CRLF/virama conjuncts; অক্ষর_প্রস্থ, গ্রাফিম_পরের/গণনা/প্রস্থ, লেখা_প্রস্থ; okkhor_prostho, grafim_porer/gona/prostho, lekha_prostho), string_lowercase/string_uppercase(src, dst) + str_lowercase/str_uppercase(t, dst) (dst cleared first); full-codespace category tables (alpha L*, digit Nd, upper Lu, lower Ll, mark M*, space White_Space; Bangla letters alpha, vowel signs/virama marks, ০-৯ digits), generated from Python unicodedata Unicode 15.0.0 and committed as base-92 packed range records + binary search; ইউনিকোড_বর্ণ_কি/অঙ্ক_কি/বর্ণাঙ্ক_কি/ফাঁক_কি/বড়হাতের_কি/ছোটহাতের_কি/সংযোজক_চিহ্ন_কি/শব্দ_কি/ছোটহাতের_করো/বড়হাতের_করো/ইউটিএফ৮_দৈর্ঘ্য/সংস্করণ + নিজলেখা_ছোটহাতের_করো/বড়হাতের_করো, লেখা_ছোটহাতের_করো/বড়হাতের_করো; iunikod_borno_ki/onko_ki/bornanko_ki/fank_ki/borohater_ki/chhotohater_ki/shongjojak_chinho_ki/shobdo_ki/chhotohater_koro/borohater_koro/utf8_doirgho/shongskoron + nijlekha_chhotohater_koro/borohater_koro, lekha_chhotohater_koro/borohater_koro |
| map | Map<K, V> | map_init/put/get/contains/remove/len/clear/free + put_ref/get_ref; ref API is move semantics (CL25): put_ref takes &mut V and zeroes the source (overwrite drops the old value), get_ref moves out and removes the entry, remove/clear/free/scope-exit drop live droppable values exactly once |
| box | Box | box_init/get/set/free |
| file | — | file_write, file_write_bytes(path, ptr, len) (CL24; e.g. str_ptr(string_as_str(&s)) + string_len(&s); negative len or null ptr with len>0 is Err(-1)), file_read, file_exists, file_remove; ফাইল_লেখো_বাইট / fail_lekho_bait |
| fs | FileInfo, DirReader, FileReader, FileMap (ফাইলতথ্য/ডিরপাঠক/ফাইলপাঠক/ফাইলমানচিত্র, failtottho/dirpathok/failpathok/failmanchitro) | file_info/file_info_link (stat/lstat: mode/size/mtime/ino/dev/atime/ctime via file_info_* and stat_atime/stat_ctime, is_dir/is_file/is_link), path_is_dir/file/link, dir_open/dir_next/dir_entry_type/dir_entry_ino/dir_close/dir_list (getdents64, raw d_type 4/8/10), file_reader_open/read/close (chunked append), file_map_open/len/byte/copy/close (mmap), args_count/arg_len/arg_copy/arg_eq/args_all (argv bytes), signal_ignore/signal_default/sigpipe_ignore, memchr_str/memchr_string/memchr_string_from (SSE2 SIMD byte scan, 32B/iter); Bangla ফাইল_তথ্য/ডির_*/যুক্তি_*/সিগন্যাল_*/মেমচর_*, Banglish fail_tottho/dir_*/jukti_*/signal_*/memchr_*; Linux x86-64 only, errors negative errno, names/argv are bytes, Vec<String> elements are dropped exactly once (CL25) |
| regex | Regex (রেজেক্স/regeks) | regex_new/compile/compile_string/is_match/is_match_string/find/find_string (leftmost-longest span), regex_find_first/find_first_string/find_first_from/find_from (leftmost-first priority span, lazy quantifiers), regex_match_start/end/free; byte-oriented Thompson NFA/Pike VM, no backtracking, classes/anchors/alternation/groups/(?:)/(?i)/{m,n}/\d\w\s\b (ASCII-only byte classes and (?i) fold; Unicode classification/case lives in unicode, the byte VM does not use it yet), no capture-group API, span search rescans per start (worst O(n^2)); রেজেক্স_*/regeks_* |
| net | TcpListener, TcpStream, UdpSocket, Ipv4Addr, TlsClient | tcp_listen/port/accept/connect/send/send_bytes/recv/close_stream/close_listener (blocking TCP/IPv4, ); udp_bind/port/connect/send_to/send_to_bytes/recv_from/send/send_bytes/recv/set_timeout_ms/close, dns_parse_ipv4/build_query/build_a_response/parse_a_response/parse_resolv_conf/nameserver/resolve_a/resolve_a_server, tls_supported/record_build/record_parse/build_client_hello/parse_server_hello/parse_alert/probe/connect/connect_ca/connect_host/connect_host_ca/connect6/connect6_ca/send/send_bytes/recv/error/close/dispose + session/client-cert/OCSP/negotiation accessors, ipv6_*/tcp6_*/dns_*_aaaa (Bangla টিসিপি_*/ইউডিপি_*/ডিএনএস_*/টিএলএস_*, Banglish tcp_*/udp_*/dns_*/tls_*) |
| websocket | WsClient (ওয়েবসকেট_ক্লায়েন্ট/websocket_klayent) | ws_client_new/connect/connect_ca/connect_host/connect_host_ca/set_path/add_header/set_subprotocol/set_timeout_ms/set_ca_path/reconnect/reconnect_ca/send_text/send_begin/send_push/send_binary/send_ping/send_pong/recv_message/recv_len/recv_byte/close/close_with/last_close_code/is_connected/dispose/accept_key/encode_frame (Bangla ওয়েবসকেট_*, Banglish websocket_*) |
| thread | Thread, Atomic, Mutex, Channel | thread_spawn (compiler form, derived Send/Sync: scalar or &T with T: Sync), thread_join/detach/yield/sleep_ms, atomic_init/get/set/fetch_add/fetch_sub/compare_exchange/swap_value/free, mutex_init/lock/try_lock/unlock/free, channel_init/send/recv/close/len/free |
| json | Json (জেসন/jeson) | json_new/parse/parse_string/root/error_pos/kind/is_null/is_bool/is_int/is_float/is_string/is_array/is_object/as_int/as_float/as_bool/as_string/key/len/at/get/stringify/clear/free (flat arena DOM, node index -1 invalid, kinds 0-6; depth cap 128, malformed -> false; i64 integral else f64, naive float parse, 15-digit stringify, no builder; জেসন_*/jeson_*) |
| http | HttpRequest, HttpResponse (এইচটিটিপি_অনুরোধ/উত্তর, http_onurodh/http_uttor) | http_request_new/set_path/set_headers/set_body/set_port/set_post/set_tls/set_proxy/execute/clear/free, http_response_new/clear/free, http_status/body_len/body/header/parse_response, http_get/https_get (HTTP/1.1 GET/POST, custom headers, Content-Length + chunked, HTTPS via verified TlsClient; proxy via set_proxy("http://user:pass@host:port") or https_proxy/http_proxy env (CONNECT+Basic auth for HTTPS, absolute-form for HTTP; tls_connect_proxy/টিএলএস_যোগ_প্রক্সি/tls_jog_proksi); string_utf8_valid/str_utf8_valid strict UTF-8 check; no redirects/cookies/compression/timeouts; এইচটিটিপি_*/http_*) |
| dl (opt-in, NOT in `use std;`) | — | dl_open/dl_open_flags/dl_open_self/dl_open_string, dl_sym/dl_sym_string, dl_close, dl_error_into, dl_rtld_lazy/now/local/global, unsafe dl_call0..8 (লাইব্রেরি_খোলো/চিহ্ন/বন্ধ/ভুল_লেখো/ডাক০..৮, dl_kholo/chinno/bondho/bhul_lekho/dak0..8; 4..8 are compiler builtins, args 7-8 on stack); `use dl;` + `--link -lc`, dynamically linked PIE only — default static build cannot dlopen |
| safety | Pin<P>, PhantomData<T>, PhantomFn<T>, PhantomPinned, Cell<T> | pin_mut/pin_get_mut (Unpin-checked)/pin_as_ref/pin_box_new/pin_box_get, phantom_data/phantom_fn/phantom_pinned, cell_new/get/set, checked_add/sub/mul -> Option<i64> overflow pre-checks (পিন/ছায়াডেটা/ছায়াকাজ/ছায়াপিন/ঘর, যাচাই_যোগ/বিয়োগ/গুণ; pin/chhaya_data/chhaya_pin/ghor, jachai_jog/biyog/gun). Wrapping arithmetic is a safe compiler builtin, not std: wrapping_add/sub/mul/neg on i64 bit patterns, never traps (মোড়ানো_যোগ/বিয়োগ/গুণ/ঋণাত্মক; morano_jog/biyog/gun/rinattok) |
| env | — | env_get/env_set/env_remove/env_has/env_count/env_vars (merged NAME=value into Vec<String>), env_get_ptr/env_has_ptr (name as raw ptr/len, same overlay-first lookup; caller passes a ptr readable for name_len bytes, null/non-positive is false), home_dir (HOME), temp_dir (TMPDIR else /tmp), is_terminal/stdin_is_terminal/stdout_is_terminal/stderr_is_terminal (ioctl TCGETS), terminal_width/terminal_height (TIOCGWINSZ, 0 = not a tty), terminal_raw_enter/terminal_raw_restore(fd) (cfmakeraw-style, one saved state, false on non-tty), terminal_read_key(fd)/terminal_read_key_timeout(fd, ms) (codepoint, Alt=2000000+cp, arrows/Home/End/PgUp/PgDn/Ins/Del/BackTab 1000001..1000011, F1..F12 1000101..1000112, -1 timeout, -2 EOF; টার্মিনাল_কাঁচা_চালু/বন্ধ, টার্মিনাল_কী_পড়ো/পড়ো_সময়; terminal_kacha_chalu/bondho, terminal_ki_poro/ki_poro_somoy); Bangla পরিবেশ_নাও/বসাও/মুছো/আছে_কি/গণনা/সব, পরিবেশ_নাও_ঠিকানা/আছে_কি_ঠিকানা, বাড়ির_পথ, অস্থায়ী_পথ, টার্মিনাল_কি/প্রস্থ/উচ্চতা, ইন/আউট/ভুল_টার্মিনাল_কি; Banglish poribesh_nao/bosao/muchho/achhe_ki/gona/sob, poribesh_nao_thikana/achhe_ki_thikana, barir_poth, osthayi_poth, terminal_ki/prostho/uchchota, in/aut/bhul_terminal_ki; Linux x86-64 only. Base env read from /proc/self/environ per lookup (no envp in runtime); set/remove are a process-local overlay seen by env_* and std/process children, NOT /proc/self/environ or the parent |
| process | Child (সন্তান/shontan) | process_run (capture stdout appended, stdin /dev/null), process_run_input (feed String to stdin + capture, poll loop), process_status (inherit stdio), process_spawn/process_spawn_capture, child_pid/child_read (chunked, Ok(0)=EOF)/child_kill/child_wait; Bangla প্রক্রিয়া_চালাও/ইনপুট_চালাও/অবস্থা/শুরু/ধরে_শুরু, সন্তান_নতুন/পিড/পড়ো/মারো/অপেক্ষা; Banglish prokriya_chalao/input_chalao/obostha/shuru/dhore_shuru, shontan_notun/pid/poro/maro/opekkha; fork/execve/wait4, never a shell, PATH search on merged env (default /usr/local/bin:/usr/bin:/bin), Ok = exit code or 128+signal, Err = -errno via CLOEXEC error pipe (no zombies), dropping an unwaited Child waits; no stderr capture/cwd override/process groups |
| math | — | math_pi/math_e, math_abs/floor/ceil, math_sqrt, math_exp, math_ln, math_log10, math_pow, math_sin/cos/tan, math_asin/acos/atan, math_fact (no bare sin/cos; domain errors NaN; sin/cos quadrant Cody-Waite reduction, error <1e-12 vs libm incl. \|x\|=1e6, not correctly rounded); গণিত_পাই/ই/পরম/মেঝে/ছাদ/বর্গমূল/exp/ln/log10/ঘাত/sin/cos/tan/asin/acos/atan/fact; gonit_pai/e/porom/mojhe/chhad/borgomul/exp/ln/log10/ghat/sin/cos/tan/asin/acos/atan/fact |
| sqlite | SqliteDb, SqliteRows (এসকিউলাইট_ডিবি/সারি, sqlite_dibi/sari) | sqlite_new/open/open_string/close/clear/free, sqlite_exec/exec_string/query/query_string, sqlite_error_code/error (append), sqlite_last_insert_rowid/changes, sqlite_rows_new/clear/free/count/cols/col_name/kind/is_null/int/float/text (native SQLite file format, interop-proven both directions vs real sqlite3; CREATE/DROP TABLE, INSERT, SELECT WHERE/ORDER BY/LIMIT, UPDATE, DELETE, BEGIN/COMMIT/ROLLBACK, INTEGER PRIMARY KEY [AUTOINCREMENT], NOT NULL, DEFAULT, affinity; whole-db in memory, autocommit rewrites file atomically, no journal/WAL/locking, writes refused on index/trigger/view schema; no JOIN/GROUP BY/aggregates/UNIQUE/ALTER/PRAGMA; এসকিউলাইট_*/sqlite_* Banglish) |

Owner fields are `priv`/`gopon`/`গোপন`: safe code cannot
forge Vec/Map/String/Box/Thread/Atomic/Mutex/Channel/Tcp*/UdpSocket/TlsClient by writing
fields. Construct via `vec_new::<T>()`/`ভেক্টর_নতুন::<T>()`/
`vektor_notun::<T>()`, `map_new::<K, V>()`/`মানচিত্র_নতুন`/
`manchitro_notun`, `string_new()`/`নিজলেখা_নতুন()`/`nijlekha_notun()`,
`box_new()`/`বাক্স_নতুন()`/`baksho_notun()`, `atomic_new()`/
`পরমাণু_নতুন()`/`paromanu_notun()`, `mutex_new()`/`তালা_নতুন()`/
`tala_notun()`, `channel_new()`/`চ্যানেল_নতুন()`/`channel_notun()`,
`thread_empty()`/`সুতা_খালি()`/`suta_khali()`, `tcp_listener_new()`/
`টিসিপি_শ্রোতা_নতুন()`/`tcp_shrota_notun()`, `tcp_stream_new()`/
`টিসিপি_ধারা_নতুন()`/`tcp_dhara_notun()`, `udp_socket_new()`/`ইউডিপি_সকেট_নতুন()`/`udp_soket_notun()`, `ipv4_new(a,b,c,d)`/`আইপি৪_নতুন`/`ipv4_notun`, `tls_client_new()`/`টিএলএস_ক্লায়েন্ট_নতুন()`/`tls_klayent_notun()`. Generic constructors need
turbofish. `thread_wrap(ctl)`/`সুতা_মোড়ো`/`suta_moro` wraps the raw
`thread_spawn` handle — the one remaining forge bridge.

Generic collections: `Vec<T>`/`ভেক্টর<T>`/`vektor<T>` and
`Map<K, V>`/`মানচিত্র<K, V>`/`manchitro<K, V>`. Scalar payloads
(i64/bool) use the plain API; struct payloads use the ref API
(`vec_push_ref`/`vec_get_ref`/`vec_set_ref`/`vec_pop_ref`,
`map_put_ref`/`map_get_ref`; Bangla `_ধার`, Banglish `_dhar`),
moving `type_words::<T>()`/`prokar_shobdo`/`প্রকার_শব্দ` words via
unsafe `ref_addr`/`dhar_thikana`/`ধারের_ঠিকানা`; `cast::<T>(x)`/
`rupantor`/`রূপান্তর` converts i64<->bool. See
`examples/generic_{en,bn,banglish}.prr`.

Honest limits: Box holds i64, String holds bytes; Vec/Map are generic
 but map keys are scalar only (i64/bool), struct values need
the ref API, bool payloads use the scalar API, and
dyn trait objects cannot be collection elements; Map is open-addressing hash;
allocator is a free-list + chunk allocator: header per block, std_free validates magic (double-free returns -1), reuse is zeroed, small blocks bump in a 256 KiB chunk, large blocks direct brk (std_extend grows in place at the top, otherwise alloc+copy+free); std owners implement Drop/FeleDao/ফেলেদাও (Vec/Map/String/Box/Atomic/Mutex free at scope exit, Thread detaches, Channel closes, Tcp*/UdpSocket/TlsClient close), explicit *_free optional, forget/bhule_jao/ভুলে_যাও suppresses drop;
file paths are &str literals (NUL-terminated), errors are Result<i64,i64>
with negative errno-ish codes; net is blocking IPv4 only (no async/IPv6).
net: UDP datagrams (`udp_bind` 0.0.0.0, `udp_send_to`/
`udp_recv_from` with `&Ipv4Addr` + port, connected
`udp_connect`/`udp_send`/`udp_recv`, `udp_set_timeout_ms`;
recv appends to String, binary-safe `_bytes` variants; if a
sandbox EPERMs sendto-with-address, `udp_send_to` on an
unconnected socket falls back to temporary connect+send+
disconnect on the same fd and re-binds the original port).
DNS over UDP: A and AAAA records — `dns_build_query`/
`dns_parse_a_response`/`dns_build_aaaa_query`/
`dns_parse_aaaa_response` (compression-aware, id/rcode checked,
CNAME answers skipped), `dns_build_a_response`/
`dns_build_aaaa_response` for fake/test servers,
`dns_resolve_a`/`dns_resolve_aaaa` via first IPv4 `nameserver`
in /etc/resolv.conf or the `_server` forms with an explicit
server (700 ms timeout, 2 attempts); no CNAME chasing, TCP
retry, search domains, caching or DNSSEC.
TLS: native verified TLS 1.3 + TLS 1.2 client —
`tls_supported()` is true; `tls_connect` (system CA),
`tls_connect_ca` (explicit CA file, IP-SAN verify),
`tls_connect_host`/`tls_connect_host_ca` (DNS A + hostname
verify), `tls_send`/`tls_send_bytes`/`tls_recv`/`tls_error`/
`tls_close`, BN `টিএলএস_যোগ*`/`টিএলএস_পাঠাও`/`টিএলএস_নাও`/
`টিএলএস_বন্ধ`, Banglish `tls_jog*`/`tls_pathao`/`tls_nao`/
`tls_bondho` (1:1:1). The client also supports AES-128/256-GCM,
groups x25519/secp256r1/secp384r1/x448, HelloRetryRequest,
PSK session resumption, client certificates, OCSP stapling,
TLS 1.2 six ECDHE AEAD suites (EMS required), IPv6 + DNS
AAAA, and session/client-cert/OCSP policy on the same
`TlsClient` (`tls_set_session`, `tls_set_client_cert`,
`tls_set_ocsp_policy`, `tls_negotiated_*`, `tls_resumed`,
`tls_alert`, `tls_dispose`; `tls_close` keeps options and any
captured session ticket for the next connect). RSA-PSS/ECDSA
CertificateVerify, X.509 chain/hostname/validity vs system
or explicit CA bundle; no early data, no revocation
fetching, no CT/policy/Ed25519 certs, fail-closed.
Private-key paths are source-level fixed-iteration/
arithmetic-select hardened with timing/source-audit tests; this is
not a machine-checked side-channel proof (compiler/CPU division,
cache, power/EM and speculation remain residual risks). Wire
helpers remain: `tls_record_build`/`tls_record_parse`,
`tls_build_client_hello`, `tls_parse_server_hello`,
`tls_parse_alert`, `tls_probe` (unauthenticated — never send
secrets over it). Public crypto (opt-in, not in `use std;`): `use crypto;`
`sha256/sha384/sha512(data,&mut out)` raw digest bytes,
`sha256_hex` (শা২৫৬/sha256_bl); `use ed25519;`
`ed25519_public_key/sign_msg/verify_msg` raw-byte keys
(seed 32, pubkey 32, sig 64; এড২৫৫১৯_পাবলিক_চাবি/
ed25519_public_chabi). Internal modules: `crypto.prr` (hashes,
AEAD, ECDH, RSA/ECDSA verify+sign), `x509.prr` (DER, chain,
revocation), `tls.prr` (TLS 1.3 + TLS 1.2 client core, also
spliced into the stage1 registry HTTPS transport).

WebSocket: blocking RFC 6455 client — `ws://` plain TCP
(IPv4/IPv6 literal, DNS A then AAAA) and `wss://` through
the verified `TlsClient` (system CA, or `ws_connect_ca`
with an explicit CA file; a CA path with `ws://` is
rejected). Handshake verifies 101 + `Sec-WebSocket-Accept`
(SHA1+base64 in-module), client frames are masked
(text/binary/ping/pong/close, 7/16/64-bit lengths),
fragments are reassembled, ping is auto-ponged, close is
echoed. `ws_recv_message` returns the opcode (1/2/8/0),
then `ws_recv_len`/`ws_recv_byte` read the message;
binary/ping/pong payloads are staged with
`ws_send_begin`/`ws_send_push` and flushed by
`ws_send_binary`/`ws_send_ping`/`ws_send_pong` (the
byte-wise shape is deliberate: stage1 miscompiles APIs
taking a client plus a String param). `ws_reconnect`
retries with exponential backoff + jitter;
`ws_reconnect_ca` keeps the CA path set by
`ws_set_ca_path`/`ws_connect_ca`. Default receive timeout
30 s (handshake capped at 10 s), message cap 16 MiB.
Honest limits: blocking only, no extensions
(permessage-deflate not negotiated; a server offering one
fails the handshake), one optional subprotocol token,
text delivered as bytes without UTF-8 validation,
`ws_close` does not wait for the peer echo, no proxy,
URL userinfo/fragment rejected, no Drop impl (call
`ws_close`/`ws_dispose`; field drops still clean up),
large `wss://` frames are slow (Pirbaba TLS crypto +
byte loops; ~70 KiB echo takes tens of seconds).
Tests: `sh tests/websocket.sh` (node fixture, both
compilers, stage2 == stage3).

Threads: `thread_spawn(worker, arg)` / `suta_chalu` /
`সুতা_চালু` is a compiler form in both compilers with a derived
Send/Sync check — worker must be a safe fn defined before use
taking one scalar (i64/bool/f64) or `&T` with `T: Sync`
(`&Atomic`/`&Mutex`/`&Channel`/`&i64`/`&String`/Sync bundle
structs accept; bundle config+Atomic+Channel into one struct
for parallel search — see `tests/cases/thread_share_*.prr`);
`&mut`, `&Cell`, `&Vec`, struct-by-value, closure and unsafe
workers are trilingual compile errors. No scoped threads: join
before freeing/mutating anything a worker borrows. Spawn returns a control
handle for `Thread.ctl`; join waits (futex + cleartid) and returns
`Option<i64>`, detach leaks stack+control. Mutex is futex-based,
channel is a bounded MPMC i64 ring (send blocks when full, recv
blocks when empty, close wakes both, recv drains then None).
Atomics are seq-cst intent on x86-64 (lock xadd/cmpxchg, xchg
store; plain qword load). Allocator holds a spinlock so threads
cannot race brk. Honest limits: i64 args can carry a forged
pointer, struct fields are public/forgable, mutex unlock by
non-owner unlock / owner relock return false (owner tid word;
fields still forgable), no scoped threads/closures/generic
channel payload, 1MiB stack per thread. Under a foreign libc
start (extern/dl programs) workers spawn as real pthreads
(weak pthread symbols) so concurrent dl_call into libc gets a
genuine per-worker libc TLS (R35); own-_start programs keep
clone+futex.

Hot std functions are marked with the trilingual inline marker
`inline` / `shorashori` / `সরাসরি` (both compilers; ineligible marked
bodies fall back to a normal call). Unsafe builtins gained
`memcpy`/`memkopi`/`মেমকপি` (forward byte copy, rep movsb) and
`trap`/`phand`/`ফাঁদ` (exit 101 trap).

Generic std functions cannot carry the inline marker, so
vec/map hot paths are plain calls now; the stdlib bench regressed
above 1.00x vs gcc-O2 — see BENCH.md for the honest numbers.

Unicode limits: simple (1:1) case mapping only — multi-char folds stay unchanged (ß upper is ß, not SS; İ lower is İ), no context rules (Σ lower is σ, never final ς), no titlecase, normalization, grapheme clusters, collation or locale tailoring; digit is Nd only, alpha excludes marks, is_word is alpha+digit+mark+'_' (no Pc/join-control); invalid codepoints classify false and case-map to themselves; string case conversion replaces each invalid UTF-8 byte with U+FFFD.

## Iterator chain

`Iterator` / `পুনরাবৃত্তি` / `punorabritti` trait (`Item`/`উপাদান`/`upadan`,
`next`/`পরবর্তী`/`poroborti`), lazy `RangeIter` (`range_iter`) and
`VecIter` (`vec_iter`) over `i64`, and adapters `iter_map`,
`iter_filter`, `iter_fold`, `iter_count`, `iter_collect` with
BN/Banglish mirrors (`পুনরাবৃত্তি_রূপান্তর`, `punorabritti_rupantor`, ...).
Map/filter are eager and return `Vec<i64>`; chain via `vec_iter`.
`VecIter` snapshots the Vec buffer pointer/length: do not mutate or
free the Vec while iterating.
