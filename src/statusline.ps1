# Statusline Claude Code pour Windows, sans Git Bash ni jq. Même rendu que statusline.sh :
# branche git · modèle (effort) · contexte · session (5 h, + durée avant reset) · semaine (7 j) · Fable (7 j) · Caveman.
# Compatible Windows PowerShell 5.1. Aucun processus externe au rendu : il doit rester bien sous le
# refreshInterval (2 s).
param([switch]$RefreshUsage)  # usage interne : met à jour le cache d'usage, sans rien afficher

$cfg = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $env:USERPROFILE '.claude' }
$utf8 = New-Object System.Text.UTF8Encoding $false
$credentials = Join-Path $cfg '.credentials.json'
$cache = Join-Path $cfg 'cache\usage.json'
$esc = [char]27

# Quota hebdomadaire Fable : absent de l'entrée statusline, lu via l'API OAuth d'usage (même source
# que /usage). Silencieux si pas de token, pas de réseau ou pas de quota Fable.
if ($RefreshUsage) {
    try {
        $token = ([IO.File]::ReadAllText($credentials) | ConvertFrom-Json).claudeAiOauth.accessToken
        if (-not $token) { exit }
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $request = [Net.WebRequest]::Create('https://api.anthropic.com/api/oauth/usage')
        $request.Timeout = 3000
        $request.Headers.Add('Authorization', "Bearer $token")
        $request.Headers.Add('anthropic-beta', 'oauth-2025-04-20')
        $response = $request.GetResponse()
        $fresh = (New-Object IO.StreamReader($response.GetResponseStream(), $utf8)).ReadToEnd()
        $response.Close()
        [IO.File]::WriteAllText($cache, $fresh, $utf8)
    } catch { Write-Verbose "$_" }
    exit
}

$now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
$json = (New-Object IO.StreamReader([Console]::OpenStandardInput(), $utf8)).ReadToEnd()
$data = $null
try { $data = $json | ConvertFrom-Json } catch { Write-Verbose "$_" }

