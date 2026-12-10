# Tests de la version Windows, dans un dossier temporaire et sans appel réseau (pas d'identifiants).
# Le PATH est réduit à Windows : ni Git Bash, ni git, ni jq ne sont accessibles.
$ErrorActionPreference = 'Stop'
$env:PATH = "$env:SystemRoot\System32;$env:SystemRoot\System32\WindowsPowerShell\v1.0"
$root = Split-Path $PSScriptRoot
$tmp = Join-Path ([IO.Path]::GetTempPath()) "claude statusline $PID"
$cfg = Join-Path $tmp 'config dir'
$env:CLAUDE_CONFIG_DIR = $cfg
$utf8 = New-Object System.Text.UTF8Encoding $false
$ansi = "$([char]27)\[[0-9;]*m"
$script:fails = 0

function Assert-Equal([string]$name, $actual, $expected) {
    if ("$actual" -ceq "$expected") { Write-Host "ok   $name" }
    else { Write-Host "FAIL $name`n  attendu : $expected`n  obtenu  : $actual"; $script:fails++ }
}
function Write-File([string]$path, [string]$text) {
    [void][IO.Directory]::CreateDirectory((Split-Path $path)); [IO.File]::WriteAllText($path, $text, $utf8)
}
function Read-File([string]$path) { [IO.File]::ReadAllText($path) }
function Invoke-Install { powershell -NoProfile -ExecutionPolicy Bypass -File "$root\install.ps1" @args | Out-Null }

