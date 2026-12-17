param(
    [Parameter(Mandatory = $true)] [string]$Target,
    [Parameter(Mandatory = $true)] [string]$ProjectId,
    [string]$ProjectSpace = "",
    [string]$Harness = "cursor",
    [switch]$WhatIf
)

$ErrorActionPreference = "Stop"
$frameworkRoot = Split-Path -Parent $PSScriptRoot
$sourceRoot = Join-Path $frameworkRoot "java-spring"
. (Join-Path $PSScriptRoot "harness.ps1")
$adapter = Get-HarnessManifest $frameworkRoot $Harness
$rulesRelative = Get-HarnessRelativePath $adapter.rules_path
$skillsRelative = Get-HarnessRelativePath $adapter.skills_path
$targetRoot = [System.IO.Path]::GetFullPath($Target)
if (-not (Test-Path -LiteralPath $targetRoot -PathType Container)) {
    throw "Target project directory does not exist: $targetRoot"
}
if ([string]::IsNullOrWhiteSpace($ProjectId)) { throw "ProjectId is required." }
if ([string]::IsNullOrWhiteSpace($ProjectSpace)) {
    $ProjectSpace = Join-Path (Split-Path -Parent $targetRoot) "xueguo-projects"
}
$projectSpaceRoot = [System.IO.Path]::GetFullPath($ProjectSpace)
$projectDir = Join-Path $projectSpaceRoot $ProjectId

function Ensure-Directory([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -ItemType Directory -Force -Path $Path | Out-Null
    }
}

$version = (Get-Content (Join-Path $frameworkRoot "VERSION") -Raw).Trim()
if ($WhatIf) {
    Write-Output "Framework version: $version"
    Write-Output "Harness: $Harness (rules: $rulesRelative, skills: $skillsRelative)"
    Write-Output "Target project: $targetRoot"
    Write-Output "Project space: $projectDir"
    exit 0
}

foreach ($pair in @(@("rules", $rulesRelative), @("skills", $skillsRelative))) {
    $source = Join-Path $sourceRoot (".cursor\" + $pair[0])
    $destination = Join-Path $targetRoot (Get-HarnessWindowsPath $pair[1])
    Ensure-Directory $destination
    Copy-Item -Path (Join-Path $source "*") -Destination $destination -Recurse -Force
}

$agentDir = Join-Path $targetRoot ".agent-workflow"
Ensure-Directory $agentDir
$configPath = Join-Path $agentDir "config.yaml"
if (-not (Test-Path -LiteralPath $configPath)) {
    $config = @"
framework:
  name: xueguo
  version: $version
  harness: $Harness
  skill_root: $skillsRelative
project:
  id: $ProjectId
  name: $ProjectId
workspace:
  path: $projectSpaceRoot
  memory_mode: central
context_management:
  enabled: true
  rollover_threshold_tokens: 260000
  strategy: checkpoint_then_new_session
  checkpoint_directory: status/sessions
prd_slice_max_tokens: 6000
"@
    Set-Content -LiteralPath $configPath -Value $config.TrimStart() -Encoding UTF8
}

foreach ($directory in @("tasks", "requirements", "releases", "coordination", "environments", "memory", "retrospectives", "status")) {
    Ensure-Directory (Join-Path $projectDir $directory)
}
Ensure-Directory (Join-Path $projectDir "status\sessions")
$sessionTemplateTarget = Join-Path $projectDir "status\sessions\_template.yaml"
if (-not (Test-Path -LiteralPath $sessionTemplateTarget)) {
    Copy-Item -LiteralPath (Join-Path $frameworkRoot "templates\status\session-checkpoint.yaml") -Destination $sessionTemplateTarget
}
Copy-Item -LiteralPath (Join-Path $frameworkRoot "tools\xueguo.ps1") -Destination (Join-Path $agentDir "xueguo.ps1") -Force
Set-Content -LiteralPath (Join-Path $agentDir "managed-files.txt") -Value @($rulesRelative, $skillsRelative, ".agent-workflow/xueguo.ps1") -Encoding UTF8
Write-Output "Framework installed: $targetRoot"
Write-Output "Harness applied: $Harness (rules: $rulesRelative, skills: $skillsRelative)"
Write-Output "Project space prepared: $projectDir"
