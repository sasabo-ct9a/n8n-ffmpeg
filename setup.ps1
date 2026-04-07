# ============================================================
# n8n 動画自動生成ワークフロー セットアップスクリプト
# 使い方: 右クリック → "PowerShellで実行"
# ============================================================

#Requires -RunAsAdministrator

$ErrorActionPreference = "Stop"
$INSTALL_DIR = "C:\n8n-ffmpeg"
$ONEDRIVE_FILE_IDhttps://www.dropbox.com/scl/fi/cttwjlc0weq3z5r2snrs1/n8n-ffmpeg.zip?rlkey=e61paqixpg5gwk833qc6971od&st=8mu8md6m&dl=1 = "https://www.dropbox.com/scl/fi/cttwjlc0weq3z5r2snrs1/n8n-ffmpeg.zip?rlkey=e61paqixpg5gwk833qc6971od&st=8mu8md6m&dl=1"
$ZIP_NAME = "n8n-ffmpeg.zip"
$ZIP_PATH = "$env:TEMP\$ZIP_NAME"
$REGISTRY_KEY = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run"
$REGISTRY_NAME = "n8n-setup-resume"
$PHASE_FILE = "$env:TEMP\n8n_setup_phase.txt"

# ============================================================
# ユーティリティ
# ============================================================
function Write-Step {
    param([string]$msg)
    Write-Host ""
    Write-Host ">>> $msg" -ForegroundColor Cyan
}

function Write-Success {
    param([string]$msg)
    Write-Host "[OK] $msg" -ForegroundColor Green
}

function Write-Fail {
    param([string]$msg)
    Write-Host "[ERROR] $msg" -ForegroundColor Red
    Write-Host ""
    Write-Host "問題が解決しない場合は管理者に連絡してください。" -ForegroundColor Yellow
    Read-Host "Enterを押して終了"
    exit 1
}

# ============================================================
# フェーズ判定（再起動後の再開）
# ============================================================
$phase = "1"
if (Test-Path $PHASE_FILE) {
    $phase = Get-Content $PHASE_FILE
}

