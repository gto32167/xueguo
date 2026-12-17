$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$required = @(
    "VERSION",
    "LICENSE",
    "README.md",
    "docs\framework-architecture.md",
    "docs\context-management.md",
    "docs\change-risk-routing.md",
    "docs\dogfooding.md",
    "docs\versioning-and-upgrades.md",
    "docs\harness-adapters.md",
    "docs\independent-review.md",
    "docs\operations-loop.md",
    "docs\prd-slicing.md",
    "templates\requirements\current.yaml",
    "templates\requirements\change-request.md",
    "templates\tasks\task.yaml",
    "templates\bugs\verification-plan.yaml",
    "templates\bugs\api-probe.json",
    "templates\releases\manifest.yaml",
    "templates\coordination\conflict.yaml",
    "templates\memory\knowledge-entry.yaml",
    "templates\memory\validation-recipe.md",
    "templates\retrospectives\task-retrospective.md",
    "templates\status\project-status.yaml",
    "templates\status\session-checkpoint.yaml",
    "templates\changes\lightweight-change.yaml",
    "templates\reviews\review-report.md",
    "templates\operations\ops-signal.yaml",
    "harness\cursor\harness.json",
    "harness\claude-code\harness.json",
    "tools\harness.ps1",
    "java-spring\.cursor\rules\context-budget.mdc",
    "java-spring\.cursor\rules\change-risk-routing.mdc",
    "java-spring\.cursor\rules\并发执行规范.mdc",
    "java-spring\.cursor\skills\change-route\SKILL.md",
    "java-spring\.cursor\skills\bug-probe\SKILL.md",
    "java-spring\.cursor\skills\feature-analyze\SKILL.md",
    "java-spring\.cursor\skills\backend-feature-dev\SKILL.md",
    "java-spring\.cursor\skills\incremental-feature\SKILL.md",
    "java-spring\.cursor\skills\independent-review\SKILL.md",
    "java-spring\.cursor\skills\ops-feedback\SKILL.md",
    "java-spring\.cursor\skills\shared\boundaries-baseline.md",
    "java-spring\.cursor\skills\shared\parallel-playbook.md",
    "java-spring\.cursor\skills\shared\quality-gate.md",
    "java-spring\.cursor\skills\shared\toolbox.md",
    "java-spring\.cursor\skills\scripts\feature-check.ps1",
    "java-spring\.cursor\skills\scripts\api-probe.ps1",
    "java-spring\.cursor\skills\scripts\prd-slice.ps1",
    "java-spring\docs\features\_template\spec.md",
    "java-spring\docs\features\_template\tasks.md",
    "java-spring\docs\features\_template\verify.md",
    "java-spring\docs\features\_template\requirements-inventory.md",
    "java-spring\docs\features\_template\source-inventory.md",
    "java-spring\docs\features\_template\child-features.md",
    "java-spring\docs\features\_template\slice-inventory.md",
    "java-spring\docs\features\_template\e2e.md",
    "tools\install.ps1",
    "tools\upgrade.ps1",
    "tools\xueguo.ps1",
    "tools\hard-gates-smoke.ps1",
    "docs\workflow-runner.md",
    "docs\api-probe.md",
    "docs\hard-gates.md",
    "docs\trace-viewer.md",
    "java-spring\.cursor\skills\trace-viewer\SKILL.md",
    "java-spring\.cursor\skills\trace-viewer\scripts\trace-view.ps1",
    "java-spring\.cursor\skills\trace-viewer\install.ps1"
)
$errors = @()
foreach ($relative in $required) {
    if (-not (Test-Path -LiteralPath (Join-Path $root $relative))) { $errors += "Missing file: $relative" }
}
$textFiles = Get-ChildItem -LiteralPath $root -Recurse -File | Where-Object { $_.Extension -in @('.md', '.mdc', '.yaml', '.yml', '.json', '.ps1') }
foreach ($file in $textFiles) {
    $content = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8
    $tripleQuestionMark = "?" + "?" + "?"
    if ($content.Contains($tripleQuestionMark) -and $file.Name -ne 'validate.ps1') { $errors += "Found triple question mark: $($file.FullName)" }
    if ($content.Contains([char]0xfffd)) { $errors += "Found replacement character: $($file.FullName)" }
}

# 版本号以 VERSION 文件为唯一来源，不在脚本里写死；并校验各声明位置与之一致。
$version = (Get-Content -LiteralPath (Join-Path $root 'VERSION') -Raw -Encoding UTF8).Trim()
if ($version -notmatch '^\d+\.\d+\.\d+$') { $errors += "VERSION must use MAJOR.MINOR.PATCH format, actual: $version" }

