#!/bin/sh
# Builds the Plombir documentation site into dist/ for Vercel,
# Cloudflare Pages, Netlify, GitHub Pages, or local runs.
set -eu

find_plombir() {
  if [ -n "${PLOMBIR_BIN:-}" ] && [ -x "${PLOMBIR_BIN}" ]; then
    printf '%s' "${PLOMBIR_BIN}"
    return 0
  fi
  if command -v plombir >/dev/null 2>&1; then
    command -v plombir
    return 0
  fi
  if [ -x "../bin/plombir" ]; then
    printf '%s' "../bin/plombir"
    return 0
  fi
  if [ -x ".plombir/bin/plombir" ]; then
    printf '%s' ".plombir/bin/plombir"
    return 0
  fi
  return 1
}

BIN=""
if BIN="$(find_plombir)"; then
  :
else
  OS="$(uname -s)"
  ARCH="$(uname -m)"
  case "$OS/$ARCH" in
    Linux/x86_64) ASSET="plombir-linux-x86_64.tar.gz" ;;
    Linux/aarch64 | Linux/arm64) ASSET="plombir-linux-aarch64.tar.gz" ;;
    Darwin/arm64) ASSET="plombir-macos-arm64.tar.gz" ;;
    *)
      echo "error: no prebuilt Plombir binary for $OS/$ARCH" >&2
      exit 1
      ;;
  esac

  VERSION="${PLOMBIR_VERSION:-latest}"
  BASE="https://github.com/subhangadirli/plombir/releases"
  if [ "$VERSION" = "latest" ]; then
    URL="$BASE/latest/download/$ASSET"
  else
    URL="$BASE/download/$VERSION/$ASSET"
  fi

  mkdir -p .plombir/bin
  echo "Downloading Plombir ($VERSION) from $URL..."
  curl -fsSL "$URL" | tar -xz -C .plombir/bin
  chmod +x .plombir/bin/plombir
  BIN=".plombir/bin/plombir"
fi

"$BIN" --version
"$BIN" build --strict --minify
"$BIN" check --strict
