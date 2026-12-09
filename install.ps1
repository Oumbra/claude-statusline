# Installe la status line de Claude Code sous Windows. Ni Git Bash ni jq ne sont nécessaires.
#
#   powershell -ExecutionPolicy Bypass -File install.ps1 [-WithClaudeInstructions] [-Uninstall]
#
# Dossier cible : %CLAUDE_CONFIG_DIR%, sinon %USERPROFILE%\.claude.
# Compatible Windows PowerShell 5.1 et PowerShell 7.
[CmdletBinding()]
param(
    [switch]$WithClaudeInstructions,  # ajoute PROGRESS.md et « @PROGRESS.md » à CLAUDE.md
    [switch]$Uninstall                # désinstalle et restaure la configuration précédente
)
$ErrorActionPreference = 'Stop'

$src = Join-Path $PSScriptRoot 'src'
$cfg = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $env:USERPROFILE '.claude' }
$cfg = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($cfg)
$settings = Join-Path $cfg 'settings.json'
$claudeMd = Join-Path $cfg 'CLAUDE.md'
$progressMd = Join-Path $cfg 'PROGRESS.md'
$bin = Join-Path $cfg 'progress\bin'
$jobs = Join-Path $cfg 'progress\jobs'
$backup = Join-Path $cfg 'claude-statusline-backup'  # état d'avant la première installation
$utf8 = New-Object System.Text.UTF8Encoding $false

function Stop-Install([string]$message) { Write-Host "Erreur : $message" -ForegroundColor Red; exit 1 }
function Read-Text([string]$path) { if (Test-Path -LiteralPath $path) { [IO.File]::ReadAllText($path) } else { '' } }
function Write-Text([string]$path, [string]$text) { [IO.File]::WriteAllText($path, $text, $utf8) }
function Remove-IfExists([string]$path) { if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force } }
function Copy-IfExists([string]$from, [string]$to) { if (Test-Path -LiteralPath $from) { Copy-Item -LiteralPath $from -Destination $to -Force } }

function Test-JsonObject([string]$json) {
    try { $value = $json | ConvertFrom-Json } catch { return $false }
    $value -is [Management.Automation.PSCustomObject]
}

# Position de la clé « statusLine » à la racine du JSON. settings.json est modifié en place, sans le
# réécrire avec ConvertTo-Json, qui changerait la mise en forme de tout le fichier.
function Find-StatusLine([string]$json) {
    $depth = 0; $previous = $null; $found = $null; $comma = -1
    foreach ($token in [regex]::Matches($json, '"(?:[^"\\]|\\.)*"|[{}\[\],:]|[^\s{}\[\],:"]+')) {
        $text = $token.Value
        if ($found) {
            if ($depth -eq 1 -and $text -in ',', '}') {
                $found.ValueEnd = $previous.Index + $previous.Length
                if ($text -eq ',') { $found.NextComma = $token.Index }
                return $found
            }
            if ($found.ValueStart -lt 0 -and $text -ne ':') { $found.ValueStart = $token.Index }
        } elseif ($depth -eq 1 -and $text -ceq '"statusLine"' -and $previous.Value -in '{', ',') {
            $found = @{ KeyStart = $token.Index; ValueStart = -1; ValueEnd = -1; PreviousComma = $comma; NextComma = -1 }
        }
        if ($text -in '{', '[') { $depth++ } elseif ($text -in '}', ']') { $depth-- }
        if ($depth -eq 1 -and $text -eq ',') { $comma = $token.Index }
        $previous = $token
    }
}

function Get-StatusLine([string]$json) {
    $at = Find-StatusLine $json
    if ($at) { $json.Substring($at.ValueStart, $at.ValueEnd - $at.ValueStart) }
}

