param(
    [Parameter(Mandatory = $true)] [string]$Target,
    [string]$Harness = "",
    [switch]$Check,
    [switch]$WhatIf
)

$ErrorActionPreference = "Stop"
$frameworkRoot = Split-Path -Parent $PSScriptRoot
$sourceRoot = Join-Path $frameworkRoot "java-spring"
. (Join-Path $PSScriptRoot "harness.ps1")
$targetRoot = [System.IO.Path]::GetFullPath($Target)
$configPath = Join-Path $targetRoot ".agent-workflow\config.yaml"
$runnerSource = Join-Path $frameworkRoot "tools\xueguo.ps1"
$runnerTarget = Join-Path $targetRoot ".agent-workflow\xueguo.ps1"
if (-not (Test-Path -LiteralPath $targetRoot -PathType Container)) { throw "Target project directory does not exist: $targetRoot" }
if (-not (Test-Path -LiteralPath $configPath)) { throw "Missing .agent-workflow/config.yaml. Run install.ps1 first." }

$configContent = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8
if ([string]::IsNullOrWhiteSpace($Harness)) {
    $harnessMatch = [regex]::Match($configContent, '(?m)^\s*harness:\s*["'']?([^\s"''#]+)')
    if ($harnessMatch.Success) { $Harness = $harnessMatch.Groups[1].Value.Trim() } else { $Harness = "cursor" }
}
$adapter = Get-HarnessManifest $frameworkRoot $Harness
$rulesRelative = Get-HarnessRelativePath $adapter.rules_path
$skillsRelative = Get-HarnessRelativePath $adapter.skills_path

function Get-RelativeFiles([string]$Root) {
    if (-not (Test-Path -LiteralPath $Root)) { return @() }
    return Get-ChildItem -LiteralPath $Root -Recurse -File | ForEach-Object {
        $_.FullName.Substring($Root.Length).TrimStart('\')
    }
}

$adds = @()
$updates = @()
foreach ($pair in @(@("rules", $rulesRelative), @("skills", $skillsRelative))) {
    $sourceDir = Join-Path $sourceRoot (".cursor\" + $pair[0])
    $targetDir = Join-Path $targetRoot (Get-HarnessWindowsPath $pair[1])
    foreach ($relative in (Get-RelativeFiles $sourceDir)) {
        $source = Join-Path $sourceDir $relative
        $target = Join-Path $targetDir $relative
        if (-not (Test-Path -LiteralPath $target)) { $adds += "$($pair[1])\$relative"; continue }
        $sourceHash = (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash
        $targetHash = (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash
        if ($sourceHash -ne $targetHash) { $updates += "$($pair[1])\$relative" }
    }
}

$version = (Get-Content (Join-Path $frameworkRoot "VERSION") -Raw).Trim()
$missingRolloverThreshold = -not ($configContent -match '(?m)^\s*rollover_threshold_tokens\s*:')
$missingHarnessConfig = -not ($configContent -match '(?m)^\s*harness\s*:')
$missingSkillRoot = -not ($configContent -match '(?m)^\s*skill_root\s*:')
Write-Output "Framework version: $version"
Write-Output "Harness: $Harness"
Write-Output "New files: $($adds.Count)"
Write-Output "Changed files: $($updates.Count)"
$adds | ForEach-Object { Write-Output "ADD $_" }
$updates | ForEach-Object { Write-Output "UPDATE $_" }
if (-not (Test-Path -LiteralPath $runnerTarget)) { Write-Output "ADD .agent-workflow\xueguo.ps1" }
elseif ((Get-FileHash -LiteralPath $runnerSource -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $runnerTarget -Algorithm SHA256).Hash) { Write-Output "UPDATE .agent-workflow\xueguo.ps1" }
if ($missingRolloverThreshold) {
    Write-Warning "Project config has no rollover_threshold_tokens setting. Add context_management.rollover_threshold_tokens: 260000 manually; config.yaml is project-owned and will not be overwritten."
}
if ($missingHarnessConfig -or $missingSkillRoot) {
    Write-Warning "Project config has no framework.harness / framework.skill_root. Runner probes .cursor/skills and .claude/skills automatically; add them manually for explicit harness selection. config.yaml is project-owned and will not be overwritten."
}
if ($Check -or $WhatIf) { exit 0 }

foreach ($pair in @(@("rules", $rulesRelative), @("skills", $skillsRelative))) {
    $sourceDir = Join-Path $sourceRoot (".cursor\" + $pair[0])
    $targetDir = Join-Path $targetRoot (Get-HarnessWindowsPath $pair[1])
    if (-not (Test-Path -LiteralPath $targetDir)) { New-Item -ItemType Directory -Force -Path $targetDir | Out-Null }
    Copy-Item -Path (Join-Path $sourceDir "*") -Destination $targetDir -Recurse -Force
}
Copy-Item -LiteralPath $runnerSource -Destination $runnerTarget -Force
Set-Content -LiteralPath (Join-Path $targetRoot ".agent-workflow\managed-files.txt") -Value @($rulesRelative, $skillsRelative, ".agent-workflow/xueguo.ps1") -Encoding UTF8
Write-Output "Framework files upgraded. Project config and project space were preserved."
