#!/bin/sh
# Pirbaba installer.
#
#   curl -fsSL https://raw.githubusercontent.com/turjaun985123/pirbaba-lang/main/install.sh | sh
#
# Downloads the latest release (or $PIRBABA_VERSION), verifies its
# SHA-256 checksum, installs under ~/.local/share/pirbaba/<version>
# (override: $PIRBABA_INSTALL_DIR), symlinks ~/.local/bin/pirbaba,
# wires PATH and bash/zsh/fish Tab completion, then verifies the
# install by building and running a Bangla Fibonacci program that
# uses the standard library from an unrelated directory.
set -eu

REPO="turjaun985123/pirbaba-lang"
INSTALL_ROOT="${PIRBABA_INSTALL_DIR:-$HOME/.local/share/pirbaba}"
BIN_DIR="${PIRBABA_BIN_DIR:-$HOME/.local/bin}"

say() { printf '%s\n' "$*"; }
die() { printf 'install.sh: %s\n' "$*" >&2; exit 1; }

command -v curl >/dev/null 2>&1 || die "curl is required"
command -v tar >/dev/null 2>&1 || die "tar is required"

# ---- version: $PIRBABA_VERSION, else latest GitHub release ----
VERSION="${PIRBABA_VERSION:-}"
if [ -z "$VERSION" ]; then
  VERSION=$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" 2>/dev/null \
    | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"v\([^"]*\)".*/\1/p' | head -n 1) || VERSION=""
fi
if [ -z "$VERSION" ]; then
  VERSION="0.10.1"
  say "Could not query the latest release; falling back to v$VERSION"
fi
VERSION=${VERSION#v}
say "Installing Pirbaba v$VERSION"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT INT TERM
TARBALL="pirbaba-$VERSION-linux-x86_64.tar.gz"
BASE="https://github.com/$REPO/releases/download/v$VERSION"

curl -fsSL "$BASE/$TARBALL" -o "$TMP/$TARBALL" \
  || die "download failed: $BASE/$TARBALL"
curl -fsSL "$BASE/SHA256SUMS" -o "$TMP/SHA256SUMS" \
  || die "download failed: $BASE/SHA256SUMS"

# ---- checksum verification (never install unverified bytes) ----
if command -v sha256sum >/dev/null 2>&1; then
  (cd "$TMP" && sha256sum -c SHA256SUMS) || die "checksum verification failed"
elif command -v shasum >/dev/null 2>&1; then
  (cd "$TMP" && shasum -a 256 -c SHA256SUMS) || die "checksum verification failed"
else
  die "sha256sum or shasum is required to verify the download"
fi

# ---- extract: <root>/<version>/{pirbaba,std/,...} so the binary
# ---- finds its std library relative to itself from any cwd ----
DEST="$INSTALL_ROOT/$VERSION"
mkdir -p "$DEST" "$BIN_DIR"
tar --no-same-owner -xzf "$TMP/$TARBALL" -C "$DEST" --strip-components=1
[ -x "$DEST/pirbaba" ] || chmod +x "$DEST/pirbaba" 2>/dev/null || true
[ -x "$DEST/pirbaba" ] || die "extracted pirbaba binary is missing or not executable"
[ -f "$DEST/std/std.prr" ] || die "extracted std library is missing ($DEST/std/std.prr)"
ln -sf "$DEST/pirbaba" "$BIN_DIR/pirbaba"
say "Installed: $DEST/pirbaba"
say "Symlink:   $BIN_DIR/pirbaba"

# ---- PATH: append an idempotent marked block when needed ----
add_path_block() {
  rc="$1"
  [ -f "$rc" ] || return 0
  grep -q '# pirbaba PATH' "$rc" 2>/dev/null && return 0
  {
    printf '\n# pirbaba PATH\n'
    printf 'export PATH="$HOME/.local/bin:$PATH"\n'
  } >> "$rc"
  say "PATH: added ~/.local/bin to $rc"
}
case ":$PATH:" in
  *":$BIN_DIR:"*) : ;;
  *)
    case "${SHELL:-}" in
      *zsh) [ -f "$HOME/.zshrc" ] || touch "$HOME/.zshrc"; add_path_block "$HOME/.zshrc" ;;
      *fish) say "PATH: run: fish_add_path $BIN_DIR" ;;
      *) [ -f "$HOME/.bashrc" ] || touch "$HOME/.bashrc"; add_path_block "$HOME/.bashrc" ;;
    esac
    export PATH="$BIN_DIR:$PATH"
    ;;
esac

# ---- Tab completion ----
# Newer binaries install their own completion; older releases fall
# back to the completion scripts shipped in the tarball or the repo.
if "$BIN_DIR/pirbaba" completions install >/dev/null 2>&1; then
  say "Completion: installed (pirbaba <Tab>)"
