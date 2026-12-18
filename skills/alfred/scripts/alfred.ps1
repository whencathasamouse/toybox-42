[CmdletBinding()]
param(
    [ValidateSet('list', 'status', 'switch')]
    [string]$Action = 'status',

    [string]$Profile,

    [string]$ProfilesDir,

    [string]$ActiveFile
)

$ErrorActionPreference = 'Stop'

$skillRoot = Split-Path -Parent $PSScriptRoot

function Resolve-HomePath {
    param([Parameter(Mandatory = $true)][string]$Path)
    if ($Path -eq '~') {
        return $HOME
    }
    if ($Path.StartsWith('~/') -or $Path.StartsWith('~\')) {
        $rest = $Path.Substring(2) -replace '/', '\'
        return (Join-Path $HOME $rest)
    }
    return $Path
}

function Resolve-ConfiguredPath {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$BaseDir
    )
    $expanded = Resolve-HomePath -Path $Path
    if (-not [System.IO.Path]::IsPathRooted($expanded)) {
        return [System.IO.Path]::GetFullPath((Join-Path $BaseDir ($expanded -replace '/', '\')))
    }
    return $expanded
}

function Get-LocalConfig {
    $candidates = @(
        (Join-Path $skillRoot 'config.local.json'),
        (Join-Path $HOME '.gemini\config\alfred.local.json')
    )
    foreach ($path in $candidates) {
        if (Test-Path -LiteralPath $path -PathType Leaf) {
            return @{
                Data = (Get-Content -LiteralPath $path -Raw | ConvertFrom-Json)
                Dir  = (Split-Path -Parent $path)
            }
        }
    }
    return $null
}

$localConfig = Get-LocalConfig

if (-not [string]::IsNullOrWhiteSpace($ProfilesDir)) {
    $ProfilesDir = Resolve-ConfiguredPath -Path $ProfilesDir -BaseDir (Get-Location).Path
} else {
    $configuredProfilesDir = if ($null -ne $localConfig -and $null -ne $localConfig.Data.antigravity) {
        $localConfig.Data.antigravity.profilesDir
    } else {
        $null
    }
    if (-not [string]::IsNullOrWhiteSpace($configuredProfilesDir)) {
        $ProfilesDir = Resolve-ConfiguredPath -Path $configuredProfilesDir -BaseDir $localConfig.Dir
    } else {
        $repoProfilesDir = Join-Path $skillRoot 'profiles'
        $hasRepoProfiles = (Test-Path -LiteralPath $repoProfilesDir -PathType Container) -and @(
            Get-ChildItem -LiteralPath $repoProfilesDir -Filter '*.json' -File |
                Where-Object { -not $_.Name.EndsWith('.example.json', [System.StringComparison]::OrdinalIgnoreCase) }
        ).Count -gt 0
        $ProfilesDir = if ($hasRepoProfiles) {
            $repoProfilesDir
        } else {
            Join-Path $HOME '.gemini\config\skill-profiles'
        }
    }
}

if (-not [string]::IsNullOrWhiteSpace($ActiveFile)) {
    $ActiveFile = Resolve-ConfiguredPath -Path $ActiveFile -BaseDir (Get-Location).Path
} else {
    $configuredActiveFile = if ($null -ne $localConfig -and $null -ne $localConfig.Data.antigravity) {
        $localConfig.Data.antigravity.skillsJson
    } else {
        $null
    }
    if (-not [string]::IsNullOrWhiteSpace($configuredActiveFile)) {
        $ActiveFile = Resolve-ConfiguredPath -Path $configuredActiveFile -BaseDir $localConfig.Dir
    } else {
        $ActiveFile = Join-Path $HOME '.gemini\config\skills.json'
    }
}

function Get-FileSha256 {
    param([Parameter(Mandatory = $true)][string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
}

function Get-SavedProfiles {
    if (-not (Test-Path -LiteralPath $ProfilesDir -PathType Container)) {
        return @()
    }
    return @(
        Get-ChildItem -LiteralPath $ProfilesDir -Filter '*.json' -File |
            Where-Object { -not $_.Name.EndsWith('.example.json', [System.StringComparison]::OrdinalIgnoreCase) } |
            Sort-Object BaseName
    )
}

function Get-MatchingProfileNames {
    param(
        [string]$ActivePath,
        [System.IO.FileInfo[]]$Profiles
    )
    if (-not (Test-Path -LiteralPath $ActivePath -PathType Leaf)) {
        return @()
    }
    $activeHash = Get-FileSha256 -Path $ActivePath
    $matches = @()
    foreach ($p in $Profiles) {
        if ((Get-FileSha256 -Path $p.FullName) -eq $activeHash) {
            $matches += $p.BaseName
        }
    }
    return $matches
}

$profiles = Get-SavedProfiles

switch ($Action) {
    'list' {
        if ($profiles.Count -eq 0) {
            Write-Output "No saved profiles found in $ProfilesDir"
            exit 0
        }
        $activeNames = Get-MatchingProfileNames -ActivePath $ActiveFile -Profiles $profiles
        foreach ($p in $profiles) {
            if ($activeNames -contains $p.BaseName) {
                Write-Output "* $($p.BaseName) (active)"
            } else {
                Write-Output "  $($p.BaseName)"
            }
        }
    }

    'status' {
        if (-not (Test-Path -LiteralPath $ActiveFile -PathType Leaf)) {
            Write-Output "Active profile: none (skills.json missing at $ActiveFile)"
            exit 0
        }
        $activeNames = Get-MatchingProfileNames -ActivePath $ActiveFile -Profiles $profiles
        $label = if ($activeNames.Count -gt 0) {
            $activeNames -join ', '
        } else {
            'custom (does not match any saved profile)'
        }
        Write-Output "Active profile: $label"

        $parsed = Get-Content -LiteralPath $ActiveFile -Raw | ConvertFrom-Json
        $entries = @(if ($null -ne $parsed.entries) { $parsed.entries })
        $inherits = @(if ($null -ne $parsed.inherits) { $parsed.inherits })
        Write-Output "Entries ($($entries.Count)), Inherits ($($inherits.Count)):"
        foreach ($e in $entries) {
            $incCount = if ($null -ne $e.include_only) { @($e.include_only).Count } else { 0 }
            $excCount = if ($null -ne $e.exclude) { @($e.exclude).Count } else { 0 }
            Write-Output "  - path: $($e.path) | include_only: $incCount | exclude: $excCount"
        }
        foreach ($i in $inherits) {
            $incCount = if ($null -ne $i.include_only) { @($i.include_only).Count } else { 0 }
            $excCount = if ($null -ne $i.exclude) { @($i.exclude).Count } else { 0 }
            Write-Output "  - inherits: $($i.path) | include_only: $incCount | exclude: $excCount"
        }
    }

    'switch' {
        if ([string]::IsNullOrWhiteSpace($Profile)) {
            Write-Error 'The -Profile parameter is required when -Action is "switch".'
            exit 1
        }
        $profileName = if ($Profile.EndsWith('.json', [System.StringComparison]::OrdinalIgnoreCase)) {
            $Profile.Substring(0, $Profile.Length - 5)
        } else {
            $Profile
        }
        $sourcePath = Join-Path $ProfilesDir "$profileName.json"
        if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) {
            $available = @($profiles | ForEach-Object { $_.BaseName }) -join ', '
            Write-Error "Profile '$profileName' not found at $sourcePath. Available: $available"
            exit 1
        }

        $null = Get-Content -LiteralPath $sourcePath -Raw | ConvertFrom-Json

        $activeDir = Split-Path -Parent $ActiveFile
        if (-not (Test-Path -LiteralPath $activeDir -PathType Container)) {
            New-Item -ItemType Directory -Path $activeDir -Force | Out-Null
        }
        Copy-Item -LiteralPath $sourcePath -Destination $ActiveFile -Force

        $srcHash = Get-FileSha256 -Path $sourcePath
        $dstHash = Get-FileSha256 -Path $ActiveFile
        if ($srcHash -ne $dstHash) {
            Write-Error "Hash mismatch after copying '$sourcePath' to '$ActiveFile'."
            exit 1
        }

        Write-Output "Switched active skills.json to profile '$profileName' (SHA256=$dstHash)."
        Write-Output 'Antigravity will load the updated skills on the next turn.'
    }
}
