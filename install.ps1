# Installe la status line de Claude Code sous Windows : trouve Git Bash, puis appelle install.sh.
#
#   powershell -ExecutionPolicy Bypass -File install.ps1 [-WithClaudeInstructions] [-Yes] [-Uninstall]
#
# Compatible Windows PowerShell 5.1 et PowerShell 7.
[CmdletBinding()]
param(
    [switch]$WithClaudeInstructions,  # ajoute PROGRESS.md et « @PROGRESS.md » à CLAUDE.md
    [switch]$Yes,                     # installe jq sans demander s'il est absent
    [switch]$Uninstall                # désinstalle et restaure la configuration précédente
)
$ErrorActionPreference = 'Stop'

# Le bash.exe de System32 est celui de WSL : il installerait dans Linux, pas dans Windows.
function Find-GitBash {
    $candidates = @()
    if ($env:CLAUDE_CODE_GIT_BASH_PATH) { $candidates += $env:CLAUDE_CODE_GIT_BASH_PATH }
    $git = Get-Command git.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($git) {
        # git.exe est dans cmd\, bin\ ou mingw64\bin\ : on remonte jusqu'au dossier qui contient bin\bash.exe.
        $dir = Split-Path $git.Source
        while ($dir) {
            $candidates += (Join-Path $dir 'bin\bash.exe')
            $dir = Split-Path $dir
        }
    }
    foreach ($base in @($env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if ($base) { $candidates += (Join-Path $base 'Git\bin\bash.exe') }
    }
    if ($env:LOCALAPPDATA) { $candidates += (Join-Path $env:LOCALAPPDATA 'Programs\Git\bin\bash.exe') }
    $candidates += (Join-Path $env:USERPROFILE 'scoop\apps\git\current\bin\bash.exe')
    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
    }
}

$bash = Find-GitBash
if (-not $bash) {
    Write-Host 'Erreur : Git Bash est requis. Installez Git pour Windows (winget install --id Git.Git), puis relancez.' -ForegroundColor Red
    exit 1
}

$options = @()
if ($WithClaudeInstructions) { $options += '--with-claude-instructions' }
if ($Yes) { $options += '--yes' }
if ($Uninstall) { $options += '--uninstall' }

# La sortie d'install.sh est en UTF-8.
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { Write-Verbose "$_" }
# --login : met les outils de Git Bash (grep, sed, cygpath...) dans le PATH.
& $bash --login ((Join-Path $PSScriptRoot 'install.sh') -replace '\\', '/') @options
exit $LASTEXITCODE
