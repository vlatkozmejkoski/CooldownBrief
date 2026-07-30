# Links the repo addon into WoW's AddOns folder so edits apply after /reload.
# Usage:
#   pwsh tools/link-addon.ps1
#   pwsh tools/link-addon.ps1 -AddOnsPath "D:\World of Warcraft\_retail_\Interface\AddOns"

param(
  [string]$AddOnsPath = $env:WOW_ADDONS,
  [string]$LinkName = "CooldownBrief",
  [switch]$Force
)

$ErrorActionPreference = "Stop"
$repoAddon = (Resolve-Path (Join-Path $PSScriptRoot "..\addon\CooldownBrief")).Path

function Find-WowAddOns {
  $candidates = @(
    $env:WOW_ADDONS,
    "C:\Program Files (x86)\World of Warcraft\_retail_\Interface\AddOns",
    "C:\Program Files\World of Warcraft\_retail_\Interface\AddOns",
    "D:\World of Warcraft\_retail_\Interface\AddOns",
    "D:\Games\World of Warcraft\_retail_\Interface\AddOns",
    "E:\World of Warcraft\_retail_\Interface\AddOns",
    "C:\Program Files (x86)\World of Warcraft\_classic_\Interface\AddOns"
  ) | Where-Object { $_ -and $_.Trim() -ne "" }

  foreach ($path in $candidates) {
    if (Test-Path $path) {
      return (Resolve-Path $path).Path
    }
  }

  # Last resort: shallow search for _retail_\Interface\AddOns
  foreach ($root in @("C:\", "D:\", "E:\")) {
    if (-not (Test-Path $root)) { continue }
    $hit = Get-ChildItem -Path $root -Directory -Filter "AddOns" -Recurse -ErrorAction SilentlyContinue -Depth 6 |
      Where-Object { $_.FullName -match '\\_retail_\\Interface\\AddOns$' } |
      Select-Object -First 1
    if ($hit) {
      return $hit.FullName
    }
  }
  return $null
}

if (-not $AddOnsPath) {
  $AddOnsPath = Find-WowAddOns
}

if (-not $AddOnsPath -or -not (Test-Path $AddOnsPath)) {
  Write-Host @"
Could not find WoW AddOns folder.

Pass it explicitly:
  pwsh tools/link-addon.ps1 -AddOnsPath "X:\World of Warcraft\_retail_\Interface\AddOns"

Or set a permanent env var:
  setx WOW_ADDONS "X:\World of Warcraft\_retail_\Interface\AddOns"
"@
  exit 1
}

$linkPath = Join-Path $AddOnsPath $LinkName
Write-Host "Repo addon : $repoAddon"
Write-Host "AddOns dir : $AddOnsPath"
Write-Host "Link path  : $linkPath"

if (Test-Path $linkPath) {
  $item = Get-Item $linkPath -Force
  $isLink = $item.Attributes -band [IO.FileAttributes]::ReparsePoint
  if ($isLink) {
    $current = $item.Target
    if (-not $current -and $item.LinkType) {
      $current = (Get-Item $linkPath).Target
    }
    # Directory junctions expose .Target as string/array depending on PowerShell version.
    $targets = @($item.Target)
    if ($targets -contains $repoAddon -or ($targets.Count -eq 1 -and (Resolve-Path $targets[0] -ErrorAction SilentlyContinue).Path -eq $repoAddon)) {
      Write-Host "Already linked to this repository."
      Write-Host "Edit files in the repo, then type /reload in WoW."
      exit 0
    }
    if (-not $Force) {
      Write-Host "Existing link/junction found at $linkPath"
      Write-Host "Target: $($item.Target)"
      Write-Host "Re-run with -Force to replace it."
      exit 1
    }
    cmd /c rmdir "$linkPath"
  } else {
    if (-not $Force) {
      Write-Host "A real folder already exists at $linkPath"
      Write-Host "Move/rename that copy, or re-run with -Force to replace it with a junction."
      exit 1
    }
    $backup = "$linkPath.backup-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    Rename-Item -Path $linkPath -NewName (Split-Path $backup -Leaf)
    Write-Host "Moved existing folder to $backup"
  }
}

New-Item -ItemType Directory -Force -Path $AddOnsPath | Out-Null
cmd /c mklink /J "$linkPath" "$repoAddon" | Out-Host

if (-not (Test-Path $linkPath)) {
  Write-Error "Failed to create junction."
  exit 1
}

Write-Host ""
Write-Host "Linked. Workflow:"
Write-Host "  1. Edit files under $repoAddon"
Write-Host "  2. In WoW, run /reload"
Write-Host "  3. No copy step needed"
Write-Host ""
Write-Host "Optional: setx WOW_ADDONS `"$AddOnsPath`""
