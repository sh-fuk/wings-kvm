# wings-kvm

[Pterodactyl Wings](https://github.com/pterodactyl/wings) に **`/dev/kvm` のパススルー**だけを追加したビルドです。
ホストに `/dev/kvm` があれば、Wings が作成するサーバーコンテナへ自動で渡します。QEMU を使う Egg（VPS 系など）でハードウェア仮想化が有効になります。

純正 Wings との差分は [`patches/kvm.patch`](patches/kvm.patch) の 10 行のみで、それ以外の動作は変わりません。

## インストール（1 コマンド）

```bash
curl -fsSL https://raw.githubusercontent.com/sh-fuk/wings-kvm/main/install.sh | sudo bash
```

スクリプトが行うこと:

1. アーキテクチャ（amd64 / arm64）と `/dev/kvm` の有無を確認し、**現在の Wings と同じバージョン**の KVM 版を選択（パネルとの互換性維持のため）
2. 現在の `wings` を `wings.orig` に退避
3. Releases からバイナリを取得し SHA-256 を検証して置き換え
4. udev ルールで `/dev/kvm` を `0666` に（コンテナ内の一般ユーザーから使えるように）
5. `wings` を再起動（稼働中のサーバーは停止しません・サーバーデータには触れません）

その後、各サーバーをパネルから再起動すると `/dev/kvm` が渡されます。

バージョンを指定する場合:

```bash
curl -fsSL https://raw.githubusercontent.com/sh-fuk/wings-kvm/main/install.sh | sudo WINGS_KVM_VERSION=v1.13.6-kvm bash
```

対応バージョンが無い場合は Issue でお知らせください（Actions の `release` を `upstream=vX.Y.Z` で実行すると追加できます）。

## 元に戻す

```bash
curl -fsSL https://raw.githubusercontent.com/sh-fuk/wings-kvm/main/install.sh | sudo bash -s -- --uninstall
```

## 前提: ノードで KVM が使えること

```bash
ls -l /dev/kvm
grep -cE 'vmx|svm' /proc/cpuinfo   # 1 以上なら CPU の仮想化支援あり
```

ノード自体が VM の場合は入れ子仮想化が必要です。

- **Proxmox**: ホストで `cat /sys/module/kvm_intel/parameters/nested`（AMD は `kvm_amd`）が `Y`/`1` であることを確認し、VM の CPU タイプを `host` に変更して Proxmox から停止→起動
- `/dev/kvm` が無い場合: `modprobe kvm_intel`（AMD は `kvm_amd`）

## 注意

- Wings をアップデートすると純正に戻ります。新しいバージョンのリリースを待つか、もう一度インストールしてください。
- `/dev/kvm` はノード上の全サーバーコンテナから利用可能になります（KVM の利用権限のみで、ホストのファイル等にはアクセスできません）。
- 非公式の改造版です。自己責任でご利用ください。

## ビルド

`v<上流のタグ>-kvm`（例 `v1.13.6-kvm`）のタグを push すると、GitHub Actions が上流の同バージョンにパッチを当てて amd64 / arm64 をビルドし、Releases に公開します。

## ライセンス

改造部分・スクリプトは [MIT](LICENSE)。Wings 本体は [MIT](LICENSE-WINGS)（© Dane Everitt and Contributors）。
