# Move-Files.ps1 - エクスプローラー「送る」メニュー連携 ファイル自動移動スクリプト

[CmdletBinding()]
param(
    [switch]$Quiet,

    [Parameter(ValueFromRemainingArguments=$true)]
    [string[]]$TargetFiles
)

# Windows.Forms（ダイアログ表示用）をロード
Add-Type -AssemblyName System.Windows.Forms

$scriptDir = $PSScriptRoot
if (-not $scriptDir) {
    $scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Definition
}

$rulesPath = Join-Path $scriptDir "rules.csv"
$logPath   = Join-Path $scriptDir "move_history.log"

function Show-MsgBox {
    param(
        [string]$Message,
        [string]$Title = "ファイル自動移動",
        [System.Windows.Forms.MessageBoxIcon]$Icon = [System.Windows.Forms.MessageBoxIcon]::Information
    )
    if ($Quiet) {
        Write-Host "[$Title] $Message"
        return
    }
    [System.Windows.Forms.MessageBox]::Show($Message, $Title, [System.Windows.Forms.MessageBoxButtons]::OK, $Icon) | Out-Null
}

function Write-Log {
    param([string]$Message)
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logLine = "[$timestamp] $Message"
    Add-Content -LiteralPath $logPath -Value $logLine -Encoding UTF8
}

# 1. 対象ファイルの存在確認
if (-not $TargetFiles -or $TargetFiles.Count -eq 0) {
    Show-MsgBox "移動対象のファイルが指定されていません。`n`nエクスプローラーでファイルを選択し、右クリック「送る」から実行してください。" "注意" ([System.Windows.Forms.MessageBoxIcon]::Warning)
    exit
}

# 2. rules.csv の読み込み
if (-not (Test-Path -LiteralPath $rulesPath)) {
    Show-MsgBox "ルール設定ファイルが見つかりません:`n$rulesPath`n`nrules.csv を作成してください。" "エラー" ([System.Windows.Forms.MessageBoxIcon]::Error)
    exit
}

try {
    # UTF-8でCSV読み込み
    $rules = Import-Csv -LiteralPath $rulesPath -Encoding UTF8
} catch {
    Show-MsgBox "rules.csv の読み込みに失敗しました:`n$($_)" "エラー" ([System.Windows.Forms.MessageBoxIcon]::Error)
    exit
}

if (-not $rules -or $rules.Count -eq 0) {
    Show-MsgBox "rules.csv に有効なルールが記述されていません。" "警告" ([System.Windows.Forms.MessageBoxIcon]::Warning)
    exit
}

# カウンターと詳細記録
$successCount   = 0
$skippedCount   = 0
$unmatchedCount = 0
$details = @()

Write-Log "--- 処理開始 (選択ファイル数: $($TargetFiles.Count)) ---"

foreach ($rawPath in $TargetFiles) {
    # クォート除去・パス正規化
    $filePath = $rawPath.Trim('"').Trim("'")
    
    if (-not (Test-Path -LiteralPath $filePath)) {
        Write-Log "[エラー] ファイルが存在しません: $filePath"
        $skippedCount++
        $details += "× 存在しないファイル: $filePath"
        continue
    }

    # フォルダの場合はスキップ
    if (Test-Path -LiteralPath $filePath -PathType Container) {
        Write-Log "[スキップ] フォルダは対象外です: $filePath"
        $skippedCount++
        $details += "- スキップ(フォルダ): $(Split-Path $filePath -Leaf)"
        continue
    }

    $fileName = [System.IO.Path]::GetFileName($filePath)
    $matchedRule = $null

    # ルール一覧と照合 (先頭から順に部分一致検索)
    foreach ($rule in $rules) {
        $pattern = $rule.Pattern
        if ([string]::IsNullOrWhiteSpace($pattern)) { continue }

        if ($fileName.IndexOf($pattern, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
            $matchedRule = $rule
            break
        }
    }

    if ($matchedRule) {
        $targetFolder = $matchedRule.TargetFolder.Trim()
        
        # 移動先フォルダの存在確認・自動作成
        if (-not (Test-Path -LiteralPath $targetFolder)) {
            try {
                New-Item -ItemType Directory -Path $targetFolder -Force -ErrorAction Stop | Out-Null
                Write-Log "[作成] フォルダを作成しました: $targetFolder"
            } catch {
                Write-Log "[エラー] フォルダの作成に失敗しました ($targetFolder): $_"
                $skippedCount++
                $details += "× フォルダ作成失敗 ($fileName -> $targetFolder)"
                continue
            }
        }

        $destPath = Join-Path $targetFolder $fileName

        # 同名ファイル衝突の防止
        if (Test-Path -LiteralPath $destPath) {
            Write-Log "[スキップ] 移動先に同名ファイルが既に存在します: $destPath"
            $skippedCount++
            $details += "! 同名ファイルあり ($fileName)"
            continue
        }

        # 安全に移動
        try {
            Move-Item -LiteralPath $filePath -Destination $destPath -ErrorAction Stop
            Write-Log "[成功] $fileName -> $targetFolder"
            $successCount++
            $details += "○ 成功: $fileName -> $targetFolder"
        } catch {
            Write-Log "[エラー] 移動失敗 ($fileName): $_"
            $skippedCount++
            $details += "× 移動失敗 ($fileName): $_"
        }
    } else {
        Write-Log "[未一致] ルールに一致しないファイル: $fileName"
        $unmatchedCount++
        $details += "- ルール一致なし: $fileName"
    }
}

Write-Log "--- 処理終了 (成功: $successCount, スキップ/エラー: $skippedCount, 未一致: $unmatchedCount) ---"

# 結果メッセージ作成
$summaryMsg = "【ファイル自動移動 結果】`n" +
              "----------------------------------------`n" +
              "■ 成功: $successCount 件`n" +
              "■ スキップ / エラー: $skippedCount 件`n" +
              "■ ルール一致なし: $unmatchedCount 件`n`n"

if ($details.Count -le 10) {
    $summaryMsg += "【詳細】`n" + ($details -join "`n") + "`n`n"
} else {
    $summaryMsg += "【詳細 (一部表示)】`n" + (($details[0..9]) -join "`n") + "`n... 他 $($details.Count - 10) 件`n`n"
}

$summaryMsg += "詳細はログファイルをご確認ください:`n$logPath"

# 結果ポップアップ表示
$icon = [System.Windows.Forms.MessageBoxIcon]::Information
if ($skippedCount -gt 0) {
    $icon = [System.Windows.Forms.MessageBoxIcon]::Warning
}

Show-MsgBox $summaryMsg "ファイル自動移動 完了" $icon
