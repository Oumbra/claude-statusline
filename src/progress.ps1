# progress : barre de progression des traitements de fond, affichée par la status line de Claude Code.
# Version Windows (PowerShell 5.1 ou 7) de la commande bash « progress » : mêmes options, mêmes fichiers.
#
#   progress.ps1 start <id> <total> [--label TEXTE] [--log FICHIER [--pattern REGEX]] [--glob MOTIF]
#       Déclare un traitement de <total> éléments, rattaché au dossier courant (le projet de la session).
#       L'avancement est calculé à chaque affichage, depuis la première source donnée :
#         --log F              dernier « [k/N] » écrit dans le journal F (k = fait) ;
#         --log F --pattern R  nombre de lignes du journal F qui contiennent l'expression R ;
#         --glob M             nombre de fichiers qui correspondent au motif M (ex. 'out/*.ogg') ;
#         sinon                la valeur donnée par « set » / « tick ».
#   progress.ps1 set <id> <fait>      avancement absolu
#   progress.ps1 tick <id> [n]        avancement +n (défaut 1)
#   progress.ps1 done <id>            terminé (la barre disparaît aussitôt)
#   progress.ps1 rm <id>              retire le traitement
#   progress.ps1 list                 traitements connus
#   progress.ps1 render [dossier]     lignes de status line de ce dossier (usage interne)
#
# Temps restant : débit observé sur les 10 dernières minutes (historique <id>.hist).

$cfg = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $env:USERPROFILE '.claude' }
$jobs = Join-Path $cfg 'progress\jobs'
$utf8 = New-Object System.Text.UTF8Encoding $false
[void][IO.Directory]::CreateDirectory($jobs)

# /d/x, écrit par la version bash, devient d:/x.
function ConvertTo-WindowsPath([string]$path) { $path -replace '^/([a-zA-Z])(?=/|$)', '$1:' }

