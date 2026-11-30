# Install-SendToShortcut.ps1 - 「送る」メニューにショートカットを登録するスクリプト
# UTF-8 で保存

Add-Type -AssemblyName System.Windows.Forms

$scriptDir = $PSScriptRoot
if (-not $scriptDir) {
    $scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Definition
}

$moveScriptPath = Join-Path $scriptDir "Move-Files.ps1"

if (-not (Test-Path -LiteralPath $moveScriptPath)) {
    [System.Windows.Forms.MessageBox]::Show("Move-Files.ps1 が見つかりません:`n$moveScriptPath", "エラー", [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Error) | Out-Null
    exit
}

# 送る (SendTo) フォルダのパスを取得
$sendToFolder = [Environment]::GetFolderPath('SendTo')

if (-not (Test-Path -LiteralPath $sendToFolder)) {
    [System.Windows.Forms.MessageBox]::Show("「送る」フォルダが見つかりません:`n$sendToFolder", "エラー", [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Error) | Out-Null
    exit
}

$shortcutName = "番組フォルダへ自動移動.lnk"
$shortcutPath = Join-Path $sendToFolder $shortcutName

try {
    $wshShell = New-Object -ComObject WScript.Shell
    $shortcut = $wshShell.CreateShortcut($shortcutPath)
    
    $shortcut.TargetPath = "powershell.exe"
    # -WindowStyle Hidden でコマンドプロンプトの黒い画面を出さずに裏で実行
    $shortcut.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$moveScriptPath`""
    $shortcut.WorkingDirectory = $scriptDir
    $shortcut.Description = "ルール一覧 (rules.csv) に基づいてファイルを指定フォルダへ自動移動します"
    # アイコン設定 (shell32.dll フォルダ移動/仕分けイメージ)
    $shortcut.IconLocation = "imageres.dll, 162"
    $shortcut.Save()

    $msg = "「送る」メニューへの登録が完了しました！`n`n" +
           "■ 登録ショートカット: $shortcutName`n" +
           "■ 保存先: $shortcutPath`n`n" +
           "エクスプローラーでファイルを選択し、右クリック ➔「送る」➔「番組フォルダへ自動移動」が使用可能になりました。"
    
    [System.Windows.Forms.MessageBox]::Show($msg, "登録完了", [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Information) | Out-Null
} catch {
    [System.Windows.Forms.MessageBox]::Show("ショートカット作成中にエラーが発生しました:`n$_", "エラー", [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Error) | Out-Null
}