else
  comp_src=""
  if [ -f "$DEST/completions/pirbaba.bash" ]; then
    comp_src="$DEST/completions"
  else
    mkdir -p "$TMP/completions"
    raw="https://raw.githubusercontent.com/$REPO/main/completions"
    if curl -fsSL "$raw/pirbaba.bash" -o "$TMP/completions/pirbaba.bash" 2>/dev/null \
       && curl -fsSL "$raw/_pirbaba" -o "$TMP/completions/_pirbaba" 2>/dev/null \
       && curl -fsSL "$raw/pirbaba.fish" -o "$TMP/completions/pirbaba.fish" 2>/dev/null; then
      comp_src="$TMP/completions"
    fi
  fi
  if [ -n "$comp_src" ]; then
    mkdir -p "$HOME/.local/share/bash-completion/completions" \
             "$HOME/.local/share/zsh/site-functions" \
             "$HOME/.config/fish/completions"
    cp "$comp_src/pirbaba.bash" "$HOME/.local/share/bash-completion/completions/pirbaba"
    cp "$comp_src/_pirbaba" "$HOME/.local/share/zsh/site-functions/_pirbaba"
    cp "$comp_src/pirbaba.fish" "$HOME/.config/fish/completions/pirbaba.fish"
    for rc in "$HOME/.bashrc"; do
      [ -f "$rc" ] || touch "$rc"
      if ! grep -q '# pirbaba completion' "$rc" 2>/dev/null; then
        {
          printf '\n# pirbaba completion\n'
          printf '[ -f "$HOME/.local/share/bash-completion/completions/pirbaba" ] && source "$HOME/.local/share/bash-completion/completions/pirbaba"\n'
        } >> "$rc"
      fi
    done
    if [ -f "$HOME/.zshrc" ] && ! grep -q '# pirbaba completion' "$HOME/.zshrc" 2>/dev/null; then
      {
        printf '\n# pirbaba completion\n'
        printf 'fpath=("$HOME/.local/share/zsh/site-functions" $fpath)\n'
        printf 'autoload -Uz compinit && compinit\n'
      } >> "$HOME/.zshrc"
    fi
    say "Completion: installed (pirbaba <Tab>)"
  else
    say "Completion: skipped (could not fetch completion scripts)"
  fi
fi

# ---- verify: -h, version, and a Bangla std program built from an
# ---- unrelated directory (std must resolve via the install dir) ----
"$BIN_DIR/pirbaba" -h >/dev/null 2>&1 || "$BIN_DIR/pirbaba" help >/dev/null \
  || die "verification failed: pirbaba -h"
"$BIN_DIR/pirbaba" -V >/dev/null 2>&1 || "$BIN_DIR/pirbaba" version >/dev/null \
  || die "verification failed: pirbaba -V"
say "Version: $("$BIN_DIR/pirbaba" version 2>/dev/null || "$BIN_DIR/pirbaba" -V)"

mkdir -p "$TMP/verify"
cat > "$TMP/verify/fib.prr" <<'PRR'
ব্যবহার std;
কাজ মূল() -> সংখ্যা {
  ধরো বদলানো ক: সংখ্যা = ০;
  ধরো বদলানো খ: সংখ্যা = ১;
  ধরো বদলানো যোগ: সংখ্যা = ০;
  ধরো বদলানো ই: সংখ্যা = ০;
  যতক্ষণ ই < ১০০০ {
    যোগ = (যোগ + ক) % ১০০০০০০০০৭;
    ধরো পরের: সংখ্যা = (ক + খ) % ১০০০০০০০০৭;
    ক = খ; খ = পরের; ই = ই + ১;
  }
  ধরো ল: সংখ্যা = সংখ্যা_ছাপাও_লাইন(যোগ);
  ফেরত ০;
}
PRR
if ! (cd "$TMP/verify" && PIRBABA_HOME="$DEST" "$BIN_DIR/pirbaba" build fib.prr fib >/dev/null 2>&1); then
  # Releases before the std-discovery fix cannot find std from an
  # unrelated directory. Verify with std beside the file instead and
  # say so plainly; the fix ships in the next release.
  say "Note: this release cannot find std outside the project directory yet."
  say "Workaround until the next release: cp -r $DEST/std <your-project>/"
  cp -r "$DEST/std" "$TMP/verify/std"
  (cd "$TMP/verify" && "$BIN_DIR/pirbaba" build fib.prr fib >/dev/null) \
    || die "verification failed: building a std program"
fi
out=$("$TMP/verify/fib") || die "verification failed: running the built program"
[ "$out" = "107579938" ] || die "verification failed: fib sum was '$out', expected 107579938"
say "Verified: Bangla Fibonacci sum (1000 terms, mod 1000000007) = $out"
say ""
say "Done. Open a new terminal, then:"
say "  pirbaba -h"
say "  pirbaba <Tab>    # Tab completion"