# Remplace ou ajoute la valeur de « statusLine » ; supprime la clé si $value est vide.
function Set-StatusLine([string]$value) {
    $json = Read-Text $settings
    if (-not $json.Trim()) { $json = "{}`n" }
    $at = Find-StatusLine $json
    if ($at -and $value) {
        $new = $json.Substring(0, $at.ValueStart) + $value + $json.Substring($at.ValueEnd)
    } elseif ($at) {
        $from = $at.KeyStart; $to = $at.ValueEnd
        if ($at.NextComma -ge 0) {
            $to = $at.NextComma + 1
            while ($to -lt $json.Length -and [char]::IsWhiteSpace($json[$to])) { $to++ }
        } elseif ($at.PreviousComma -ge 0) { $from = $at.PreviousComma }
        $new = $json.Substring(0, $from) + $json.Substring($to)
    } elseif ($value) {
        $open = $json.IndexOf('{') + 1
        $rest = $json.Substring($open)
        $rest = if ($rest.TrimStart().StartsWith('}')) { "`n" + $rest.TrimStart() } else { ",$rest" }
        $new = $json.Substring(0, $open) + "`n  `"statusLine`": $value$rest"
    } else { return }
    if (-not (Test-JsonObject $new)) { Stop-Install "échec de la mise à jour de $settings. Le fichier n'a pas été modifié." }
    Write-Text $settings $new
}

$current = Read-Text $settings
if ($current.Trim() -and -not (Test-JsonObject $current)) {
    Stop-Install "$settings n'est pas un JSON valide. Rien n'a été modifié."
}

if ($Uninstall) {
    $statusLine = Get-StatusLine $current
    if ($statusLine -and ($statusLine | ConvertFrom-Json).command -match '/statusline\.(sh|ps1)"$') {
        $previous = (Read-Text (Join-Path $backup 'statusLine.json')).Trim()
        if ($previous -eq 'null') { $previous = '' }
        Set-StatusLine $previous
    }

    Remove-IfExists (Join-Path $cfg 'statusline.ps1')
    Remove-IfExists (Join-Path $bin 'progress.ps1')
    # Version bash, si install.sh a servi auparavant.
    $script = Join-Path $cfg 'statusline.sh'
    if ((Read-Text $script).Contains('# Statusline Claude Code : branche git')) {
        Remove-IfExists $script
        Remove-IfExists (Join-Path $bin 'progress')
    }
    foreach ($name in 'statusline.sh', 'statusline.ps1') { Copy-IfExists (Join-Path $backup $name) (Join-Path $cfg $name) }
    Copy-IfExists (Join-Path $backup 'progress') (Join-Path $bin 'progress')
    if (Test-Path -LiteralPath $jobs) {
        Get-ChildItem -LiteralPath $jobs -File | Where-Object { $_.Extension -in '.job', '.hist' } | Remove-Item -Force
    }
    foreach ($dir in $bin, $jobs, (Join-Path $cfg 'progress')) {
        if ((Test-Path -LiteralPath $dir) -and -not (Get-ChildItem -LiteralPath $dir -Force)) { Remove-Item -LiteralPath $dir }
    }

    $text = Read-Text $claudeMd
    if ($text -match '(?m)^@PROGRESS\.md') {
        Write-Text $claudeMd ($text -replace '(?m)^@PROGRESS\.md[^\n]*(\n|\z)', '')
        Remove-IfExists $progressMd
        Copy-IfExists (Join-Path $backup 'PROGRESS.md') $progressMd
    }

    foreach ($name in 'statusline.sh', 'statusline.ps1', 'statusLine.json', 'settings.json', 'progress', 'PROGRESS.md') {
        Remove-IfExists (Join-Path $backup $name)
    }
    if ((Test-Path -LiteralPath $backup) -and -not (Get-ChildItem -LiteralPath $backup -Force)) { Remove-Item -LiteralPath $backup }
    Write-Host "Status line désinstallée de $cfg"
    exit 0
}

if (-not (Test-Path -LiteralPath $backup)) {
    [void](New-Item -ItemType Directory -Force -Path $backup)
    foreach ($name in 'statusline.sh', 'statusline.ps1', 'settings.json') { Copy-IfExists (Join-Path $cfg $name) (Join-Path $backup $name) }
    Copy-IfExists (Join-Path $bin 'progress') (Join-Path $backup 'progress')
    $previous = Get-StatusLine $current
    if ($previous) { Write-Text (Join-Path $backup 'statusLine.json') $previous }
    Write-Host "Configuration précédente sauvegardée dans $backup"
}

[void](New-Item -ItemType Directory -Force -Path $bin, $jobs)
Copy-Item -LiteralPath (Join-Path $src 'statusline.ps1') -Destination $cfg -Force
Copy-Item -LiteralPath (Join-Path $src 'progress.ps1') -Destination $bin -Force

# Commande valable dans Git Bash comme dans PowerShell : Claude Code utilise l'un ou l'autre.
$target = (Join-Path $cfg 'statusline.ps1').Replace('\', '/')
$command = "powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$target`"".Replace('"', '\"')
Set-StatusLine "{`n    `"type`": `"command`",`n    `"command`": `"$command`",`n    `"refreshInterval`": 2`n  }"

if ($WithClaudeInstructions) {
    $text = Read-Text $claudeMd
    $imported = $text -match '(?m)^@PROGRESS\.md'
    $saved = Join-Path $backup 'PROGRESS.md'
    if (-not $imported -and -not (Test-Path -LiteralPath $saved)) { Copy-IfExists $progressMd $saved }
    Copy-Item -LiteralPath (Join-Path $src 'PROGRESS.windows.md') -Destination $progressMd -Force
    if (-not $imported) {
        if ($text -and -not $text.EndsWith("`n")) { $text += "`n" }
        Write-Text $claudeMd "$text@PROGRESS.md`n"
    }
    Write-Host "Instructions « progress » ajoutées à $claudeMd"
}

Write-Host "Status line installée dans $cfg"
Write-Host "Relancez Claude Code si elle n'apparaît pas."