# Lance la commande de settings.json comme Claude Code : entrée et sortie en octets UTF-8, par des tubes.
function Invoke-Raw([string]$json) {
    $start = New-Object Diagnostics.ProcessStartInfo 'cmd.exe', "/d /s /c `"$((Read-File "$cfg\settings.json" | ConvertFrom-Json).statusLine.command)`""
    $start.UseShellExecute = $false; $start.RedirectStandardInput = $true; $start.RedirectStandardOutput = $true
    $start.StandardOutputEncoding = $utf8
    $process = [Diagnostics.Process]::Start($start)
    $bytes = $utf8.GetBytes($json)
    $process.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length); $process.StandardInput.Close()
    $process.StandardOutput.ReadToEnd()
}
function Invoke-StatusLine([string]$json) { (Invoke-Raw $json) -replace $ansi, '' }

try {
    # --- Installation sur une configuration existante
    $before = "{`n  `"hooks`": {`"statusLine`": [`"<a> & 'é'`"]},`n  `"statusLine`": {`"type`": `"command`", `"command`": `"echo é`"},`n  `"model`": `"opus`"`n}`n"
    Write-File "$cfg\settings.json" $before
    Write-File "$cfg\statusline.sh" 'echo ancien'
    Write-File "$cfg\CLAUDE.md" '# Perso'
    Invoke-Install -WithClaudeInstructions; Assert-Equal 'installation' $LASTEXITCODE 0
    Invoke-Install -WithClaudeInstructions; Assert-Equal 'réinstallation' $LASTEXITCODE 0
    $settings = Read-File "$cfg\settings.json" | ConvertFrom-Json
    Assert-Equal 'autres réglages gardés' "$($settings.model) $($settings.hooks.statusLine)" "opus <a> & 'é'"
    Assert-Equal 'refreshInterval' $settings.statusLine.refreshInterval 2
    Assert-Equal 'CLAUDE.md' (Read-File "$cfg\CLAUDE.md") "# Perso`n@PROGRESS.md`n"

    # --- Rendu
    $project = Join-Path $tmp 'Projet é'
    Write-File "$project\.git\HEAD" "ref: refs/heads/feat/x`n"
    Write-File "$cfg\cache\usage.json" '{"limits":[{"kind":"weekly_scoped","percent":95,"scope":{"model":"Fable"}}]}'
    Write-File "$cfg\.caveman-active" 'full'
    $json = @{
        model = @{ display_name = 'Opus' }; effort = @{ level = 'high' }; session_id = 'abc'
        workspace = @{ current_dir = $project }; context_window = @{ used_percentage = 12.7 }
        rate_limits = @{
            five_hour = @{ used_percentage = 75; resets_at = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() + 7990 }
            seven_day = @{ used_percentage = 0 }
        }
    } | ConvertTo-Json -Depth 5
    $main = 'feat/x · Opus (high) · Context: 12% · Session: 75% - 2 h 13 min · Week: 0% · Fable: 95% · Caveman: Full'
    $raw = Invoke-Raw $json
    Assert-Equal 'ligne principale' ($raw -replace $ansi, '') $main
    $codes = ([regex]::Matches($raw, '\[([0-9;]*)m') | ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -ne '0' }) -join ' '
    Assert-Equal 'couleurs' $codes '38;2;136;23;152 38;2;97;214;214 38;2;19;161;14 38;2;193;156;0 3;38;2;75;75;71 38;2;19;161;14 38;2;231;72;86 38;2;215;135;0'
    Assert-Equal 'entrée vide' (Invoke-StatusLine '{}') 'Fable: 95% · Caveman: Full'
    Write-File "$tmp\arbre\.git" "gitdir: ../Projet é/.git/worktrees/w`n"
    Write-File "$project\.git\worktrees\w\HEAD" "ref: refs/heads/w`n"
    Assert-Equal 'worktree' (Invoke-StatusLine (@{ cwd = "$tmp\arbre" } | ConvertTo-Json)) 'w · Fable: 95% · Caveman: Full'
    Write-File "$cfg\cache\usage.json" '{"limits":[{"kind":"weekly_scoped","percent":0,"scope":{"model":"Fable"}}]}'
    Assert-Equal 'Fable masqué à 0 %' (Invoke-StatusLine '{}') 'Caveman: Full'

    # --- Barres de progression
    $progress = "$cfg\progress\bin\progress.ps1"
    function Invoke-Progress { powershell -NoProfile -ExecutionPolicy Bypass -File $progress @args }
    function Get-Bars { (& $progress render $project) -replace $ansi, '' }
    $half = '██████████░░░░░░░░░░'
    Push-Location -LiteralPath $project
    Invoke-Progress start t 10 --label 'Test é'; Invoke-Progress tick t 4; Invoke-Progress tick t
    Assert-Equal 'progress tick' ((Invoke-StatusLine $json) -split "`n")[1] "Test é $half 5/10 50% remaining: calculating…"
    Invoke-Progress rm t
    Write-File "$project\j.log" "[1/4] a [2/4] b`n"
    Invoke-Progress start t 4 --log j.log
    Assert-Equal 'progress --log' (Get-Bars) "$half 2/4 50% remaining: calculating…"
    Invoke-Progress start t 2 --log j.log --pattern 'b$'
    Assert-Equal 'progress --pattern' (Get-Bars) "$half 1/2 50% remaining: calculating…"
    Write-File "$project\1.ogg" ''
    Invoke-Progress start t 2 --glob '*.ogg'
    Assert-Equal 'progress --glob' (Get-Bars) "$half 1/2 50% remaining: calculating…"
    Write-File "$cfg\progress\jobs\t.hist" "$([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - 300) 0`n"
    Assert-Equal 'temps restant' (Get-Bars) "$half 1/2 50% remaining: 5 min"
    Invoke-Progress done t
    Assert-Equal 'progress terminé' "$(Get-Bars)$(Get-ChildItem "$cfg\progress\jobs")" ''
    Pop-Location

    # --- Désinstallation
    Invoke-Install -Uninstall; Assert-Equal 'désinstallation' $LASTEXITCODE 0
    Assert-Equal 'settings.json restauré' (Read-File "$cfg\settings.json") $before
    Assert-Equal 'statusline.sh intact' (Read-File "$cfg\statusline.sh") 'echo ancien'
    Assert-Equal 'CLAUDE.md restauré' (Read-File "$cfg\CLAUDE.md") "# Perso`n"
    Assert-Equal 'aucun reste' ('progress', 'PROGRESS.md', 'statusline.ps1', 'claude-statusline-backup' | Where-Object { Test-Path "$cfg\$_" }) ''

    # --- settings.json invalide, puis autres configurations de départ
    Write-File "$cfg\settings.json" '{oups'
    Invoke-Install; Assert-Equal 'JSON invalide refusé' $LASTEXITCODE 1
    Assert-Equal 'JSON invalide intact' (Read-File "$cfg\settings.json") '{oups'
    Write-File "$cfg\settings.json" "{`n  `"model`": `"opus`"`n}`n"
    Invoke-Install; Invoke-Install -Uninstall
    Assert-Equal 'sans statusLine au départ' (Read-File "$cfg\settings.json") "{`n  `"model`": `"opus`"`n}`n"
    Remove-Item -Recurse -Force $cfg
    Invoke-Install; Assert-Equal 'configuration vierge' $LASTEXITCODE 0
    Invoke-Install -Uninstall
    Assert-Equal 'retour à vide' ((Read-File "$cfg\settings.json") -replace '\s', '') '{}'
} finally {
    Set-Location $root
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
if ($script:fails) { Write-Host "$script:fails échec(s)."; exit 1 }
Write-Host 'Tout passe.'
