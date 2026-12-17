param(
    [string]$Runner = "",
    [string]$FrameworkRoot = "",
    [string]$WorkDirectory = "",
    [switch]$KeepWork
)

# Acceptance smoke test for the hard-gates feature of the workflow runner.
# Every check builds a disposable Git repository under the work directory and
# drives the real runner against it. The script itself contains ASCII only so
# Windows PowerShell 5.1 can read it without a byte order mark.
# Exit code 0 means every check passed; 1 means at least one check failed.

$ErrorActionPreference = "Continue"

if ([string]::IsNullOrWhiteSpace($Runner)) { $Runner = Join-Path $PSScriptRoot "xueguo.ps1" }
if ([string]::IsNullOrWhiteSpace($FrameworkRoot)) { $FrameworkRoot = Split-Path -Parent $PSScriptRoot }
$Runner = [System.IO.Path]::GetFullPath($Runner)
$FrameworkRoot = [System.IO.Path]::GetFullPath($FrameworkRoot)
if ([string]::IsNullOrWhiteSpace($WorkDirectory)) { $WorkDirectory = Join-Path $env:TEMP ("xueguo-smoke-" + [Guid]::NewGuid().ToString("N")) }
$WorkDirectory = [System.IO.Path]::GetFullPath($WorkDirectory)

$script:results = @()
$script:calls = @{}
$utf8Bom = New-Object System.Text.UTF8Encoding($true)
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Check([string]$Name, [bool]$Ok, [string]$Detail) {
    $script:results += [PSCustomObject]@{ Name = $Name; Ok = $Ok; Detail = $Detail }
    $mark = "PASS"
    if (-not $Ok) { $mark = "FAIL" }
    Write-Output "$mark  $Name  $Detail"
}

function Run([string[]]$RunnerArguments) {
    $joined = $RunnerArguments -join " "
    $idMatch = [regex]::Match($joined, "TASK-(\d+)\.yaml")
    if (-not $idMatch.Success) { $idMatch = [regex]::Match($joined, "-TaskId (\d+)") }
    if ($idMatch.Success) {
        $key = $idMatch.Groups[1].Value
        if (-not $script:calls.ContainsKey($key)) { $script:calls[$key] = 0 }
        $script:calls[$key] = $script:calls[$key] + 1
    }
    $previous = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $out = @(& powershell -ExecutionPolicy Bypass -File $Runner @RunnerArguments 2>&1 | ForEach-Object { "$_" })
    $code = $LASTEXITCODE
    $ErrorActionPreference = $previous
    return [PSCustomObject]@{ Code = $code; Text = ($out -join "`n") }
}

function Invoke-SmokeGit([string]$Directory, [string[]]$GitArguments) {
    $previous = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $out = @(& git -C $Directory -c core.autocrlf=false -c core.quotepath=false @GitArguments 2>&1 | ForEach-Object { "$_" })
    $code = $LASTEXITCODE
    $ErrorActionPreference = $previous
    return [PSCustomObject]@{ Code = $code; Text = ($out -join "`n") }
}

function Get-TaskPath([string]$Project, [string]$Id) { return (Join-Path $Project ("tasks\TASK-" + $Id + ".yaml")) }

function Get-TaskField([string]$Path, [string]$Key) {
    $content = [System.IO.File]::ReadAllText($Path, $utf8Bom)
    $match = [regex]::Match($content, "(?m)^" + [regex]::Escape($Key) + ":[ \t]*(\S*)")
    if (-not $match.Success) { return "" }
    return $match.Groups[1].Value
}

function Set-TaskField([string]$Path, [string]$Key, [string]$Value) {
    $content = [System.IO.File]::ReadAllText($Path, $utf8Bom)
    $pattern = "(?m)^" + [regex]::Escape($Key) + ":[ \t]*.*$"
    if ([regex]::IsMatch($content, $pattern)) {
        $content = [regex]::Replace($content, $pattern, ($Key + ": " + $Value), 1)
    } else {
        $content = $content.TrimEnd() + "`r`n" + $Key + ": " + $Value + "`r`n"
    }
    [System.IO.File]::WriteAllText($Path, $content, $utf8Bom)
}

function Add-ScopePath([string]$Path, [string]$Pattern) {
    $content = [System.IO.File]::ReadAllText($Path, $utf8Bom)
    if ($content -match "(?m)^scope_paths: \[\]\s*$") {
        $content = [regex]::Replace($content, "(?m)^scope_paths: \[\]\s*$", "scope_paths:`r`n  - " + $Pattern, 1)
    } else {
        $content = [regex]::Replace($content, "(?m)^(scope_paths:[ \t]*\r?\n)", ('${1}' + "  - " + $Pattern + "`r`n"), 1)
    }
    [System.IO.File]::WriteAllText($Path, $content, $utf8Bom)
}

function New-Evidence([string]$Path, [string]$TaskId, [string]$Kind, [string]$Verdict, [string]$ProducedAt, [string]$Commit) {
    $text = "<!-- xueguo-evidence`ntask_id: $TaskId`nkind: $Kind`nverdict: $Verdict`nproduced_at: $ProducedAt`ncommit: $Commit`nproducer: smoke`n-->`n`n# Smoke Evidence`nbody`n"
    [System.IO.File]::WriteAllText($Path, $text, $utf8NoBom)
}

function New-ReviewReport([string]$Path, [string]$TaskId, [string]$ReviewerContext, [string]$Commit, [string]$Verdict, [string]$FindingsOpen, [string]$ReviewedFiles, [string]$ProducedAt) {
    $text = "<!-- xueguo-review`ntask_id: $TaskId`nreviewer_context: $ReviewerContext`nreviewed_commit: $Commit`nverdict: $Verdict`nfindings_open: $FindingsOpen`nproduced_at: $ProducedAt`nreviewed_files: $ReviewedFiles`n-->`n`n# Smoke Review Report`nbody`n"
    [System.IO.File]::WriteAllText($Path, $text, $utf8NoBom)
}

function New-Project([string]$Name) {
    $project = Join-Path $WorkDirectory $Name
    New-Item -ItemType Directory -Force -Path (Join-Path $project "src") | Out-Null
    [void](Invoke-SmokeGit $project @("init"))
    [void](Invoke-SmokeGit $project @("config", "user.email", "smoke@example.com"))
    [void](Invoke-SmokeGit $project @("config", "user.name", "smoke"))
    [void](Invoke-SmokeGit $project @("config", "commit.gpgsign", "false"))
    [System.IO.File]::WriteAllText((Join-Path $project "src\a.txt"), "a`n", $utf8NoBom)
    [void](Invoke-SmokeGit $project @("add", "."))
    [void](Invoke-SmokeGit $project @("commit", "-m", "init"))
    return $project
}

function Get-EvidenceFiles([string]$Project, [string]$Pattern) {
    $directory = Join-Path $Project "status\evidence"
    if (-not (Test-Path -LiteralPath $directory)) { return @() }
    return @(Get-ChildItem -LiteralPath $directory -Filter $Pattern | Sort-Object LastWriteTime)
}

function Test-EvidenceHeader([string]$Path, [string]$Kind, [string]$Verdict) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
    $lines = @(Get-Content -LiteralPath $Path -Encoding UTF8 -TotalCount 8)
    if ($lines.Count -lt 8) { return $false }
    return ($lines[0] -match "xueguo-evidence") -and ($lines[2] -eq ("kind: " + $Kind)) -and ($lines[3] -eq ("verdict: " + $Verdict))
}

function Get-Trace([string]$Project, [string]$Id) {
    $path = Join-Path $Project ("status\trace\TASK-" + $Id + ".jsonl")
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return @() }
    $records = @()
    foreach ($line in (Get-Content -LiteralPath $path -Encoding UTF8)) {
        if (-not [string]::IsNullOrWhiteSpace($line)) { $records += ($line | ConvertFrom-Json) }
    }
    return $records
}

function Set-VerifyRows([string]$Path, [string]$EvidenceReference, [string]$SkipId) {
    $pass = [string]([char]0x901A) + [string]([char]0x8FC7)
    $lines = @(Get-Content -LiteralPath $Path -Encoding UTF8)
    $output = @()
    foreach ($line in $lines) {
        $row = [regex]::Match($line, "^\|\s*(AC-\d+)\s*\|")
        if ($row.Success -and $row.Groups[1].Value -ne $SkipId) {
            $cells = @($line.Split('|') | ForEach-Object { $_.Trim() })
            if ($cells.Count -ge 6) {
                $cells[3] = $pass
                $cells[4] = $EvidenceReference
                $line = ($cells -join " | ").Trim()
            }
        }
        $output += $line
    }
    [System.IO.File]::WriteAllText($Path, (($output -join "`r`n") + "`r`n"), $utf8Bom)
}

