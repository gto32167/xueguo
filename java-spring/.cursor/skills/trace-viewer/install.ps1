param(
    [ValidateSet("workbuddy", "cursor", "claude", "custom")] [string]$Agent = "workbuddy",
    [ValidateSet("project", "user")] [string]$Scope = "project",
    [string]$ProjectRoot = "",
    [string]$Target = "",
    [switch]$Force,
    [switch]$WhatIf
)

# 把 trace-viewer 技能安装到其他 Agent 的技能目录。默认安装到当前项目的 WorkBuddy 技能目录。
# 只复制 SKILL.md 和 scripts\ 两个部分；不修改项目配置，不调用框架安装或升级流程。
# 脚本内不含非 ASCII 字符，Windows PowerShell 5.1 无需字节序标记即可读取。

$ErrorActionPreference = "Stop"
$sourceRoot = $PSScriptRoot
$homeDir = if ($env:USERPROFILE) { $env:USERPROFILE } else { $HOME }

$destinations = @{
    "workbuddy" = ".workbuddy\skills"
    "cursor" = ".cursor\skills"
    "claude" = ".claude\skills"
}
if ($Agent -eq "custom") {
    if ([string]::IsNullOrWhiteSpace($Target)) { throw "Pass -Target <skills directory> when -Agent is custom." }
    $skillsRoot = [System.IO.Path]::GetFullPath($Target)
} else {
    if ($Scope -eq "user") { $skillsRoot = Join-Path $homeDir $destinations[$Agent] }
    else {
        $base = if ([string]::IsNullOrWhiteSpace($ProjectRoot)) { (Get-Location).Path } else { [System.IO.Path]::GetFullPath($ProjectRoot) }
        $skillsRoot = Join-Path $base $destinations[$Agent]
    }
}
$destination = Join-Path $skillsRoot "trace-viewer"

$conflict = $false
foreach ($relative in @("SKILL.md", "scripts\trace-view.ps1")) {
    $targetFile = Join-Path $destination $relative
    if ((Test-Path -LiteralPath $targetFile -PathType Leaf) -and ((Get-FileHash -LiteralPath (Join-Path $sourceRoot $relative) -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $targetFile -Algorithm SHA256).Hash)) { $conflict = $true }
}
if ($conflict -and -not $Force) { throw "A different trace-viewer skill already exists at $destination. Review it, then rerun with -Force to overwrite." }

Write-Output "Agent: $Agent ($Scope scope)"
Write-Output "Destination: $destination"
if ($WhatIf) { exit 0 }

if (-not (Test-Path -LiteralPath (Join-Path $destination "scripts"))) { New-Item -ItemType Directory -Force -Path (Join-Path $destination "scripts") | Out-Null }
Copy-Item -LiteralPath (Join-Path $sourceRoot "SKILL.md") -Destination (Join-Path $destination "SKILL.md") -Force
Copy-Item -LiteralPath (Join-Path $sourceRoot "scripts\trace-view.ps1") -Destination (Join-Path $destination "scripts\trace-view.ps1") -Force

# WorkBuddy uses the agent_created flag to allow later edits through skill management.
if ($Agent -eq "workbuddy") {
    $path = Join-Path $destination "SKILL.md"
    $text = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8)
    if ($text -notmatch '(?m)^agent_created:\s*true\s*$') {
        $text = [regex]::Replace($text, '(?m)^(description:.*\r?\n)', ('$1' + "agent_created: true" + [Environment]::NewLine), 1)
        [System.IO.File]::WriteAllText($path, $text, (New-Object System.Text.UTF8Encoding($false)))
    }
}
Write-Output "Installed. Restart the agent session or reload skills if the new skill does not show up."