# Chemin comparable : d:/data/x quelle que soit l'écriture.
function Get-NormalPath([string]$path) { (ConvertTo-WindowsPath $path).Replace('\', '/').TrimEnd('/').ToLowerInvariant() }

function Get-JobFile([string]$id) { Join-Path $jobs "$id.job" }

function Read-Job([string]$id) {
    $job = @{}
    foreach ($line in [IO.File]::ReadAllLines((Get-JobFile $id))) {
        $i = $line.IndexOf('=')
        if ($i -gt 0) { $job[$line.Substring(0, $i)] = $line.Substring($i + 1) }
    }
    $job
}

function Save-Job([string]$id, $job) {
    $text = ($job.Keys | ForEach-Object { "$_=$($job[$_])" }) -join "`n"
    [IO.File]::WriteAllText((Get-JobFile $id), "$text`n", $utf8)
}

function Assert-Job([string]$id) {
    if (-not $id -or -not [IO.File]::Exists((Get-JobFile $id))) { [Console]::Error.WriteLine("traitement inconnu : $id"); exit 1 }
}

# Avancement actuel d'un traitement.
function Get-Current($job) {
    if ($job.log) {
        $log = ConvertTo-WindowsPath $job.log
        if (-not [IO.File]::Exists($log)) { return 0 }
        # Partage en écriture : le traitement écrit encore dans son journal.
        $stream = [IO.File]::Open($log, 'Open', 'Read', 'ReadWrite, Delete')
        try { $text = (New-Object IO.StreamReader($stream, $utf8)).ReadToEnd() } finally { $stream.Dispose() }
        if ($job.pattern) { return @(($text -split '\r?\n') -cmatch $job.pattern).Count }
        $last = [regex]::Match($text, '\[([0-9]+)/[0-9]+\]', 'RightToLeft')
        if ($last.Success) { return [long]$last.Groups[1].Value }
        return 0
    }
    if ($job.glob) { return @(Resolve-Path -Path (ConvertTo-WindowsPath $job.glob) -ErrorAction SilentlyContinue).Count }
    [long]$job.done
}

function Get-Bar([string]$id, [string]$here, [long]$now) {
    $esc = [char]27; $width = 20
    $job = Read-Job $id
    if ((Get-NormalPath $job.cwd) -ne $here) { return }
    $total = [long]$job.total
    if ($total -le 0) { return }
    $k = [long](Get-Current $job)
    $hist = Join-Path $jobs "$id.hist"
    # Terminé (100 %) : retiré tout de suite, la barre ne reste pas affichée.
    if ($k -ge $total -or $job.status -eq 'done') {
        [IO.File]::Delete((Get-JobFile $id)); [IO.File]::Delete($hist); return
    }

    # Historique (instant, avancement) : une ligne à chaque progression, 10 dernières minutes gardées.
    $old = @(if ([IO.File]::Exists($hist)) { [IO.File]::ReadAllLines($hist) | Where-Object { $_ -match '^\d+ \d+$' } })
    $lines = $old
    if (-not $lines.Count -or $lines[-1].Split(' ')[1] -ne "$k") { $lines += "$now $k" }
    $last = $lines[-1]
    $age = $now - [long]$last.Split(' ')[0]  # secondes depuis la dernière progression
    if ($age -gt 7200) { return }  # aucune progression depuis 2 h : abandonné
    $lines = @($lines | Where-Object { [long]$_.Split(' ')[0] -ge $now - 600 })
    if (-not $lines.Count) { $lines = @($last) }
    if (($lines -join "`n") -ne ($old -join "`n")) {
        # Une autre session peut écrire le même fichier au même instant : sans gravité.
        try { [IO.File]::WriteAllText($hist, ($lines -join "`n") + "`n", $utf8) } catch { Write-Verbose "$_" }
    }

    if ($age -gt 1800) {
        $eta = "⏸ no progress for $([math]::Floor($age / 60)) min"
    } else {
        $first = $lines[0].Split(' '); $t0 = [long]$first[0]; $k0 = [long]$first[1]
        if ($k -gt $k0 -and $now -gt $t0) {
            $left = [math]::Floor(($total - $k) * ($now - $t0) / ($k - $k0))
            $h = [math]::Floor($left / 3600); $m = [math]::Floor($left % 3600 / 60)
            $eta = if ($h -gt 0) { 'remaining: {0} h {1:00} min' -f $h, $m } elseif ($m -gt 0) { "remaining: $m min" } else { 'remaining: < 1 min' }
        } else { $eta = 'remaining: calculating…' }
    }
    $fill = [int][math]::Floor($width * $k / $total)
    $bar = ('█' * $fill) + ('░' * ($width - $fill))
    $label = if ($job.label) { "$($job.label) " } else { '' }
    "$label$esc[38;2;19;161;14m$bar$esc[0m $k/$total $esc[1m$([math]::Floor(100 * $k / $total))%$esc[0m $esc[3;38;2;75;75;71m$eta$esc[0m"
}

$command, $id, $value = $args[0], $args[1], $args[2]
switch -CaseSensitive ($command) {
    'start' {
        $total = [long]0
        if (-not $id -or -not [long]::TryParse("$value", [ref]$total) -or $total -le 0) {
            [Console]::Error.WriteLine('usage : progress.ps1 start <id> <total> [options]'); exit 1
        }
        $here = $PWD.ProviderPath
        $job = [ordered]@{ total = $total; cwd = Get-NormalPath $here; started = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds(); done = 0 }
        for ($i = 3; $i -lt $args.Count; $i += 2) {
            $option = "$($args[$i])"; $text = "$($args[$i + 1])"
            switch -CaseSensitive ($option) {
                '--label' { $job['label'] = $text }
                '--pattern' { $job['pattern'] = $text }
                { $_ -cin '--log', '--glob' } {
                    $path = (ConvertTo-WindowsPath $text).Replace('\', '/')
                    if ($path -notmatch '^([a-zA-Z]:|/)') { $path = $here.Replace('\', '/').TrimEnd('/') + "/$path" }
                    $job[$option.Substring(2)] = $path
                }
                default {
                    if ($option -cnotin '--label', '--pattern') { [Console]::Error.WriteLine("option inconnue : $option"); exit 1 }
                }
            }
        }
        [IO.File]::Delete((Join-Path $jobs "$id.hist"))
        Save-Job $id $job
    }
    'set' { Assert-Job $id; $job = Read-Job $id; $job['done'] = [long]$value; Save-Job $id $job }
    'tick' {
        Assert-Job $id; $job = Read-Job $id
        $step = if ($null -ne $value) { [long]$value } else { 1 }
        $job['done'] = [long]$job.done + $step; Save-Job $id $job
    }
    'done' { Assert-Job $id; $job = Read-Job $id; $job['status'] = 'done'; $job['done'] = $job.total; Save-Job $id $job }
    'rm' { if ($id) { [IO.File]::Delete((Get-JobFile $id)); [IO.File]::Delete((Join-Path $jobs "$id.hist")) } }
    'list' {
        foreach ($file in [IO.Directory]::GetFiles($jobs, '*.job')) {
            $name = [IO.Path]::GetFileNameWithoutExtension($file); $job = Read-Job $name
            '{0,-24} {1}/{2}  {3}  {4}' -f $name, (Get-Current $job), $job.total, $job.label, $job.cwd
        }
    }
    'render' {
        $here = Get-NormalPath $(if ($id) { $id } else { $PWD.ProviderPath })
        $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
        foreach ($file in [IO.Directory]::GetFiles($jobs, '*.job')) {
            # Un traitement illisible ne doit pas masquer les autres.
            try { Get-Bar ([IO.Path]::GetFileNameWithoutExtension($file)) $here $now } catch { Write-Verbose "$_" }
        }
    }
    default {
        foreach ($line in [IO.File]::ReadAllLines($PSCommandPath)) {
            if (-not $line.StartsWith('#')) { break }
            $line -replace '^# ?', ''
        }
        exit 1
    }
}