function Set-VerifyContext([string]$Path, [string]$LabelRegex, [string]$Value) {
    $content = [System.IO.File]::ReadAllText($Path, $utf8Bom)
    $pattern = "(?m)^(\s*-\s*" + $LabelRegex + "\s*[\uFF1A:]\s*).*$"
    $content = [regex]::Replace($content, $pattern, ('${1}' + $Value), 1)
    [System.IO.File]::WriteAllText($Path, $content, $utf8Bom)
}

if (Test-Path -LiteralPath $WorkDirectory) { Remove-Item -LiteralPath $WorkDirectory -Recurse -Force -Confirm:$false }
New-Item -ItemType Directory -Force -Path $WorkDirectory | Out-Null
$cleanup = $true
if ($KeepWork) { $cleanup = $false }

try {
    # ---------- Project 1: L1 task, evidence validation, scope check ----------
    $project = New-Project "p1"
    $task = Get-TaskPath $project "1001"

    $r = Run @("-ProjectRoot", $project, "-Command", "new", "-TaskId", "2000", "-Title", "no owner", "-ChangeLevel", "L0")
    Check "AC-017" (($r.Code -ne 0) -and -not (Test-Path -LiteralPath (Get-TaskPath $project "2000"))) "new without owner is rejected and creates no task file"

    $r = Run @("-ProjectRoot", $project, "-Command", "new", "-TaskId", "1001", "-Title", "smoke L1", "-ChangeLevel", "L1", "-Owner", "smoke-owner", "-ScopePaths", "src/**")
    Check "setup" ($r.Code -eq 0) "create L1 task with owner and scope"
    # advance runs L0/L1 tasks all the way to IMPLEMENTING, so use route + check to stop at READY_TO_IMPLEMENT.
    $r = Run @("-ProjectRoot", $project, "-Command", "route", "-TaskFile", "tasks\TASK-1001.yaml")
    $r = Run @("-ProjectRoot", $project, "-Command", "check", "-TaskFile", "tasks\TASK-1001.yaml")
    Check "setup" (($r.Code -eq 0) -and ((Get-TaskField $task "status") -eq "READY_TO_IMPLEMENT")) "route and check stop the L1 task at READY_TO_IMPLEMENT"

    Set-TaskField $task "owner" "null"
    $r = Run @("-ProjectRoot", $project, "-Command", "start", "-TaskFile", "tasks\TASK-1001.yaml")
    Check "AC-016" (($r.Code -ne 0) -and ((Get-TaskField $task "status") -eq "READY_TO_IMPLEMENT")) "start is rejected while owner is empty"
    Set-TaskField $task "owner" "smoke-owner"
    $r = Run @("-ProjectRoot", $project, "-Command", "start", "-TaskFile", "tasks\TASK-1001.yaml")
    Check "setup" (($r.Code -eq 0) -and ((Get-TaskField $task "status") -eq "IMPLEMENTING")) "start records implementing_at and enters IMPLEMENTING"

    $head = (Invoke-SmokeGit $project @("rev-parse", "HEAD")).Text.Trim()
    $implementingAt = Get-TaskField $task "implementing_at"
    Check "setup" (-not [string]::IsNullOrWhiteSpace($implementingAt)) "implementing_at is written by start"

    $empty = Join-Path $project "status\TASK-1001-empty.txt"
    [System.IO.File]::WriteAllText($empty, "", $utf8NoBom)
    $r = Run @("-ProjectRoot", $project, "-Command", "verify", "-TaskFile", "tasks\TASK-1001.yaml", "-Evidence", "status\TASK-1001-empty.txt")
    Check "AC-001" (($r.Code -ne 0) -and ((Get-TaskField $task "status") -eq "IMPLEMENTING")) "zero-byte evidence is rejected, status unchanged"
    Check "SM-001" ($r.Code -ne 0) "the 2026-12-11 zero-byte repro no longer reaches VERIFIED"

    $plain = Join-Path $project "status\TASK-1001-plain.txt"
    [System.IO.File]::WriteAllText($plain, "plain text without header`n", $utf8NoBom)
    $r = Run @("-ProjectRoot", $project, "-Command", "verify", "-TaskFile", "tasks\TASK-1001.yaml", "-Evidence", "status\TASK-1001-plain.txt")
    Check "AC-002" (($r.Code -ne 0) -and ((Get-TaskField $task "status") -eq "IMPLEMENTING")) "evidence without header is rejected"

    $now = [DateTime]::UtcNow.ToString("o")
    New-Evidence (Join-Path $project "status\TASK-1001-fail.md") "TASK-1001" "api-probe" "FAIL" $now $head
    $r = Run @("-ProjectRoot", $project, "-Command", "verify", "-TaskFile", "tasks\TASK-1001.yaml", "-Evidence", "status\TASK-1001-fail.md")
    Check "AC-003" (($r.Code -ne 0) -and ((Get-TaskField $task "status") -eq "IMPLEMENTING")) "evidence with FAIL verdict is rejected"

    New-Evidence (Join-Path $project "status\TASK-1001-other.md") "TASK-9999" "api-probe" "PASS" $now $head
    $r = Run @("-ProjectRoot", $project, "-Command", "verify", "-TaskFile", "tasks\TASK-1001.yaml", "-Evidence", "status\TASK-1001-other.md")
    Check "AC-004" (($r.Code -ne 0) -and ((Get-TaskField $task "status") -eq "IMPLEMENTING")) "evidence of another task is rejected"

    $earlier = ([DateTimeOffset]::Parse($implementingAt)).AddMinutes(-1).ToString("o")
    New-Evidence (Join-Path $project "status\TASK-1001-early.md") "TASK-1001" "api-probe" "PASS" $earlier $head
    $r = Run @("-ProjectRoot", $project, "-Command", "verify", "-TaskFile", "tasks\TASK-1001.yaml", "-Evidence", "status\TASK-1001-early.md")
    Check "AC-005" (($r.Code -ne 0) -and ((Get-TaskField $task "status") -eq "IMPLEMENTING")) "evidence taken before implementing_at is rejected"

    $valid = Join-Path $project "status\TASK-1001-valid.md"
    New-Evidence $valid "TASK-1001" "api-probe" "PASS" ([DateTime]::UtcNow.ToString("o")) $head
    $r = Run @("-ProjectRoot", $project, "-Command", "verify", "-TaskFile", "tasks\TASK-1001.yaml", "-Evidence", "status\TASK-1001-valid.md")
    Check "AC-007" (($r.Code -eq 0) -and ((Get-TaskField $task "status") -eq "VERIFIED")) "valid tool evidence advances the task to VERIFIED"

    [void](Invoke-SmokeGit $project @("commit", "--allow-empty", "-m", "after evidence"))
    $r = Run @("-ProjectRoot", $project, "-Command", "test-cases", "-TaskFile", "tasks\TASK-1001.yaml", "-Auto")
    Check "setup" (($r.Code -eq 0) -and ((Get-TaskField $task "status") -eq "TEST_EXECUTING")) "test-cases moves the task to TEST_EXECUTING"
    $r = Run @("-ProjectRoot", $project, "-Command", "verify", "-TaskFile", "tasks\TASK-1001.yaml", "-Evidence", "status\TASK-1001-valid.md")
    Check "AC-006" (($r.Code -ne 0) -and ((Get-TaskField $task "status") -eq "TEST_EXECUTING")) "evidence followed by a new commit is rejected"

    New-Item -ItemType Directory -Force -Path (Join-Path $project "other") | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $project "other\b.txt"), "b`n", $utf8NoBom)
    $r = Run @("-ProjectRoot", $project, "-Command", "scope-check", "-TaskFile", "tasks\TASK-1001.yaml")
    Check "scope-check" $r.Code -ne 0 "scope-check reports the out-of-scope file with a non-zero exit code"
    New-Evidence (Join-Path $project "status\TASK-1001-valid2.md") "TASK-1001" "api-probe" "PASS" ([DateTime]::UtcNow.ToString("o")) ((Invoke-SmokeGit $project @("rev-parse", "HEAD")).Text.Trim())
    $r = Run @("-ProjectRoot", $project, "-Command", "verify", "-TaskFile", "tasks\TASK-1001.yaml", "-Evidence", "status\TASK-1001-valid2.md")
    $blockedTrace = @(Get-Trace $project "1001")[-1]
    Check "AC-011" (($r.Code -ne 0) -and ((Get-TaskField $task "status") -eq "BLOCKED") -and ($r.Text -match "other/b\.txt")) "out-of-scope change blocks the task and lists the file"
    Remove-Item -LiteralPath (Join-Path $project "other") -Recurse -Force -Confirm:$false
    $r = Run @("-ProjectRoot", $project, "-Command", "route", "-TaskFile", "tasks\TASK-1001.yaml")
    $r = Run @("-ProjectRoot", $project, "-Command", "advance", "-TaskFile", "tasks\TASK-1001.yaml")
    Check "setup" ((Get-TaskField $task "status") -eq "IMPLEMENTING") "task returns to IMPLEMENTING after re-route"

    New-Item -ItemType Directory -Force -Path (Join-Path $project "sql") | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $project "sql\x.sql"), "select 1;`n", $utf8NoBom)
    Add-ScopePath $task "sql/**"
    New-Evidence (Join-Path $project "status\TASK-1001-valid3.md") "TASK-1001" "api-probe" "PASS" ([DateTime]::UtcNow.ToString("o")) ((Invoke-SmokeGit $project @("rev-parse", "HEAD")).Text.Trim())
    $r = Run @("-ProjectRoot", $project, "-Command", "verify", "-TaskFile", "tasks\TASK-1001.yaml", "-Evidence", "status\TASK-1001-valid3.md")
    $upgradeTrace = @(Get-Trace $project "1001")[-1]
    $upgradeReason = ""
    if ($null -ne $upgradeTrace) { $upgradeReason = [string]$upgradeTrace.reason }
    Check "AC-012" (($r.Code -ne 0) -and ((Get-TaskField $task "status") -eq "BLOCKED") -and ($upgradeReason -match "L0/L1")) "L1 task touching SQL is blocked and asked to upgrade"
    Remove-Item -LiteralPath (Join-Path $project "sql") -Recurse -Force -Confirm:$false
    $r = Run @("-ProjectRoot", $project, "-Command", "route", "-TaskFile", "tasks\TASK-1001.yaml")
    $r = Run @("-ProjectRoot", $project, "-Command", "scope-check", "-TaskFile", "tasks\TASK-1001.yaml")
    Check "scope-check" ($r.Code -eq 0) "scope-check passes once the changes are back inside the declared scope"

    New-Item -ItemType Directory -Force -Path (Join-Path $project ".workbuddy\memory") | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $project ".workbuddy\memory\notes.md"), "host memory`n", $utf8NoBom)
    $r = Run @("-ProjectRoot", $project, "-Command", "scope-check", "-TaskFile", "tasks\TASK-1001.yaml")
    Check "scope-exempt" ($r.Code -eq 0) "host session memory under .workbuddy is not counted as a change"
    Remove-Item -LiteralPath (Join-Path $project ".workbuddy") -Recurse -Force -Confirm:$false

    $r = Run @("-ProjectRoot", $project, "-Command", "trace", "-TaskFile", "tasks\TASK-1001.yaml")
    $records = @(Get-Trace $project "1001")
    $failed = @($records | Where-Object { $_.verdict -eq "FAIL" })
    $rejected = @($failed | Where-Object { -not [string]::IsNullOrWhiteSpace($_.reason) -and $_.status_before -eq $_.status_after })
    $expectedCalls = $script:calls["1001"]
    Check "AC-010" (($r.Code -eq 0) -and ($r.Text -match "verify") -and ($failed.Count -ge 6) -and ($rejected.Count -ge 5) -and ($records.Count -eq $expectedCalls)) ("trace replays {0} calls in order, {1} rejected with a reason (expected {2} calls)" -f $records.Count, $rejected.Count, $expectedCalls)
    Check "SM-002" (($r.Code -eq 0) -and ($records.Count -eq $expectedCalls)) "one command replays the whole call chain of the task"

    $orphan = Join-Path $project "tasks\TASK-7777.yaml"
    [System.IO.File]::WriteAllText($orphan, "task_id: TASK-7777`nstatus: DRAFT`n", $utf8Bom)
    $r = Run @("-ProjectRoot", $project, "-Command", "trace", "-TaskFile", "tasks\TASK-7777.yaml")
    Check "trace-empty" (($r.Code -eq 0) -and (-not [string]::IsNullOrWhiteSpace($r.Text))) "trace on a task without records exits with code 0"

    # ---------- Project 2: Maven evidence ----------
    $mavenProject = New-Project "p2"
    $mavenHome = Join-Path $WorkDirectory "mvn-ok"
    New-Item -ItemType Directory -Force -Path $mavenHome | Out-Null
    $pom = '<?xml version="1.0" encoding="UTF-8"?>' + "`n" +
        '<project xmlns="http://maven.apache.org/POM/4.0.0"><modelVersion>4.0.0</modelVersion>' +
        '<groupId>smoke</groupId><artifactId>smoke</artifactId><version>1</version></project>'
    [System.IO.File]::WriteAllText((Join-Path $mavenHome "pom.xml"), $pom, $utf8NoBom)
    $mavenBad = Join-Path $WorkDirectory "mvn-bad"
    New-Item -ItemType Directory -Force -Path $mavenBad | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $mavenBad "pom.xml"), "<project><broken>", $utf8NoBom)

    [void](Run @("-ProjectRoot", $mavenProject, "-Command", "new", "-TaskId", "1002", "-Title", "maven", "-ChangeLevel", "L0", "-Owner", "smoke-owner", "-ScopePaths", "src/**"))
    [void](Run @("-ProjectRoot", $mavenProject, "-Command", "advance", "-TaskFile", "tasks\TASK-1002.yaml"))
    $mavenTask = Get-TaskPath $mavenProject "1002"
    $r = Run @("-ProjectRoot", $mavenProject, "-Command", "verify", "-TaskFile", "tasks\TASK-1002.yaml", "-RepositoryPath", $mavenHome, "-MavenArgs", "validate")
    $mavenEvidence = @(Get-EvidenceFiles $mavenProject "TASK-1002-maven-*.md")[-1]
    $mavenEvidenceOk = $false
    if ($null -ne $mavenEvidence) {
        $mavenEvidenceOk = (Test-EvidenceHeader $mavenEvidence.FullName "maven" "PASS") -and ((Get-Content -LiteralPath $mavenEvidence.FullName -Raw) -match "Exit code: 0")
    }
    Check "AC-008" (($r.Code -eq 0) -and ((Get-TaskField $mavenTask "status") -eq "VERIFIED") -and $mavenEvidenceOk) "Maven mode writes headered evidence with exit code and log tail"

    [void](Run @("-ProjectRoot", $mavenProject, "-Command", "test-cases", "-TaskFile", "tasks\TASK-1002.yaml", "-Auto"))
    $r = Run @("-ProjectRoot", $mavenProject, "-Command", "verify", "-TaskFile", "tasks\TASK-1002.yaml", "-RepositoryPath", $mavenBad, "-MavenArgs", "validate")
    $mavenFailEvidence = @(Get-EvidenceFiles $mavenProject "TASK-1002-maven-*.md")[-1]
    $mavenFailOk = $false
    if ($null -ne $mavenFailEvidence) { $mavenFailOk = Test-EvidenceHeader $mavenFailEvidence.FullName "maven" "FAIL" }
    Check "maven-fail" (($r.Code -ne 0) -and ((Get-TaskField $mavenTask "status") -eq "TEST_EXECUTING") -and $mavenFailOk) "failed Maven run keeps FAIL evidence and does not verify"

    # ---------- Project 3: verification script evidence ----------
    $scriptProject = New-Project "p3"
    New-Item -ItemType Directory -Force -Path (Join-Path $scriptProject "tools") | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $scriptProject "tools\ok.ps1"), "Write-Output 'smoke ok'`nexit 0`n", $utf8NoBom)
    [System.IO.File]::WriteAllText((Join-Path $scriptProject "tools\fail.ps1"), "Write-Output 'smoke failed'`nexit 3`n", $utf8NoBom)
    [void](Run @("-ProjectRoot", $scriptProject, "-Command", "new", "-TaskId", "1003", "-Title", "script", "-ChangeLevel", "L0", "-Owner", "smoke-owner", "-ScopePaths", "**"))
    [void](Run @("-ProjectRoot", $scriptProject, "-Command", "advance", "-TaskFile", "tasks\TASK-1003.yaml"))
    $scriptTask = Get-TaskPath $scriptProject "1003"
    $r = Run @("-ProjectRoot", $scriptProject, "-Command", "verify", "-TaskFile", "tasks\TASK-1003.yaml", "-ScriptPath", "tools\ok.ps1")
    $scriptEvidence = @(Get-EvidenceFiles $scriptProject "TASK-1003-script-*.md")[-1]
    $scriptEvidenceOk = $false
    if ($null -ne $scriptEvidence) { $scriptEvidenceOk = (Test-EvidenceHeader $scriptEvidence.FullName "script" "PASS") -and ((Get-Content -LiteralPath $scriptEvidence.FullName -Raw) -match "smoke ok") }
    Check "AC-019" (($r.Code -eq 0) -and ((Get-TaskField $scriptTask "status") -eq "VERIFIED") -and $scriptEvidenceOk) "verification script mode writes headered evidence with the script output"
    [void](Run @("-ProjectRoot", $scriptProject, "-Command", "test-cases", "-TaskFile", "tasks\TASK-1003.yaml", "-Auto"))
    $r = Run @("-ProjectRoot", $scriptProject, "-Command", "verify", "-TaskFile", "tasks\TASK-1003.yaml", "-ScriptPath", "tools\fail.ps1")
    $scriptFailEvidence = @(Get-EvidenceFiles $scriptProject "TASK-1003-script-*.md")[-1]
    $scriptFailOk = $false
    if ($null -ne $scriptFailEvidence) { $scriptFailOk = Test-EvidenceHeader $scriptFailEvidence.FullName "script" "FAIL" }
    Check "script-fail" (($r.Code -ne 0) -and ((Get-TaskField $scriptTask "status") -eq "TEST_EXECUTING") -and $scriptFailOk) "failing verification script keeps FAIL evidence and does not verify"

    # ---------- Project 4: L2 acceptance record and bloom gate ----------
    $l2Project = New-Project "p4"
    $featureSource = Join-Path $FrameworkRoot "java-spring\docs\features\hard-gates"
    $featureTarget = Join-Path $l2Project "docs\features\demo"
    New-Item -ItemType Directory -Force -Path $featureTarget | Out-Null
    Get-ChildItem -LiteralPath $featureSource -File | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $featureTarget }
    Copy-Item -LiteralPath (Join-Path $FrameworkRoot "java-spring\docs\constitution.md") -Destination (Join-Path $l2Project "docs\constitution.md")
    # 合成初始验收记录与布隆夹具：不依赖源目录 verify.md / test-cases.md 的实时内容（源文件会随实现进度回填）。
    $pending = -join @([char]0x672A, [char]0x6267, [char]0x884C)
    $pendingValue = -join @([char]0x5F85, [char]0x5B9E, [char]0x73B0, [char]0x540E, [char]0x767B, [char]0x8BB0)
    $implLabel = -join @([char]0x5B9E, [char]0x73B0, [char]0x4E0A, [char]0x4E0B, [char]0x6587)
    $verLabel = -join @([char]0x9A8C, [char]0x8BC1, [char]0x4E0A, [char]0x4E0B, [char]0x6587)
    $fullColon = [string][char]0xFF1A
    $verifyPath = Join-Path $featureTarget "verify.md"
    $fixtureVerify = @("# Verify: demo", "", "## Acceptance Criteria mapping", "")
    $specText = [System.IO.File]::ReadAllText((Join-Path $featureTarget "spec.md"), $utf8Bom)
    $ids = @([regex]::Matches($specText, "\b(?:AC|SM)-\d+\b") | ForEach-Object { $_.Value } | Sort-Object -Unique)
    foreach ($id in $ids) { $fixtureVerify += ("| {0} | probe | $pending | $pendingValue | none |" -f $id) }
    $fixtureVerify += @("", "## Constitution", "", "| principle | result |", "|---|---|", "| p | ok |", "",
        "## routing", "", "- $implLabel$fullColon$pendingValue", "- $verLabel$fullColon$pendingValue", "")
    [System.IO.File]::WriteAllText($verifyPath, (($fixtureVerify -join "`r`n") + "`r`n"), $utf8Bom)
    $demoTestCase = Join-Path $featureTarget "test-cases.md"
    if (Test-Path -LiteralPath $demoTestCase) { Remove-Item -LiteralPath $demoTestCase -Force -Confirm:$false }

    [void](Run @("-ProjectRoot", $l2Project, "-Command", "new", "-TaskId", "2001", "-Title", "L2 acceptance", "-ChangeLevel", "L2", "-Owner", "smoke-owner", "-ScopePaths", "docs/**"))
    $r = Run @("-ProjectRoot", $l2Project, "-Command", "advance", "-TaskFile", "tasks\TASK-2001.yaml", "-FeatureRoot", "docs\features\demo", "-ContextId", "session-implementer")
    $l2Task = Get-TaskPath $l2Project "2001"
    Check "setup" (($r.Code -eq 0) -and ((Get-TaskField $l2Task "status") -eq "IMPLEMENTING")) "L2 advance reaches IMPLEMENTING through spec-ready, check and start with a context id"
    Check "context-recorded" ((Get-TaskField $l2Task "implementer_context") -eq "session-implementer") "start records implementer_context on the task card"
    [System.IO.File]::WriteAllText((Join-Path $l2Project "docs\demo-note.txt"), "smoke change`n", $utf8NoBom)
    $checkEvidence = @(Get-EvidenceFiles $l2Project "TASK-2001-feature-check-*.md")[-1]
    $checkOk = $false
    if ($null -ne $checkEvidence) { $checkOk = Test-EvidenceHeader $checkEvidence.FullName "feature-check" "PASS" }
    Check "AC-009" $checkOk "check stores the feature gate result as headered evidence"
    $r = Run @("-ProjectRoot", $l2Project, "-Command", "check", "-TaskFile", "tasks\TASK-2001.yaml", "-FeatureRoot", "docs\features\demo")
    Check "check-idempotent" (($r.Code -eq 0) -and ((Get-TaskField $l2Task "status") -eq "IMPLEMENTING")) "re-running check on an IMPLEMENTING task keeps the status"

    $l2Head = (Invoke-SmokeGit $l2Project @("rev-parse", "HEAD")).Text.Trim()
    New-Evidence (Join-Path $l2Project "status\TASK-2001-probe.md") "TASK-2001" "api-probe" "PASS" ([DateTime]::UtcNow.ToString("o")) $l2Head
    $verifyPath = Join-Path $featureTarget "verify.md"
    $r = Run @("-ProjectRoot", $l2Project, "-Command", "verify", "-TaskFile", "tasks\TASK-2001.yaml", "-Evidence", "status\TASK-2001-probe.md")
    Check "AC-013a" (($r.Code -ne 0) -and ((Get-TaskField $l2Task "status") -eq "IMPLEMENTING") -and ($r.Text -match "AC-001")) "unexecuted acceptance rows are rejected and listed"

    $reference = "status/evidence/" + $checkEvidence.Name
    Set-VerifyRows $verifyPath $reference "AC-003"
    $r = Run @("-ProjectRoot", $l2Project, "-Command", "verify", "-TaskFile", "tasks\TASK-2001.yaml", "-Evidence", "status\TASK-2001-probe.md")
    Check "AC-013b" (($r.Code -ne 0) -and ($r.Text -match "AC-003") -and ($r.Text -notmatch "AC-001 ")) "a single unexecuted acceptance row is rejected by its id"

    Set-VerifyRows $verifyPath $reference "none"
    $implementerLabel = "\u5B9E\u73B0\u4E0A\u4E0B\u6587"
    $verifierLabel = "\u9A8C\u8BC1\u4E0A\u4E0B\u6587"
    $r = Run @("-ProjectRoot", $l2Project, "-Command", "verify", "-TaskFile", "tasks\TASK-2001.yaml", "-Evidence", "status\TASK-2001-probe.md")
    Check "AC-014a" (($r.Code -ne 0) -and ((Get-TaskField $l2Task "status") -eq "IMPLEMENTING") -and ($r.Text -notmatch "AC-\d+ ")) "missing verifier context is rejected"

    Set-VerifyContext $verifyPath $implementerLabel "session-implementer"
    Set-VerifyContext $verifyPath $verifierLabel "session-implementer"
    $r = Run @("-ProjectRoot", $l2Project, "-Command", "verify", "-TaskFile", "tasks\TASK-2001.yaml", "-Evidence", "status\TASK-2001-probe.md")
    Check "AC-014b" (($r.Code -ne 0) -and ((Get-TaskField $l2Task "status") -eq "IMPLEMENTING")) "identical implementer and verifier contexts are rejected"

    Set-VerifyContext $verifyPath $verifierLabel "session-verifier"
    $r = Run @("-ProjectRoot", $l2Project, "-Command", "verify", "-TaskFile", "tasks\TASK-2001.yaml", "-Evidence", "status\TASK-2001-probe.md")
    Check "review-required" (($r.Code -ne 0) -and ((Get-TaskField $l2Task "status") -eq "IMPLEMENTING") -and ($r.Text -match "review")) "L2 verify is rejected before an independent review is recorded"

    $reviewInput = Join-Path $l2Project "status\TASK-2001-review-input.md"
    $nowReview = [DateTime]::UtcNow.ToString("o")
    $l2Head = (Invoke-SmokeGit $l2Project @("rev-parse", "HEAD")).Text.Trim()
    New-ReviewReport $reviewInput "TASK-2001" "session-implementer" $l2Head "PASS" "0" "docs/constitution.md, docs/demo-note.txt" $nowReview
    $r = Run @("-ProjectRoot", $l2Project, "-Command", "review", "-TaskFile", "tasks\TASK-2001.yaml", "-ReviewerContext", "session-implementer", "-ReviewFile", "status\TASK-2001-review-input.md")
    Check "review-same-context" (($r.Code -ne 0) -and ((Get-TaskField $l2Task "status") -eq "IMPLEMENTING") -and ((Get-TaskField $l2Task "review_ref") -eq "")) "review with the implementer context is rejected"

    New-ReviewReport $reviewInput "TASK-2001" "session-verifier" $l2Head "PASS" "0" "" $nowReview
    $r = Run @("-ProjectRoot", $l2Project, "-Command", "review", "-TaskFile", "tasks\TASK-2001.yaml", "-ReviewerContext", "session-verifier", "-ReviewFile", "status\TASK-2001-review-input.md")
    Check "review-coverage" (($r.Code -ne 0) -and ($r.Text -match "demo-note\.txt")) "review report that omits changed files is rejected"

    New-ReviewReport $reviewInput "TASK-2001" "session-verifier" $l2Head "PASS" "2" "docs/constitution.md, docs/demo-note.txt" $nowReview
    $r = Run @("-ProjectRoot", $l2Project, "-Command", "review", "-TaskFile", "tasks\TASK-2001.yaml", "-ReviewerContext", "session-verifier", "-ReviewFile", "status\TASK-2001-review-input.md")
    Check "review-open-findings" (($r.Code -ne 0) -and ($r.Text -match "findings_open")) "review with open findings is rejected"

    New-ReviewReport $reviewInput "TASK-2001" "session-verifier" $l2Head "PASS" "0" "docs/constitution.md, docs/demo-note.txt" $nowReview
    $r = Run @("-ProjectRoot", $l2Project, "-Command", "review", "-TaskFile", "tasks\TASK-2001.yaml", "-ReviewerContext", "session-verifier", "-ReviewFile", "status\TASK-2001-review-input.md")
    $reviewRecord = Join-Path $l2Project "status\reviews\TASK-2001-review.md"
    Check "review-pass" (($r.Code -eq 0) -and ((Get-TaskField $l2Task "status") -eq "IMPLEMENTING") -and ((Get-TaskField $l2Task "reviewer_context") -eq "session-verifier") -and (Test-Path -LiteralPath $reviewRecord) -and ((Get-Content -LiteralPath $reviewRecord -Raw -Encoding UTF8) -match "producer: xueguo\.ps1 \(review\)")) "review validates the report, writes status/reviews and anchors the reviewer context"

    Set-VerifyContext $verifyPath $verifierLabel "someone-else"
    $r = Run @("-ProjectRoot", $l2Project, "-Command", "verify", "-TaskFile", "tasks\TASK-2001.yaml", "-Evidence", "status\TASK-2001-probe.md")
    $anchorReason = ""
    $anchorRecord = @(Get-Trace $l2Project "2001")[-1]
    if ($null -ne $anchorRecord) { $anchorReason = [string]$anchorRecord.reason }
    Check "review-anchor" (($r.Code -ne 0) -and ((Get-TaskField $l2Task "status") -eq "IMPLEMENTING") -and ($anchorReason -match "session-verifier")) "verify rejects a verify.md verifier context that differs from the recorded reviewer context"
    Set-VerifyContext $verifyPath $verifierLabel "session-verifier"

    [System.IO.File]::WriteAllText((Join-Path $l2Project "docs\after-review.txt"), "late change`n", $utf8NoBom)
    $r = Run @("-ProjectRoot", $l2Project, "-Command", "verify", "-TaskFile", "tasks\TASK-2001.yaml", "-Evidence", "status\TASK-2001-probe.md")
    Check "review-stale-coverage" (($r.Code -ne 0) -and ((Get-TaskField $l2Task "status") -eq "IMPLEMENTING") -and ($r.Text -match "after-review\.txt")) "a file added after review invalidates the review coverage"
    Remove-Item -LiteralPath (Join-Path $l2Project "docs\after-review.txt") -Force -Confirm:$false

    $r = Run @("-ProjectRoot", $l2Project, "-Command", "verify", "-TaskFile", "tasks\TASK-2001.yaml", "-Evidence", "status\TASK-2001-probe.md")
    Check "acceptance-pass" (($r.Code -eq 0) -and ((Get-TaskField $l2Task "status") -eq "VERIFIED")) "complete acceptance record and valid review verify the L2 task"

    $r = Run @("-ProjectRoot", $l2Project, "-Command", "finish", "-TaskFile", "tasks\TASK-2001.yaml")
    Check "AC-015a" (($r.Code -ne 0) -and ((Get-TaskField $l2Task "status") -eq "VERIFIED")) "finish is rejected without the bloom test-case file"
    $testCasePath = Join-Path $featureTarget "test-cases.md"
    [System.IO.File]::WriteAllText($testCasePath, "# Bloom Test Cases`n`n| case | note |`n|---|---|`n| TC-1 | x |`n", $utf8NoBom)
    $r = Run @("-ProjectRoot", $l2Project, "-Command", "finish", "-TaskFile", "tasks\TASK-2001.yaml")
    Check "AC-015b" (($r.Code -ne 0) -and ((Get-TaskField $l2Task "status") -eq "VERIFIED")) "finish is rejected when the test-case file has no execution result"
    $resultHeading = [string]([char]0x6267) + [string]([char]0x884C) + [string]([char]0x7ED3) + [string]([char]0x679C)
    [System.IO.File]::AppendAllText($testCasePath, ("## " + $resultHeading + "`n`n| case | result |`n|---|---|`n| TC-1 | pass |`n"), $utf8NoBom)
    $r = Run @("-ProjectRoot", $l2Project, "-Command", "finish", "-TaskFile", "tasks\TASK-2001.yaml")
    Check "AC-015c" (($r.Code -eq 0) -and ((Get-TaskField $l2Task "status") -eq "FINISHED")) "finish succeeds once the bloom execution result is recorded"

    # ---------- Project 5: operations loop ----------
    $opsProject = New-Project "p5"
    New-Item -ItemType Directory -Force -Path (Join-Path $opsProject "tools") | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $opsProject "tools\ok.ps1"), "Write-Output 'ops smoke ok'`nexit 0`n", $utf8NoBom)
    [void](Run @("-ProjectRoot", $opsProject, "-Command", "new", "-TaskId", "5001", "-Title", "ops base", "-ChangeLevel", "L0", "-Owner", "smoke-owner", "-ScopePaths", "**"))
    [void](Run @("-ProjectRoot", $opsProject, "-Command", "advance", "-TaskFile", "tasks\TASK-5001.yaml"))
    $opsTask = Get-TaskPath $opsProject "5001"
    $r = Run @("-ProjectRoot", $opsProject, "-Command", "ops", "-TaskFile", "tasks\TASK-5001.yaml", "-Summary", "not finished yet")
    Check "ops-requires-finished" (($r.Code -ne 0) -and ((Get-TaskField $opsTask "status") -eq "IMPLEMENTING")) "ops on a non-FINISHED task is rejected"
    [void](Run @("-ProjectRoot", $opsProject, "-Command", "verify", "-TaskFile", "tasks\TASK-5001.yaml", "-ScriptPath", "tools\ok.ps1"))
    [void](Run @("-ProjectRoot", $opsProject, "-Command", "finish", "-TaskFile", "tasks\TASK-5001.yaml"))
    Check "setup" ((Get-TaskField $opsTask "status") -eq "FINISHED") "L0 task reaches FINISHED for ops checks"
    $r = Run @("-ProjectRoot", $opsProject, "-Command", "ops", "-TaskFile", "tasks\TASK-5001.yaml")
    Check "ops-requires-summary" (($r.Code -ne 0) -and (-not (Test-Path -LiteralPath (Join-Path $opsProject "status\ops\TASK-5001-ops.md")))) "ops without summary is rejected and writes no signal file"
    $r = Run @("-ProjectRoot", $opsProject, "-Command", "ops", "-TaskFile", "tasks\TASK-5001.yaml", "-Summary", "online alert", "-Severity", "P1", "-Source", "monitoring", "-FollowupTaskId", "5002", "-Owner", "smoke-owner")
    $opsFile = Join-Path $opsProject "status\ops\TASK-5001-ops.md"
    $followTask = Get-TaskPath $opsProject "5002"
    $opsText = ""
    if (Test-Path -LiteralPath $opsFile) { $opsText = Get-Content -LiteralPath $opsFile -Raw -Encoding UTF8 }
    Check "ops-followup" (($r.Code -eq 0) -and ($opsText -match "## OPS-5001-01") -and ($opsText -match "followup_task: TASK-5002") -and ((Get-TaskField $followTask "status") -eq "DRAFT") -and ((Get-TaskField $followTask "origin_task") -eq "TASK-5001") -and ((Get-TaskField $followTask "origin_ops_signal") -eq "OPS-5001-01") -and ((Get-TaskField $opsTask "last_ops_signal") -eq "OPS-5001-01") -and ((Get-TaskField $opsTask "status") -eq "FINISHED")) "ops appends a signal, creates a DRAFT follow-up with origin fields, and keeps the source FINISHED"
    [void](Run @("-ProjectRoot", $opsProject, "-Command", "advance", "-TaskFile", "tasks\TASK-5002.yaml"))
    $r = Run @("-ProjectRoot", $opsProject, "-Command", "advance", "-TaskFile", "tasks\TASK-5002.yaml", "-ScriptPath", "tools\ok.ps1")
    $opsReport = Join-Path $opsProject "status\TASK-5002-finish.md"
    $opsReportText = ""
    if (Test-Path -LiteralPath $opsReport) { $opsReportText = Get-Content -LiteralPath $opsReport -Raw -Encoding UTF8 }
    Check "ops-loop-closes" (($r.Code -eq 0) -and ((Get-TaskField $followTask "status") -eq "FINISHED") -and ($opsReportText -match "Origin task: TASK-5001") -and ($opsReportText -match "Origin ops signal: OPS-5001-01")) "follow-up finish report links back to the origin task and ops signal"
    $r = Run @("-ProjectRoot", $opsProject, "-Command", "ops", "-TaskFile", "tasks\TASK-5001.yaml", "-Summary", "second signal")
    $opsText = ""
    if (Test-Path -LiteralPath $opsFile) { $opsText = Get-Content -LiteralPath $opsFile -Raw -Encoding UTF8 }
    Check "ops-seq" (($r.Code -eq 0) -and ($opsText -match "## OPS-5001-02") -and ($opsText -match "disposition: recorded")) "a second ops signal increments the signal id and stays recorded"

    # ---------- Project 6: PRD slice gate ----------
    $sliceProject = Join-Path $WorkDirectory "p6"
    $sliceFeature = Join-Path $sliceProject "docs\features\slicedemo"
    New-Item -ItemType Directory -Force -Path $sliceFeature | Out-Null
    $loginLines = 1..30 | ForEach-Object { "The login API must respond within 30 seconds under load and reject the sixth retry per account per hour." }
    $reportLines = 1..30 | ForEach-Object { "The report export must finish within 120 seconds for 10000 rows and keep row counts accurate." }
    $prdLines = @("# Demo PRD", "", "## Login", "") + $loginLines + @("", "## Report", "") + $reportLines + @("")
    [System.IO.File]::WriteAllText((Join-Path $sliceFeature "prd-v1.0.md"), (($prdLines -join "`r`n") + "`r`n"), $utf8Bom)
    $sliceScript = Join-Path $FrameworkRoot "java-spring\.cursor\skills\scripts\prd-slice.ps1"
    $previous = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $sliceOut = @(& powershell -ExecutionPolicy Bypass -File $sliceScript -FeatureRoot $sliceFeature -MaxTokens 40 2>&1 | ForEach-Object { "$_" })
    $sliceGuardCode = $LASTEXITCODE
    $ErrorActionPreference = $previous
    Check "slice-min-budget-guard" ($sliceGuardCode -ne 0) "a slice budget below 500 tokens is rejected"
    $previous = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $sliceOut = @(& powershell -ExecutionPolicy Bypass -File $sliceScript -FeatureRoot $sliceFeature -MaxTokens 500 2>&1 | ForEach-Object { "$_" })
    $sliceCode = $LASTEXITCODE
    $ErrorActionPreference = $previous
    $sliceInventoryText = ""
    $generatedInventory = Join-Path $sliceFeature "slice-inventory.md"
    if (Test-Path -LiteralPath $generatedInventory) { $sliceInventoryText = Get-Content -LiteralPath $generatedInventory -Raw -Encoding UTF8 }
    Check "slice-generate" (($sliceCode -eq 0) -and (Test-Path -LiteralPath $generatedInventory) -and (Test-Path -LiteralPath (Join-Path $sliceFeature "slices\SL-001.md")) -and (Test-Path -LiteralPath (Join-Path $sliceFeature "slices\SL-002.md"))) "prd-slice generates the slice inventory and one file per slice"
    Check "slice-pending-fresh" ($sliceInventoryText -match "pending") "a fresh slice inventory marks every slice pending"

    $previous = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $sliceOut = @(& powershell -ExecutionPolicy Bypass -File $sliceScript -FeatureRoot $sliceFeature -MaxTokens 500 2>&1 | ForEach-Object { "$_" })
    $sliceRerunCode = $LASTEXITCODE
    $ErrorActionPreference = $previous
    Check "slice-force-guard" ($sliceRerunCode -ne 0) "re-running prd-slice without -Force is rejected"

    # requirements-inventory fixture: slice index enabled, FR-002 still uses a bare PRD source.
    $sliceIndexLabel = -join @([char]0x5207, [char]0x7247, [char]0x7D22, [char]0x5F15)
    $inventoryLines = @(
        "# Requirements Inventory: slicedemo",
        "",
        "## FR table",
        "",
        "| FR-ID | statement | source | module | scenario | owner | gap |",
        "|---|---|---|---|---|---|---|",
        "| FR-001 | login returns within 30 seconds | SL-001 | login-api | normal | feature | none |",
        "| FR-002 | export finishes within 120 seconds | PRD section 2 | report-api | normal | feature | none |",
        "",
        "## meta",
        "",
        "| item | value |",
        "|---|---|",
        "| prd_ref | prd-v1.0.md |",
        ("| " + $sliceIndexLabel + " | slice-inventory.md |"),
        "")
    [System.IO.File]::WriteAllText((Join-Path $sliceFeature "requirements-inventory.md"), (($inventoryLines -join "`r`n") + "`r`n"), $utf8Bom)
    $checkScript = Join-Path $FrameworkRoot "java-spring\.cursor\skills\scripts\feature-check.ps1"
    $previous = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $sliceCheckOut = @(& powershell -ExecutionPolicy Bypass -File $checkScript -FeatureRoot $sliceFeature 2>&1 | ForEach-Object { "$_" })
    $ErrorActionPreference = $previous
    $sliceCheckText = $sliceCheckOut -join "`n"
    Check "slice-pending-critical" ($sliceCheckText -match "pending slices") "feature-check blocks while slices are still pending"
    Check "slice-backref-critical" ($sliceCheckText -match "FR-002 source does not reference any SL-xxx slice") "feature-check requires PRD-sourced FR rows to reference slices"

    # Completed extraction fixture: all slices extracted, counter zeroed, FR-002 references SL-002 but states a number the slice never had.
    $uncoveredLabel = -join @([char]0x672A, [char]0x8986, [char]0x76D6, [char]0x6BB5, [char]0xFF08, [char]0x5FC5, [char]0x987B, [char]0x4E3A, [char]0x20, [char]0x30, [char]0xFF09)
    $doneLines = @(
        "# Slice Inventory: slicedemo",
        "",
        "## slices",
        "",
        "| SL-ID | chapter | lines | tokens | status | FR refs |",
        "|---|---|---|---|---|---|",
        "| SL-001 | Demo PRD / Login | 1-6 | 30 | extracted | FR-001 |",
        "| SL-002 | Report | 7-10 | 25 | extracted | FR-002 |",
        "",
        "## coverage",
        "",
        "| metric | count |",
        "|---|---|",
        "| total | 2 |",
        "| extracted | 2 |",
        "| empty | 0 |",
        ("| " + $uncoveredLabel + " | 0 |"),
        "")
    [System.IO.File]::WriteAllText($generatedInventory, (($doneLines -join "`r`n") + "`r`n"), $utf8Bom)
    $inventoryLines = @($inventoryLines | ForEach-Object { $_ -replace [regex]::Escape("export finishes within 120 seconds | PRD section 2"), "export finishes within 999 seconds | SL-002" })
    [System.IO.File]::WriteAllText((Join-Path $sliceFeature "requirements-inventory.md"), (($inventoryLines -join "`r`n") + "`r`n"), $utf8Bom)
    $previous = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $sliceCheckOut = @(& powershell -ExecutionPolicy Bypass -File $checkScript -FeatureRoot $sliceFeature 2>&1 | ForEach-Object { "$_" })
    $ErrorActionPreference = $previous
    $sliceCheckText = $sliceCheckOut -join "`n"
    Check "slice-extracted-pass" (($sliceCheckText -notmatch "pending slices") -and ($sliceCheckText -notmatch "does not reference any SL-xxx")) "completed slice extraction clears the slice CRITICAL findings"
    Check "slice-spotcheck-warning" ($sliceCheckText -match "Slice spot check: FR-002 states 999") "the numeric spot check flags a statement number absent from the slice source"

    # Regression: "duplicate, see SL-001" in the FR ref column must not be treated as a duplicate slice id.
    $dupRefLines = @($doneLines | ForEach-Object { $_ -replace 'FR-002 \|', 'FR-002, duplicate see SL-001 |' })
    [System.IO.File]::WriteAllText($generatedInventory, (($dupRefLines -join "`r`n") + "`r`n"), $utf8Bom)
    $ErrorActionPreference = "Continue"
    $dupRefOut = @(& powershell -ExecutionPolicy Bypass -File $checkScript -FeatureRoot $sliceFeature 2>&1 | ForEach-Object { "$_" })
    $ErrorActionPreference = $previous
    $dupRefText = $dupRefOut -join "`n"
    Check "slice-duplicate-ref-safe" (($dupRefText -notmatch "Duplicate slice IDs") -and ($dupRefText -notmatch "Slice inventory has no")) "referencing SL-001 in the FR ref column is not flagged as a duplicate slice id"

    # Regression: a pending row in the table blocks even when the coverage counter says 0.
    $pendingBypassLines = @($doneLines | ForEach-Object { if ($_ -match '^\|\s*SL-001\s*\|') { $_ -replace '\| extracted \|', '| pending |' } else { $_ } })
    [System.IO.File]::WriteAllText($generatedInventory, (($pendingBypassLines -join "`r`n") + "`r`n"), $utf8Bom)
    $ErrorActionPreference = "Continue"
    $pendingBypassOut = @(& powershell -ExecutionPolicy Bypass -File $checkScript -FeatureRoot $sliceFeature 2>&1 | ForEach-Object { "$_" })
    $ErrorActionPreference = $previous
    $pendingBypassText = $pendingBypassOut -join "`n"
    Check "slice-pending-row-guard" ($pendingBypassText -match "table still has 1 pending slices") "a pending row is blocked even when the coverage counter is zero"

    # Regression: numbers that only appear in the slice header or the "previous context" quote do not satisfy the spot check.
    $originHeading = -join @([char]0x23, [char]0x23, [char]0x20, [char]0x539F, [char]0x6587, [char]0xFF08, [char]0x9010, [char]0x5B57, [char]0x4FDD, [char]0x7559, [char]0xFF09)
    $contextFixture = @(
        '<!-- xueguo-slice',
        'slice_id: SL-002',
        'estimated_tokens: 48',
        '-->',
        '',
        '> prior context: login within 48 seconds',
        '',
        $originHeading,
        '',
        'The report export must finish within 120 seconds.'
    )
    [System.IO.File]::WriteAllText((Join-Path $sliceFeature "slices\SL-002.md"), (($contextFixture -join "`r`n") + "`r`n"), $utf8Bom)
    [System.IO.File]::WriteAllText($generatedInventory, (($doneLines -join "`r`n") + "`r`n"), $utf8Bom)
    $contextInventoryLines = @($inventoryLines | ForEach-Object { $_ -replace "999 seconds", "48 seconds" })
    [System.IO.File]::WriteAllText((Join-Path $sliceFeature "requirements-inventory.md"), (($contextInventoryLines -join "`r`n") + "`r`n"), $utf8Bom)
    $ErrorActionPreference = "Continue"
    $contextOut = @(& powershell -ExecutionPolicy Bypass -File $checkScript -FeatureRoot $sliceFeature 2>&1 | ForEach-Object { "$_" })
    $ErrorActionPreference = $previous
    $contextText = $contextOut -join "`n"
    Check "slice-context-number-ignored" ($contextText -match "Slice spot check: FR-002 states 48") "numbers found only in slice metadata or the previous-context quote are not accepted"

    # Regression: "#" lines inside fenced code blocks are not treated as Markdown headings.
    $fenceProject = Join-Path $WorkDirectory "p7"
    $fenceFeature = Join-Path $fenceProject "docs\features\fencedemo"
    New-Item -ItemType Directory -Force -Path $fenceFeature | Out-Null
    $fencePrd = @("# Demo", "", "## Interface", "", '```bash', "# start script", "./run.sh", '```', "", "## Rules", "", "Timeout is 15 minutes.")
    [System.IO.File]::WriteAllText((Join-Path $fenceFeature "prd-v1.0.md"), (($fencePrd -join "`r`n") + "`r`n"), $utf8Bom)
    $ErrorActionPreference = "Continue"
    $fenceOut = @(& powershell -ExecutionPolicy Bypass -File $sliceScript -FeatureRoot $fenceFeature -MaxTokens 500 2>&1 | ForEach-Object { "$_" })
    $fenceCode = $LASTEXITCODE
    $ErrorActionPreference = $previous
    $fenceInventoryText = ""
    $fenceInventoryPath = Join-Path $fenceFeature "slice-inventory.md"
    if (Test-Path -LiteralPath $fenceInventoryPath) { $fenceInventoryText = Get-Content -LiteralPath $fenceInventoryPath -Raw -Encoding UTF8 }
    Check "slice-fence-heading-ignored" (($fenceCode -eq 0) -and ($fenceInventoryText -notmatch "start script") -and ($fenceInventoryText -match "Rules")) "hash lines inside code fences are not sliced as headings"

    # Regression: multiple prd*.md archives are rejected unless -PrdPath is explicit; a heading-less paste falls back to the first line as title.
    $multiProject = Join-Path $WorkDirectory "p8"
    $multiFeature = Join-Path $multiProject "docs\features\multidemo"
    New-Item -ItemType Directory -Force -Path $multiFeature | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $multiFeature "prd-v1.0.md"), ("# Old PRD`r`n`r`nRule: 10 minutes.`r`n"), $utf8Bom)
    [System.IO.File]::WriteAllText((Join-Path $multiFeature "prd-v1.3.md"), ("Milestone PRD`r`n`r`nRule: 15 minutes.`r`n"), $utf8Bom)
    $ErrorActionPreference = "Continue"
    $multiOut = @(& powershell -ExecutionPolicy Bypass -File $sliceScript -FeatureRoot $multiFeature -MaxTokens 500 2>&1 | ForEach-Object { "$_" })
    $multiCode = $LASTEXITCODE
    $ErrorActionPreference = $previous
    Check "slice-multi-prd-guard" (($multiCode -ne 0) -and (($multiOut -join "`n") -match "Multiple PRD candidates")) "multiple prd files are rejected unless -PrdPath is explicit"
    $ErrorActionPreference = "Continue"
    $multiOut2 = @(& powershell -ExecutionPolicy Bypass -File $sliceScript -FeatureRoot $multiFeature -PrdPath (Join-Path $multiFeature "prd-v1.3.md") -MaxTokens 500 2>&1 | ForEach-Object { "$_" })
    $multiCode2 = $LASTEXITCODE
    $ErrorActionPreference = $previous
    $multiInventoryText = ""
    $multiInventoryPath = Join-Path $multiFeature "slice-inventory.md"
    if (Test-Path -LiteralPath $multiInventoryPath) { $multiInventoryText = Get-Content -LiteralPath $multiInventoryPath -Raw -Encoding UTF8 }
    Check "slice-prdpath-and-plain-title" (($multiCode2 -eq 0) -and ($multiInventoryText -match "prd-v1\.3\.md") -and ($multiInventoryText -match "Milestone PRD")) "-PrdPath selects the current PRD and a heading-less paste uses the first line as document title"

    # ---------- Harness adapter install/upgrade ----------
    $harnessProject = Join-Path $WorkDirectory "h1"
    New-Item -ItemType Directory -Force -Path $harnessProject | Out-Null
    $harnessSpace = Join-Path $WorkDirectory "h1-space"
    $installScript = Join-Path $FrameworkRoot "tools\install.ps1"
    $upgradeScript = Join-Path $FrameworkRoot "tools\upgrade.ps1"
    $ErrorActionPreference = "Continue"
    $installOut = @(& powershell -ExecutionPolicy Bypass -File $installScript -Target $harnessProject -ProjectId demo -Harness claude-code -ProjectSpace $harnessSpace 2>&1 | ForEach-Object { "$_" })
    $installCode = $LASTEXITCODE
    $ErrorActionPreference = "Continue"
    $harnessConfig = ""
    $configFilePath = Join-Path $harnessProject ".agent-workflow\config.yaml"
    if (Test-Path -LiteralPath $configFilePath) { $harnessConfig = Get-Content -LiteralPath $configFilePath -Raw -Encoding UTF8 }
    $managedPath = Join-Path $harnessProject ".agent-workflow\managed-files.txt"
    $managedText = ""
    if (Test-Path -LiteralPath $managedPath) { $managedText = Get-Content -LiteralPath $managedPath -Raw -Encoding UTF8 }
    Check "AC-020" (($installCode -eq 0) -and (Test-Path -LiteralPath (Join-Path $harnessProject ".claude\skills\feature-verify\SKILL.md")) -and (Test-Path -LiteralPath (Join-Path $harnessProject ".claude\rules\change-risk-routing.mdc")) -and (-not (Test-Path -LiteralPath (Join-Path $harnessProject ".cursor"))) -and ($harnessConfig -match "harness: claude-code") -and ($harnessConfig -match "skill_root: \.claude/skills") -and ($managedText -match "\.claude/skills")) "install -Harness claude-code writes to .claude, records harness and skill_root and lists managed paths"
    $ErrorActionPreference = "Continue"
    $upgradeOut = @(& powershell -ExecutionPolicy Bypass -File $upgradeScript -Target $harnessProject -Check 2>&1 | ForEach-Object { "$_" })
    $upgradeCode = $LASTEXITCODE
    $ErrorActionPreference = "Continue"
    Check "harness-upgrade-check" (($upgradeCode -eq 0) -and (($upgradeOut -join "`n") -match "Harness: claude-code") -and (($upgradeOut -join "`n") -match "New files: 0") -and (($upgradeOut -join "`n") -match "Changed files: 0")) "upgrade -Check reads harness from project config and maps to .claude paths"

    # ---------- Framework self-check reads VERSION ----------
    $previous = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $validateOutput = @(& powershell -ExecutionPolicy Bypass -File (Join-Path $FrameworkRoot "tools\validate.ps1") 2>&1 | ForEach-Object { "$_" })
    $validateCode = $LASTEXITCODE
    $ErrorActionPreference = $previous
    $realVersion = ([System.IO.File]::ReadAllText((Join-Path $FrameworkRoot "VERSION"))).Trim()
    Check "SM-003" (($validateCode -eq 0) -and (($validateOutput -join "`n") -match ("PASS: Xueguo Framework " + [regex]::Escape($realVersion)))) ("framework self-check passes and prints the VERSION value " + $realVersion)

    $frameworkCopy = Join-Path $WorkDirectory "framework"
    New-Item -ItemType Directory -Force -Path $frameworkCopy | Out-Null
    foreach ($item in @("tools", "docs", "templates", "harness", "java-spring", "LICENSE", "README.md", "VERSION")) {
        Copy-Item -LiteralPath (Join-Path $FrameworkRoot $item) -Destination $frameworkCopy -Recurse
    }
    $realVersion = ([System.IO.File]::ReadAllText((Join-Path $FrameworkRoot "VERSION"))).Trim()
    [System.IO.File]::WriteAllText((Join-Path $frameworkCopy "VERSION"), "9.9.9", $utf8NoBom)
    $ErrorActionPreference = "Continue"
    $copyOutput = @(& powershell -ExecutionPolicy Bypass -File (Join-Path $frameworkCopy "tools\validate.ps1") 2>&1 | ForEach-Object { "$_" })
    $copyCode = $LASTEXITCODE
    $ErrorActionPreference = $previous
    Check "AC-018a" (($copyCode -ne 0) -and (($copyOutput -join "`n") -match "bundleVersion")) "changing only VERSION is rejected because manifest/README disagree"
    $manifestCopyPath = Join-Path $frameworkCopy "java-spring\.cursor\skills\manifest.json"
    $manifestCopyText = [System.IO.File]::ReadAllText($manifestCopyPath, $utf8NoBom) -replace '"bundleVersion":\s*"[^"]+"', '"bundleVersion": "9.9.9"'
    [System.IO.File]::WriteAllText($manifestCopyPath, $manifestCopyText, $utf8NoBom)
    $readmeCopyPath = Join-Path $frameworkCopy "README.md"
    [System.IO.File]::WriteAllText($readmeCopyPath, ([System.IO.File]::ReadAllText($readmeCopyPath, $utf8NoBom) -replace [regex]::Escape($realVersion), "9.9.9"), $utf8NoBom)
    Get-ChildItem -LiteralPath (Join-Path $frameworkCopy "docs") -File -Filter "*.md" | ForEach-Object {
        $t = [System.IO.File]::ReadAllText($_.FullName, $utf8NoBom) -replace [regex]::Escape($realVersion), "9.9.9"
        [System.IO.File]::WriteAllText($_.FullName, $t, $utf8NoBom)
    }
    $ErrorActionPreference = "Continue"
    $copyOutput2 = @(& powershell -ExecutionPolicy Bypass -File (Join-Path $frameworkCopy "tools\validate.ps1") 2>&1 | ForEach-Object { "$_" })
    $copyCode2 = $LASTEXITCODE
    $ErrorActionPreference = $previous
    Check "AC-018b" (($copyCode2 -eq 0) -and (($copyOutput2 -join "`n") -match "PASS: Xueguo Framework 9\.9\.9")) "self-check prints the VERSION value once all version declarations are aligned"
} catch {
    Check "harness" $false ("unexpected harness failure: " + $_.Exception.Message)
} finally {
    if ($cleanup -and (Test-Path -LiteralPath $WorkDirectory)) { Remove-Item -LiteralPath $WorkDirectory -Recurse -Force -Confirm:$false }
}

$failedCount = @($script:results | Where-Object { -not $_.Ok }).Count
Write-Output ("SUMMARY  total={0} failed={1}" -f $script:results.Count, $failedCount)
if ($failedCount -gt 0) {
    $script:results | Where-Object { -not $_.Ok } | ForEach-Object { Write-Output ("  failed: " + $_.Name + " - " + $_.Detail) }
    exit 1
}
exit 0