$manifestPath = Join-Path $root 'java-spring\.cursor\skills\manifest.json'
if (Test-Path -LiteralPath $manifestPath -PathType Leaf) {
    $manifest = $null
    try {
        $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        $errors += "manifest.json is not valid JSON: $($_.Exception.Message)"
    }
    if ($null -ne $manifest) {
        $bundleVersion = [string]$manifest.bundleVersion
        $kernelVersion = [string]$manifest.kernelVersion
        if ($bundleVersion -ne $version) { $errors += "manifest bundleVersion ($bundleVersion) must equal VERSION ($version)" }
        $readmePath = Join-Path $root 'README.md'
        if (Test-Path -LiteralPath $readmePath -PathType Leaf) {
            $readme = Get-Content -LiteralPath $readmePath -Raw -Encoding UTF8
            if ($readme -notmatch [regex]::Escape("**$kernelVersion** | **$version**")) {
                $errors += "README version table must show kernel $kernelVersion and bundle $version"
            }
            if ($readme -notmatch [regex]::Escape("PASS: Xueguo Framework $version")) {
                $errors += "README self-check example must print PASS: Xueguo Framework $version"
            }
        }

        # Skill frontmatter 与 manifest 双向同步。
        $skillRoot = Join-Path $root 'java-spring\.cursor\skills'
        $manifestNames = @()
        foreach ($skill in @($manifest.skills)) {
            $name = [string]$skill.name
            $manifestNames += $name
            $skillFile = Join-Path $skillRoot (Join-Path $name "SKILL.md")
            if (-not (Test-Path -LiteralPath $skillFile -PathType Leaf)) { $errors += "Manifest skill is missing SKILL.md: $name"; continue }
            $content = Get-Content -LiteralPath $skillFile -Raw -Encoding UTF8
            $frontmatter = [regex]::Match($content, '(?s)\A---\s*\r?\n(.*?)\r?\n---')
            if (-not $frontmatter.Success) { $errors += "Skill frontmatter is missing: $name"; continue }
            $versionMatch = [regex]::Match($frontmatter.Groups[1].Value, '(?m)^version:\s*(.+?)\s*$')
            $nameMatch = [regex]::Match($frontmatter.Groups[1].Value, '(?m)^name:\s*(.+?)\s*$')
            if (-not $versionMatch.Success -or $versionMatch.Groups[1].Value.Trim() -ne [string]$skill.version) {
                $errors += "Skill $name frontmatter version does not match manifest ($([string]$skill.version))"
            }
            if (-not $nameMatch.Success -or $nameMatch.Groups[1].Value.Trim() -ne $name) {
                $errors += "Skill $name frontmatter name does not match directory"
            }
            if ([string]$skill.status -notin @("stable", "draft")) { $errors += "Skill $name has invalid status: $([string]$skill.status)" }
        }
        if (Test-Path -LiteralPath $skillRoot -PathType Container) {
            $diskSkills = @(Get-ChildItem -LiteralPath $skillRoot -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'SKILL.md') -PathType Leaf } | ForEach-Object { $_.Name })
            foreach ($diskName in $diskSkills) {
                if ($manifestNames -notcontains $diskName) { $errors += "Skill directory is missing from manifest.json: $diskName" }
            }
        }
    }
}

# 架构文档标题不写死版本；docs 下的版本标注必须与 VERSION 一致。
$archPath = Join-Path $root 'docs\framework-architecture.md'
if (Test-Path -LiteralPath $archPath -PathType Leaf) {
    $arch = Get-Content -LiteralPath $archPath -Raw -Encoding UTF8
    if ($arch -notmatch '(?m)^# Xueguo Agent Framework 架构\s*$') {
        $errors += "docs/framework-architecture.md title must be version-free: '# Xueguo Agent Framework 架构'"
    }
}
$docsDir = Join-Path $root 'docs'
if (Test-Path -LiteralPath $docsDir -PathType Container) {
    foreach ($doc in (Get-ChildItem -LiteralPath $docsDir -File -Filter '*.md')) {
        $docContent = Get-Content -LiteralPath $doc.FullName -Raw -Encoding UTF8
        foreach ($stamp in [regex]::Matches($docContent, '版本[：:]\s*(\d+\.\d+\.\d+)')) {
            if ($stamp.Groups[1].Value -ne $version) { $errors += "docs/$($doc.Name) version stamp ($($stamp.Groups[1].Value)) must equal VERSION ($version)" }
        }
    }
}

# Harness 适配清单必填字段与目录名一致。
$harnessDir = Join-Path $root 'harness'
if (Test-Path -LiteralPath $harnessDir -PathType Container) {
    foreach ($dir in (Get-ChildItem -LiteralPath $harnessDir -Directory)) {
        $manifestFile = Join-Path $dir.FullName 'harness.json'
        if (-not (Test-Path -LiteralPath $manifestFile -PathType Leaf)) { $errors += "Harness adapter is missing harness.json: $($dir.Name)"; continue }
        $adapter = $null
        try {
            $adapter = Get-Content -LiteralPath $manifestFile -Raw -Encoding UTF8 | ConvertFrom-Json
        } catch {
            $errors += "Harness manifest is not valid JSON: $($dir.Name)"
            continue
        }
        foreach ($field in @("name", "rules_path", "skills_path", "skill_root")) {
            if ([string]::IsNullOrWhiteSpace([string]$adapter.$field)) { $errors += "Harness $($dir.Name) is missing field: $field" }
        }
        if ([string]$adapter.name -ne $dir.Name) { $errors += "Harness manifest name '$([string]$adapter.name)' does not match directory '$($dir.Name)'" }
    }
}

$installContent = Get-Content -LiteralPath (Join-Path $root 'tools\install.ps1') -Raw -Encoding UTF8
if ($installContent -notmatch '(?m)^\s*rollover_threshold_tokens:\s*260000\s*$') { $errors += "Default rollover threshold must be 260000 tokens." }
if ($installContent -notmatch '(?m)^\s*prd_slice_max_tokens:\s*6000\s*$') { $errors += "Default PRD slice budget must be 6000 tokens." }
if ($errors.Count -gt 0) { $errors | ForEach-Object { Write-Error $_ }; exit 1 }
Write-Output "PASS: Xueguo Framework $version"
