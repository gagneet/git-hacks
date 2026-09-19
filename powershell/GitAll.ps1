<#
.SYNOPSIS
    Run a git chore across every repository under a folder. PowerShell 7+ on Windows, Linux, macOS.
    Replaces get-all-branches.ps1 / get-branches-all-repo.ps1, which checked out every branch
    to pull it (slow, and it fails on any repo with uncommitted changes).

.EXAMPLE
    ./GitAll.ps1 status
    ./GitAll.ps1 pull -Root D:\src          # ff-only pull + fast-forward all local branches
    ./GitAll.ps1 track                      # local branch for every origin/* branch
    ./GitAll.ps1 prune -WhatIf              # show branches whose remote is gone
    ./GitAll.ps1 exec -Run 'git log -1 --oneline'
    ./GitAll.ps1 clone -Owner gagneet       # clone all GitHub repos (needs gh)
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Position = 0)]
    [ValidateSet('status', 'pull', 'track', 'prune', 'exec', 'clone')]
    [string]$Command = 'status',
    [string]$Root = '.',
    [int]$Depth = 3,
    [string]$Run,
    [string]$Owner
)

function Get-Repos {
    # Stop at dependency and dot-folders so tool checkouts aren't treated as projects.
    $skip = 'node_modules', 'venv', 'vendor'
    $queue = [System.Collections.Generic.Queue[object]]::new()
    $queue.Enqueue(@((Get-Item $Root), 0))
    while ($queue.Count) {
        $dir, $level = $queue.Dequeue()
        if (Test-Path (Join-Path $dir.FullName '.git')) { $dir.FullName; continue }
        if ($level -ge $Depth) { continue }
        Get-ChildItem $dir.FullName -Directory -Force -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -notin $skip -and -not $_.Name.StartsWith('.') } |
            ForEach-Object { $queue.Enqueue(@($_, ($level + 1))) }
    }
}

function Get-DefaultBranch {
    $b = git symbolic-ref -q --short refs/remotes/origin/HEAD 2>$null
    if ($b) { return $b -replace '^origin/' }
    git show-ref -q --verify refs/heads/main
    if ($LASTEXITCODE) { 'master' } else { 'main' }
}

if ($Command -eq 'clone') {
    if (-not $Owner) { throw 'clone needs -Owner <GitHub user or org>' }
    Push-Location $Root
    try {
        gh repo list $Owner --limit 1000 --json name,sshUrl | ConvertFrom-Json |
            Where-Object { -not (Test-Path $_.name) } |
            ForEach-Object { Write-Host "==> cloning $($_.name)"; git clone -q $_.sshUrl $_.name }
    }
    finally { Pop-Location }
    return
}
if ($Command -eq 'exec' -and -not $Run) { throw "exec needs -Run '<command>'" }

foreach ($repo in Get-Repos | Sort-Object) {
    $name = [IO.Path]::GetRelativePath((Resolve-Path $Root), $repo)
    Push-Location $repo
    try {
        switch ($Command) {
            'status' {
                $head = (git status -sb --porcelain | Select-Object -First 1) -replace '^## '
                $n = @(git status --porcelain).Count
                '{0,-45} {1,-12} {2}' -f $name, ($n ? "$n changed" : 'clean'), $head
            }
            'pull' {
                Write-Host "==> $name"
                git fetch --all --prune -q
                $cur = git branch --show-current
                if (-not $cur) { Write-Host '   detached HEAD, skipping pull' }
                elseif (git status --porcelain --untracked-files=no) { Write-Host "   uncommitted changes on $cur, skipping pull" }
                elseif (git rev-parse -q --verify '@{u}') {
                    git pull --ff-only -q
                    if ($LASTEXITCODE) { Write-Host "   $cur has diverged from upstream, left alone" }
                }
                foreach ($line in git for-each-ref --format='%(refname:short) %(upstream:short)' refs/heads) {
                    $b, $up = $line -split ' '
                    if (-not $up -or $b -eq $cur) { continue }
                    git show-ref -q --verify "refs/remotes/$up"
                    if ($LASTEXITCODE) { continue }   # upstream deleted: see prune
                    # Fetching into a local ref from '.' only succeeds on a fast-forward.
                    git fetch -q . "refs/remotes/${up}:refs/heads/$b" 2>$null
                    if ($LASTEXITCODE) { Write-Host "   $b has diverged from $up, left alone" }
                }
            }
            'track' {
                git fetch --all --prune -q
                foreach ($r in git for-each-ref --format='%(refname:short)' refs/remotes/origin) {
                    $b = $r -replace '^origin/'
                    if ($b -eq 'HEAD' -or $r -eq 'origin') { continue }
                    git show-ref -q --verify "refs/heads/$b"
                    if (-not $LASTEXITCODE) { continue }
                    if ($PSCmdlet.ShouldProcess("$name", "track $r")) { git branch -q --track $b $r }
                }
            }
            'prune' {
                git fetch --prune -q
                $keep = (git branch --show-current), (Get-DefaultBranch)
                # Only branches that HAD an upstream which is now deleted; never-pushed branches are kept.
                git for-each-ref --format='%(refname:short) %(upstream:track)' refs/heads |
                    Where-Object { $_ -match '^(\S+) \[gone\]$' -and $Matches[1] -notin $keep } |
                    ForEach-Object {
                        $b = ($_ -split ' ')[0]
                        if ($PSCmdlet.ShouldProcess("$name", "delete branch $b")) { git branch -D $b }
                    }
            }
            'exec' { Write-Host "==> $name"; Invoke-Expression $Run }
        }
    }
    catch { Write-Warning "$name`: $Command failed: $_" }
    finally { Pop-Location }
}
