#!/bin/bash
# ============================================================
# n8n 動画自動生成ワークフロー セットアップスクリプト (Mac版)
# 使い方: ターミナルで bash setup.sh を実行
# ============================================================

set -e

INSTALL_DIR="$HOME/n8n-ffmpeg"
DOWNLOAD_URL="https://www.dropbox.com/scl/fi/cttwjlc0weq3z5r2snrs1/n8n-ffmpeg.zip?rlkey=e61paqixpg5gwk833qc6971od&st=8mu8md6m&dl=1"
ZIP_NAME="n8n-ffmpeg.zip"
ZIP_PATH="/tmp/$ZIP_NAME"

# ============================================================
# ユーティリティ
# ============================================================
print_step() {
    echo ""
    echo ">>> $1"
}

print_success() {
    echo "[OK] $1"
}

print_fail() {
    echo ""
    echo "[ERROR] $1"
    echo ""
    echo "問題が解決しない場合は管理者に連絡してください。"
    exit 1
}

# ============================================================
# 管理者権限確認
# ============================================================
if [ "$EUID" -ne 0 ]; then
    echo "======================================="
    echo "  管理者権限が必要です。"
    echo "  パスワードを入力してください。"
    echo "======================================="
    exec sudo bash "$0" "$@"
    exit
fi

echo ""
echo "======================================="
echo "  n8n セットアップ開始"
echo "======================================="

# ============================================================
# アーキテクチャ判定
# ============================================================
print_step "システムを確認しています..."
ARCH=$(uname -m)
if [ "$ARCH" = "arm64" ]; then
    DOCKER_DMG_URL="https://desktop.docker.com/mac/main/arm64/Docker.dmg"
    print_success "Apple Silicon (M1/M2/M3) を検出しました"
elif [ "$ARCH" = "x86_64" ]; then
    DOCKER_DMG_URL="https://desktop.docker.com/mac/main/amd64/Docker.dmg"
    print_success "Intel Mac を検出しました"
else
    print_fail "未対応のアーキテクチャです: $ARCH"
fi

# ============================================================
# Docker Desktop インストール確認
# ============================================================
print_step "Docker Desktopを確認しています..."
if [ -d "/Applications/Docker.app" ]; then
    print_success "Docker Desktopはすでにインストール済みです"
else
    print_step "Docker Desktopをダウンロードしています（約600MB）..."
    curl -L "$DOCKER_DMG_URL" -o /tmp/Docker.dmg --progress-bar || print_fail "Docker Desktopのダウンロードに失敗しました"

    print_step "Docker Desktopをインストールしています..."
    hdiutil attach /tmp/Docker.dmg -quiet || print_fail "Docker.dmgのマウントに失敗しました"
    cp -R /Volumes/Docker/Docker.app /Applications/ || print_fail "Docker.appのコピーに失敗しました"
    hdiutil detach /Volumes/Docker -quiet
    rm -f /tmp/Docker.dmg
    print_success "Docker Desktopのインストール完了"
fi

# ============================================================
# ZIPダウンロード
# ============================================================
print_step "セットアップファイルをダウンロードしています..."
curl -L "$DOWNLOAD_URL" \
    -o "$ZIP_PATH" --progress-bar || print_fail "ZIPファイルのダウンロードに失敗しました"
print_success "ダウンロード完了"

# ============================================================
# ZIP展開
# ============================================================
print_step "ファイルを展開しています..."
rm -rf "$INSTALL_DIR"
mkdir -p "$INSTALL_DIR"
unzip -q "$ZIP_PATH" -d "$INSTALL_DIR" || print_fail "ZIPの展開に失敗しました"
rm -f "$ZIP_PATH"
print_success "展開完了: $INSTALL_DIR"

# voicevox_resourcesフォルダ作成（空でOK）
mkdir -p "$INSTALL_DIR/voicevox_resources"

# ============================================================
# Docker Desktop 起動
# ============================================================
print_step "Docker Desktopを起動しています..."
open /Applications/Docker.app

echo "  Docker Desktopの起動を待っています（最大120秒）..."
ELAPSED=0
TIMEOUT=120
until docker info > /dev/null 2>&1; do
    if [ $ELAPSED -ge $TIMEOUT ]; then
        print_fail "Docker Desktopの起動がタイムアウトしました。Docker Desktopを手動で起動してから再実行してください。"
    fi
    echo "  待機中... ($ELAPSED 秒)"
    sleep 5
    ELAPSED=$((ELAPSED + 5))
done
print_success "Docker Desktop 起動確認"

# ============================================================
# docker compose up --build
# ============================================================
print_step "コンテナをビルドして起動しています（初回は20〜40分かかります）..."
cd "$INSTALL_DIR"
docker compose up -d --build || print_fail "docker compose up --build に失敗しました。'docker compose logs' でログを確認してください。"
print_success "コンテナ起動完了"

# ============================================================
# npm install
# ============================================================
print_step "Remotionパッケージをインストールしています..."
docker exec -u root n8n-ffmpeg sh -c "cd /home/node/remotion-project && npm install" \
    || print_fail "npm installに失敗しました。'docker logs n8n-ffmpeg' でログを確認してください。"
print_success "npm install完了"

# ============================================================
# 完了
# ============================================================
echo ""
echo "======================================="
echo "  セットアップ完了！"
echo "======================================="
echo ""
echo "ブラウザで以下のURLを開いてn8nにアクセスしてください："
echo "  http://localhost:5678"
echo ""
echo "次のステップ："
echo "  1. n8nのアカウントを作成する"
echo "  2. ワークフローをインポートする（n8n_workflow.json）"
echo "  3. Credentialsを設定する"
echo ""
