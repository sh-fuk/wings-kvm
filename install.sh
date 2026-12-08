#!/usr/bin/env bash
# wings-kvm installer: replaces Pterodactyl Wings with the /dev/kvm passthrough build.
set -euo pipefail

REPO="sh-fuk/wings-kvm"
VERSION="${WINGS_KVM_VERSION:-latest}"
UDEV_RULE="/etc/udev/rules.d/99-kvm.rules"

info() { printf '\033[1;34m[wings-kvm]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[wings-kvm]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[wings-kvm] error:\033[0m %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "root で実行してください（例: curl ... | sudo bash）"
command -v curl >/dev/null || die "curl が必要です"
command -v sha256sum >/dev/null || die "sha256sum が必要です"

WINGS="$(command -v wings || true)"
WINGS="${WINGS:-/usr/local/bin/wings}"
BACKUP="$WINGS.orig"

restart_wings() {
  if systemctl list-unit-files wings.service >/dev/null 2>&1; then
    systemctl restart wings && info "wings を再起動しました（稼働中のサーバーは停止しません）"
  else
    warn "wings.service が見つかりません。手動で wings を再起動してください"
  fi
}

uninstall() {
  [ -f "$BACKUP" ] || die "バックアップ $BACKUP がありません"
  install -m 755 "$BACKUP" "$WINGS"
  rm -f "$BACKUP" "$UDEV_RULE"
  udevadm control --reload 2>/dev/null || true
  udevadm trigger --name-match=kvm 2>/dev/null || true
  info "元の wings に戻しました"
  restart_wings
  exit 0
}

[ "${1:-}" = "--uninstall" ] && uninstall

case "$(uname -m)" in
  x86_64|amd64) ARCH=amd64 ;;
  aarch64|arm64) ARCH=arm64 ;;
  *) die "未対応のアーキテクチャ: $(uname -m)" ;;
esac

if [ ! -e /dev/kvm ]; then
  warn "/dev/kvm がありません。このままでは KVM は使えません。"
  if [ "$(grep -cE 'vmx|svm' /proc/cpuinfo || true)" = "0" ]; then
    warn "CPU の仮想化支援（vmx/svm）が見えません。VM 上のノードなら入れ子仮想化を有効にしてください。"
    warn "  Proxmox: VM の CPU タイプを host に変更し、Proxmox から停止→起動"
  else
    warn "モジュールを読み込んでください: modprobe kvm_intel（AMD は kvm_amd）"
  fi
fi

# 現在の（改造前の）wings と同じバージョンを選ぶ。パネルとの互換性を保つため。
current_version() {
  local bin="$WINGS"
  [ -f "$BACKUP" ] && bin="$BACKUP"
  [ -x "$bin" ] || return 0
  "$bin" version 2>/dev/null | head -n1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n1 || true
}

release_exists() {
  curl -fsIL -o /dev/null "https://github.com/$REPO/releases/download/$1/checksums.txt"
}

if [ "$VERSION" = "latest" ]; then
  CUR="$(current_version)"
  if [ -n "$CUR" ] && release_exists "v$CUR-kvm"; then
    VERSION="v$CUR-kvm"
    info "現在の wings v$CUR に合わせて $VERSION を使用します"
  else
    [ -n "$CUR" ] && warn "wings v$CUR 用のビルドがありません。最新リリースを使用します（パネルとの互換性に注意）"
    VERSION="$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -n1)"
    [ -n "$VERSION" ] || die "最新リリースを取得できません"
  fi
fi
BASE="https://github.com/$REPO/releases/download/$VERSION"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
info "wings $VERSION ($ARCH) をダウンロードしています"
curl -fsSL -o "$TMP/wings_linux_$ARCH" "$BASE/wings_linux_$ARCH"
curl -fsSL -o "$TMP/checksums.txt" "$BASE/checksums.txt"
(cd "$TMP" && grep " wings_linux_$ARCH\$" checksums.txt | sha256sum -c --quiet -) || die "チェックサムが一致しません"

if [ -f "$WINGS" ] && [ ! -f "$BACKUP" ]; then
  cp -p "$WINGS" "$BACKUP"
  info "元の wings を $BACKUP に退避しました"
fi
install -m 755 "$TMP/wings_linux_$ARCH" "$WINGS"
info "$WINGS を置き換えました: $("$WINGS" version 2>/dev/null | head -n1 || echo "$VERSION")"

echo 'KERNEL=="kvm", GROUP="kvm", MODE="0666"' > "$UDEV_RULE"
udevadm control --reload 2>/dev/null || true
udevadm trigger --name-match=kvm 2>/dev/null || true
[ -e /dev/kvm ] && chmod 0666 /dev/kvm
info "/dev/kvm をコンテナから使えるようにしました（$UDEV_RULE）"

restart_wings
info "完了。各サーバーを再起動すると /dev/kvm が渡されます。元に戻す: curl -fsSL https://raw.githubusercontent.com/$REPO/main/install.sh | sudo bash -s -- --uninstall"