# ============================================================
# フェーズ 1: WSL2 + Docker Desktop インストール + ZIPダウンロード
# ============================================================
if ($phase -eq "1") {

    Write-Host ""
    Write-Host "======================================" -ForegroundColor Cyan
    Write-Host "  n8n セットアップ開始 (フェーズ 1/2)" -ForegroundColor Cyan
    Write-Host "======================================" -ForegroundColor Cyan

    # --- WSL2 ---
    Write-Step "WSL2を有効化しています..."
    $wslStatus = wsl --status 2>&1
    if ($LASTEXITCODE -eq 0 -and $wslStatus -match "既定のバージョン: 2|Default Version: 2") {
        Write-Success "WSL2はすでに有効です"
    } else {
        wsl --install --no-distribution 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) {
            Write-Fail "WSL2の有効化に失敗しました"
        }
        Write-Success "WSL2を有効化しました"
    }

    # --- Docker Desktop インストール確認 ---
    Write-Step "Docker Desktopを確認しています..."
    $dockerInstalled = Test-Path "C:\Program Files\Docker\Docker\Docker Desktop.exe"

    if ($dockerInstalled) {
        Write-Success "Docker Desktopはすでにインストール済みです"
    } else {
        Write-Step "Docker Desktopをダウンロードしています（約600MB）..."
        $dockerInstaller = "$env:TEMP\DockerDesktopInstaller.exe"
        try {
            Invoke-WebRequest -Uri "https://desktop.docker.com/win/main/amd64/Docker%20Desktop%20Installer.exe" `
                -OutFile $dockerInstaller -UseBasicParsing
        } catch {
            Write-Fail "Docker Desktopのダウンロードに失敗しました: $_"
        }

        Write-Step "Docker Desktopをインストールしています（数分かかります）..."
        $proc = Start-Process $dockerInstaller -ArgumentList "install", "--accept-license", "--quiet", "--backend=wsl-2" -Wait -PassThru
        if ($proc.ExitCode -ne 0 -and $proc.ExitCode -ne 3010) {
            Write-Fail "Docker Desktopのインストールに失敗しました (ExitCode: $($proc.ExitCode))"
        }
        Write-Success "Docker Desktopのインストール完了"
        Remove-Item $dockerInstaller -Force -ErrorAction SilentlyContinue
    }

    # --- ZIPダウンロード ---
    Write-Step "セットアップファイルをダウンロードしています..."
    try {
        $downloadUrl = "https://onedrive.live.com/download?resid=$ONEDRIVE_FILE_ID"
        Invoke-WebRequest -Uri $downloadUrl -OutFile $ZIP_PATH -UseBasicParsing
    } catch {
        Write-Fail "ZIPファイルのダウンロードに失敗しました: $_"
    }
    Write-Success "ダウンロード完了"

    # --- ZIP展開 ---
    Write-Step "ファイルを展開しています..."
    if (Test-Path $INSTALL_DIR) {
        Remove-Item $INSTALL_DIR -Recurse -Force
    }
    New-Item -ItemType Directory -Path $INSTALL_DIR -Force | Out-Null
    try {
        Expand-Archive -Path $ZIP_PATH -DestinationPath $INSTALL_DIR -Force
    } catch {
        Write-Fail "ZIPの展開に失敗しました: $_"
    }
    Remove-Item $ZIP_PATH -Force -ErrorAction SilentlyContinue
    Write-Success "展開完了: $INSTALL_DIR"

    # --- voicevox_resources フォルダ作成（空でOK） ---
    $voxDir = "$INSTALL_DIR\voicevox_resources"
    if (-not (Test-Path $voxDir)) {
        New-Item -ItemType Directory -Path $voxDir -Force | Out-Null
    }

    # --- フェーズ2への引継ぎ登録 ---
    "2" | Out-File $PHASE_FILE -Encoding utf8
    $scriptPath = $MyInvocation.MyCommand.Path
    $resumeCmd = "PowerShell -ExecutionPolicy Bypass -File `"$scriptPath`""
    Set-ItemProperty -Path $REGISTRY_KEY -Name $REGISTRY_NAME -Value $resumeCmd

    Write-Host ""
    Write-Host "======================================" -ForegroundColor Yellow
    Write-Host "  PCを再起動します。" -ForegroundColor Yellow
    Write-Host "  再起動後、自動でセットアップが続きます。" -ForegroundColor Yellow
    Write-Host "======================================" -ForegroundColor Yellow
    Start-Sleep -Seconds 5
    Restart-Computer -Force
    exit
}

# ============================================================
# フェーズ 2: Docker起動 + コンテナビルド + npm install
# ============================================================
if ($phase -eq "2") {

    Write-Host ""
    Write-Host "======================================" -ForegroundColor Cyan
    Write-Host "  n8n セットアップ再開 (フェーズ 2/2)" -ForegroundColor Cyan
    Write-Host "======================================" -ForegroundColor Cyan

    # --- レジストリの自動起動登録を削除 ---
    Remove-ItemProperty -Path $REGISTRY_KEY -Name $REGISTRY_NAME -ErrorAction SilentlyContinue

    # --- Docker Desktop 起動待ち ---
    Write-Step "Docker Desktopの起動を待っています..."
    $dockerExe = "C:\Program Files\Docker\Docker\Docker Desktop.exe"
    if (-not (Get-Process "Docker Desktop" -ErrorAction SilentlyContinue)) {
        Start-Process $dockerExe
    }

    $timeout = 120
    $elapsed = 0
    while ($elapsed -lt $timeout) {
        $result = docker info 2>&1
        if ($LASTEXITCODE -eq 0) { break }
        Write-Host "  待機中... ($elapsed 秒)" -ForegroundColor Gray
        Start-Sleep -Seconds 5
        $elapsed += 5
    }
    if ($elapsed -ge $timeout) {
        Write-Fail "Docker Desktopの起動がタイムアウトしました。Docker Desktopを手動で起動してからスクリプトを再実行してください。"
    }
    Write-Success "Docker Desktop 起動確認"

    # --- docker compose up --build ---
    Write-Step "コンテナをビルドして起動しています（初回は20〜40分かかります）..."
    Set-Location $INSTALL_DIR
    $proc = Start-Process "docker" -ArgumentList "compose", "up", "-d", "--build" -Wait -PassThru -NoNewWindow
    if ($proc.ExitCode -ne 0) {
        Write-Fail "docker compose up --build に失敗しました。'docker compose logs' でログを確認してください。"
    }
    Write-Success "コンテナ起動完了"

    # --- npm install ---
    Write-Step "Remotionパッケージをインストールしています..."
    $proc = Start-Process "docker" -ArgumentList "exec", "-u", "root", "n8n-ffmpeg", "sh", "-c", "cd /home/node/remotion-project && npm install" -Wait -PassThru -NoNewWindow
    if ($proc.ExitCode -ne 0) {
        Write-Fail "npm installに失敗しました。'docker logs n8n-ffmpeg' でログを確認してください。"
    }
    Write-Success "npm install完了"

    # --- フェーズファイル削除 ---
    Remove-Item $PHASE_FILE -Force -ErrorAction SilentlyContinue

    # --- 完了 ---
    Write-Host ""
    Write-Host "======================================" -ForegroundColor Green
    Write-Host "  セットアップ完了！" -ForegroundColor Green
    Write-Host "======================================" -ForegroundColor Green
    Write-Host ""
    Write-Host "ブラウザで以下のURLを開いてn8nにアクセスしてください：" -ForegroundColor White
    Write-Host "  http://localhost:5678" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "次のステップ：" -ForegroundColor White
    Write-Host "  1. n8nのアカウントを作成する" -ForegroundColor White
    Write-Host "  2. ワークフローをインポートする（n8n_workflow.json）" -ForegroundColor White
    Write-Host "  3. Credentialsを設定する" -ForegroundColor White
    Write-Host ""
    Read-Host "Enterを押して終了"
}
