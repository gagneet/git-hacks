<#
.SYNOPSIS
    Clone every repository of every project in an Azure DevOps organization, one folder
    per project. Skips repos already cloned, so re-running picks up new ones.
    PowerShell 7+ on Windows, Linux, macOS; needs the Azure CLI (az).

.EXAMPLE
    ./Clone-AzureDevOps.ps1 -Organization https://dev.azure.com/myorg
    ./Clone-AzureDevOps.ps1 -Organization myorg -Ssh
#>
param(
    [string]$Organization = 'https://dev.azure.com/gagneet',
    [switch]$Ssh   # clone over SSH instead of HTTPS
)

if ($Organization -notmatch '^https?://') { $Organization = "https://dev.azure.com/$Organization" }

# Make sure we are signed in to Azure
az account show *> $null
if ($LASTEXITCODE) { az login --allow-no-subscriptions | Out-Null }

# Make sure we have the Azure DevOps extension installed
if (-not (az extension list --query "[?name=='azure-devops'].name" -o tsv)) {
    az extension add --name azure-devops | Out-Null
}

$Projects = az devops project list --organization $Organization --query 'value[].name' -o tsv
foreach ($Proj in $Projects) {
    New-Item -Path $Proj -ItemType Directory -Force | Out-Null
    # Previously this only entered the folder when it was newly created and never left it,
    # so a second project's repos were cloned inside the first project's folder.
    Push-Location $Proj
    try {
        $Repos = az repos list --organization $Organization --project $Proj | ConvertFrom-Json
        foreach ($Repo in $Repos | Where-Object { -not $_.isDisabled }) {
            if (Test-Path $Repo.name) { continue }
            Write-Host "Cloning $Proj/$($Repo.name)"
            git clone ($Ssh ? $Repo.sshUrl : $Repo.remoteUrl) $Repo.name
        }
    }
    finally { Pop-Location }
}
