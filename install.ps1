[CmdletBinding(PositionalBinding = $false)]
param(
    [switch]$All,
    [switch]$List,
    [switch]$Copy,
    [string]$Target,
    [switch]$Force,
    [switch]$Uninstall,
    [switch]$Help,

    [Parameter(Position = 0, ValueFromRemainingArguments = $true)]
    [string[]]$Skills = @()
)

$ErrorActionPreference = 'Stop'

$SkillsSrc = Join-Path $PSScriptRoot 'skills'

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

if ([string]::IsNullOrWhiteSpace($Target)) {
    $rawTarget = if (-not [string]::IsNullOrWhiteSpace($env:SKILLS_DIR)) {
        $env:SKILLS_DIR
    } else {
        Join-Path $HOME '.agents\skills'
    }
    $TargetDir = Resolve-HomePath -Path $rawTarget
} else {
    $TargetDir = Resolve-HomePath -Path $Target
}

function Show-Usage {
    @'
Usage: .\install.ps1 [options] [skill ...]

Install or update skills from toybox-42 into your local skills directory.

Options:
  -All              Install or update all skills
  -List             List available skills and their install status
  -Copy             Copy skill files instead of creating NTFS junctions
  -Target <dir>     Target skills directory (default: ~/.agents/skills or $env:SKILLS_DIR)
  -Force            Replace existing real directories when creating junctions
  -Uninstall        Remove selected (or -All) skills from the target directory
  -Help             Show this help message

Examples:
  .\install.ps1 -List
  .\install.ps1 -All
  .\install.ps1 alfred
  .\install.ps1 -Copy -All
  .\install.ps1 -Target ~/.claude/skills alfred
  .\install.ps1 -Uninstall alfred
'@ | Write-Output
}

function Get-AvailableSkills {
    if (-not (Test-Path -LiteralPath $SkillsSrc -PathType Container)) {
        return @()
    }
    $found = @()
    foreach ($dir in (Get-ChildItem -LiteralPath $SkillsSrc -Directory | Sort-Object Name)) {
        if (Test-Path -LiteralPath (Join-Path $dir.FullName 'SKILL.md') -PathType Leaf) {
            $found += $dir.Name
        }
    }
    return $found
}

function Test-SkillExists {
    param([string]$Name)
    if ([string]::IsNullOrWhiteSpace($Name) -or $Name.Contains('/') -or $Name.Contains('\')) {
        return $false
    }
    $skillFile = Join-Path (Join-Path $SkillsSrc $Name) 'SKILL.md'
    return (Test-Path -LiteralPath $skillFile -PathType Leaf)
}

function Get-ExistingItem {
    param([Parameter(Mandatory = $true)][string]$Path)
    return (Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue)
}

function Test-IsReparsePoint {
    param([Parameter(Mandatory = $true)][string]$Path)
    $item = Get-ExistingItem -Path $Path
    if ($null -eq $item) {
        return $false
    }
    return (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0)
}

function Remove-SkillTarget {
    param([Parameter(Mandatory = $true)][string]$Path)
    $item = Get-ExistingItem -Path $Path
    if ($null -eq $item) {
        return
    }
    if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
        if ($item.PSIsContainer) {
            [System.IO.Directory]::Delete($Path, $false)
        } else {
            [System.IO.File]::Delete($Path)
        }
    } else {
        Remove-Item -LiteralPath $Path -Recurse -Force
    }
}

function Show-SkillList {
    param([switch]$ToStdErr)
    $header = "Available skills in $SkillsSrc (target: $TargetDir):"
    if ($ToStdErr) {
        [Console]::Error.WriteLine($header)
    } else {
        Write-Output $header
    }
    foreach ($skill in (Get-AvailableSkills)) {
        $dest = Join-Path $TargetDir $skill
        $item = Get-ExistingItem -Path $dest
        if ($null -ne $item -and (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0)) {
            $linkTarget = if ($item.Target) { ($item.Target -join ', ') } else { 'unknown' }
            $status = "installed (junction -> $linkTarget)"
        } elseif ($null -ne $item -and $item.PSIsContainer) {
            $status = 'installed (copy)'
        } else {
            $status = 'not installed'
        }
        $line = ('  {0,-28} {1}' -f $skill, $status)
        if ($ToStdErr) {
            [Console]::Error.WriteLine($line)
        } else {
            Write-Output $line
        }
    }
}

function Install-Skill {
    param([Parameter(Mandatory = $true)][string]$Skill)
    $src = Join-Path $SkillsSrc $Skill
    $dest = Join-Path $TargetDir $Skill

    if (-not $Copy) {
        $existing = Get-ExistingItem -Path $dest
        if ($null -ne $existing) {
            if (Test-IsReparsePoint -Path $dest) {
                Remove-SkillTarget -Path $dest
            } elseif ($Force) {
                Remove-SkillTarget -Path $dest
            } else {
                [Console]::Error.WriteLine("Skip ${Skill}: ${dest} already exists and is not a junction (re-run with -Force to replace).")
                $script:ExitCode = 1
                return
            }
        }
        New-Item -ItemType Junction -Path $dest -Target $src | Out-Null
        Write-Output "Linked   ${Skill} -> ${dest}"
    } else {
        Remove-SkillTarget -Path $dest
        Copy-Item -LiteralPath $src -Destination $dest -Recurse -Force
        Write-Output "Copied   ${Skill} -> ${dest}"
    }
}

function Uninstall-Skill {
    param([Parameter(Mandatory = $true)][string]$Skill)
    $dest = Join-Path $TargetDir $Skill
    $existing = Get-ExistingItem -Path $dest
    if ($null -ne $existing) {
        Remove-SkillTarget -Path $dest
        Write-Output "Removed  ${Skill} (${dest})"
    } else {
        Write-Output "Absent   ${Skill} (not installed in ${TargetDir})"
    }
}

if ($Help) {
    Show-Usage
    exit 0
}

if (-not (Test-Path -LiteralPath $SkillsSrc -PathType Container)) {
    [Console]::Error.WriteLine("Error: skills directory not found at $SkillsSrc")
    exit 1
}

if ($List) {
    Show-SkillList
    exit 0
}

$selected = @()
if ($All) {
    $selected = @(Get-AvailableSkills)
} else {
    $selected = @($Skills | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
}

if ($selected.Count -eq 0) {
    Show-Usage
    Write-Output ''
    Show-SkillList
    exit 0
}

foreach ($skill in $selected) {
    if (-not (Test-SkillExists -Name $skill)) {
        [Console]::Error.WriteLine("Error: unknown skill '$skill'.")
        [Console]::Error.WriteLine('')
        Show-SkillList -ToStdErr
        exit 1
    }
}

if (-not $Uninstall) {
    if (-not (Test-Path -LiteralPath $TargetDir -PathType Container)) {
        New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
    }
}

$script:ExitCode = 0
foreach ($skill in $selected) {
    if ($Uninstall) {
        Uninstall-Skill -Skill $skill
    } else {
        Install-Skill -Skill $skill
    }
}

exit $script:ExitCode
