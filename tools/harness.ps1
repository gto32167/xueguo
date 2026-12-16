# Harness 适配层：业务仓落点与技能目录解析的公共函数。
# 核心内容（规则、技能、编排器）与宿主布局解耦：harness/<name>/harness.json 描述目标落点，
# install.ps1 / upgrade.ps1 按适配清单复制，编排器按项目配置 framework.skill_root 定位技能脚本。

function Get-HarnessManifestPath([string]$FrameworkRoot, [string]$Name) {
    return Join-Path (Join-Path $FrameworkRoot "harness") (Join-Path $Name "harness.json")
}

function Get-HarnessManifest([string]$FrameworkRoot, [string]$Name) {
    if ([string]::IsNullOrWhiteSpace($Name)) { throw "Harness name is required." }
    $path = Get-HarnessManifestPath $FrameworkRoot $Name
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        $available = @()
        $harnessDir = Join-Path $FrameworkRoot "harness"
        if (Test-Path -LiteralPath $harnessDir -PathType Container) {
            $available = @(Get-ChildItem -LiteralPath $harnessDir -Directory | ForEach-Object { $_.Name })
        }
        throw "Harness adapter not found: $Name ($path). Available: $($available -join ', ')"
    }
    $manifest = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($field in @("name", "rules_path", "skills_path", "skill_root")) {
        if ([string]::IsNullOrWhiteSpace([string]$manifest.$field)) { throw "Harness manifest $path is missing field: $field" }
    }
    if ($manifest.name -ne $Name) { throw "Harness manifest $path name '$($manifest.name)' does not match directory '$Name'." }
    return $manifest
}

function Get-HarnessRelativePath([string]$Value) {
    return $Value.Trim().Replace("\", "/").Trim("/")
}

function Get-HarnessWindowsPath([string]$Relative) {
    return $Relative.Replace("/", "\")
}