# Cache d'usage de 60 s, rafraîchi en arrière-plan : ce rendu lit l'ancien, le suivant aura le nouveau.
$usage = $null
try {
    if (-not [IO.File]::Exists($cache)) {
        [void][IO.Directory]::CreateDirectory((Split-Path $cache))
        [IO.File]::WriteAllText($cache, '')
        [IO.File]::SetLastWriteTimeUtc($cache, [DateTime]::UtcNow.AddHours(-1))
    }
    if ([IO.File]::Exists($credentials) -and ([DateTime]::UtcNow - [IO.File]::GetLastWriteTimeUtc($cache)).TotalSeconds -ge 60) {
        [IO.File]::SetLastWriteTimeUtc($cache, [DateTime]::UtcNow)  # même en échec : pas de nouvel appel avant 60 s
        # UseShellExecute : le processus n'hérite pas de la sortie standard, que Claude Code attendrait.
        $start = New-Object Diagnostics.ProcessStartInfo 'powershell.exe'
        $start.Arguments = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`" -RefreshUsage"
        $start.UseShellExecute = $true
        $start.WindowStyle = 'Hidden'
        [void][Diagnostics.Process]::Start($start)
    }
    $usage = [IO.File]::ReadAllText($cache) | ConvertFrom-Json
} catch { Write-Verbose "$_" }

# Couleurs RGB fixes (palette Campbell de Windows Terminal) : les codes ANSI de base (31, 32…)
# changeraient de teinte selon le thème du terminal.
$magenta = '38;2;136;23;152'; $cyan = '38;2;97;214;214'; $green = '38;2;19;161;14'; $yellow = '38;2;193;156;0'
$red = '38;2;231;72;86'; $orange = '38;2;215;135;0'; $gray = '38;2;75;75;71'

# « libellé N% » coloré vert / jaune ≥ 70 / rouge ≥ 90.
function Format-Percent([string]$label, $value) {
    $p = [math]::Truncate([double]$value)
    $color = if ($p -ge 90) { $red } elseif ($p -ge 70) { $yellow } else { $green }
    "$label $esc[${color}m$p%$esc[0m"
}

# Durée restante « 2 h 13 min » / « 45 min », en gris italique ; vide si déjà passée.
function Format-Remaining($epoch) {
    $left = [math]::Truncate([double]$epoch) - $now
    if ($left -le 0) { return }
    $h = [math]::Floor($left / 3600); $m = [math]::Floor($left % 3600 / 60)
    $text = if ($h -gt 0) { '{0} h {1:00} min' -f $h, $m } else { "$m min" }
    "$esc[3;${gray}m$text$esc[0m"
}

# Remonte jusqu'au .git et lit HEAD, sans appeler git. « .git » est un fichier dans un worktree ou
# un sous-module : il donne alors le vrai dossier.
function Get-GitBranch([string]$path) {
    $dir = [IO.DirectoryInfo]$path
    while ($dir) {
        $git = Join-Path $dir.FullName '.git'
        if ([IO.File]::Exists($git)) {
            $target = [IO.File]::ReadAllText($git).Trim() -replace '^gitdir:\s*', ''
            $git = [IO.Path]::GetFullPath([IO.Path]::Combine($dir.FullName, $target))
        }
        $file = Join-Path $git 'HEAD'
        if ([IO.File]::Exists($file)) {
            $head = [IO.File]::ReadAllText($file).Trim()
            if ($head.StartsWith('ref: refs/heads/')) { return $head.Substring(16) }
            return 'HEAD'
        }
        $dir = $dir.Parent
    }
}

$parts = @()
$dir = if ($data.workspace.current_dir) { $data.workspace.current_dir } else { $data.cwd }
if ($dir) {
    try { $branch = Get-GitBranch $dir } catch { $branch = $null }
    if ($branch) { $parts += "$esc[${magenta}m$branch$esc[0m" }
}

$model = $data.model.display_name
if ($model) {
    if ($data.effort.level) { $model += " ($($data.effort.level))" }
    $parts += "$esc[${cyan}m$model$esc[0m"
}

if ($null -ne $data.context_window.used_percentage) { $parts += Format-Percent 'Context:' $data.context_window.used_percentage }
$fiveHour = $data.rate_limits.five_hour
if ($null -ne $fiveHour.used_percentage) {
    $session = Format-Percent 'Session:' $fiveHour.used_percentage
    if ($fiveHour.resets_at) {
        $left = Format-Remaining $fiveHour.resets_at
        if ($left) { $session += " - $left" }
    }
    $parts += $session
}
if ($null -ne $data.rate_limits.seven_day.used_percentage) { $parts += Format-Percent 'Week:' $data.rate_limits.seven_day.used_percentage }

# Fable : quota par modèle dans « limits » (format serveur récent) ou « model_scoped » (ancien).
$fable = $null
foreach ($limit in $usage.limits) {
    if ($limit.kind -eq 'weekly_scoped' -and ($limit | ConvertTo-Json -Depth 10 -Compress) -match 'fable') { $fable = $limit.percent; break }
}
if ($null -eq $fable) {
    foreach ($limit in $usage.model_scoped) {
        if ($limit.display_name -match 'fable') { $fable = $limit.utilization; break }
    }
}
if ($null -ne $fable -and [double]$fable -ge 1) { $parts += Format-Percent 'Fable:' $fable }

# Badge Caveman : mode de la session, sinon drapeau global ; liens symboliques et valeurs inconnues refusés.
$flag = Join-Path $cfg '.caveman-active'
if ($data.session_id -match '^[A-Za-z0-9_-]{1,128}$') {
    $sessionFlag = Join-Path $cfg ".caveman-sessions\$($data.session_id).mode"
    if ([IO.File]::Exists($sessionFlag)) { $flag = $sessionFlag }
}
try {
    if ([IO.File]::Exists($flag) -and -not ([IO.File]::GetAttributes($flag) -band [IO.FileAttributes]::ReparsePoint)) {
        $mode = ([IO.File]::ReadAllText($flag) -split '\r?\n')[0].ToLowerInvariant() -replace '[^a-z0-9-]', ''
        if ($mode -in 'lite', 'full', 'ultra', 'wenyan-lite', 'wenyan', 'wenyan-full', 'wenyan-ultra', 'commit', 'review', 'compress') {
            $parts += "$esc[${orange}mCaveman: $($mode.Substring(0, 1).ToUpperInvariant())$($mode.Substring(1))$esc[0m"
        }
    }
} catch { Write-Verbose "$_" }

$out = $parts -join ' · '

# Traitements de fond du projet de la session : une ligne par traitement sous la ligne principale.
$progress = Join-Path $cfg 'progress\bin\progress.ps1'
if ([IO.File]::Exists($progress)) {
    $bars = & $progress render $(if ($dir) { $dir } else { $PWD.ProviderPath })
    if ($bars) { $out += "`n" + ($bars -join "`n") }
}

# Octets UTF-8 écrits directement : la console de Windows PowerShell 5.1 abîmerait « · » et « █ ».
$bytes = $utf8.GetBytes($out)
$stdout = [Console]::OpenStandardOutput()
$stdout.Write($bytes, 0, $bytes.Length)
$stdout.Flush()
