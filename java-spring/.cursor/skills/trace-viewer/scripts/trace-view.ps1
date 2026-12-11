param(
    [string]$Task = "",
    [string]$ProjectRoot = "",
    [string]$OutFile = "",
    [switch]$Json
)

# 链路查看器（只读）：汇总一个任务的执行轨迹、证据、改动范围和异常发现，输出 Markdown。
# 不提供 -Task 时列出项目内所有有轨迹的任务。本脚本不修改任务卡、轨迹、证据和 Git 状态。
# 文件保存为带字节序标记的 UTF-8，Windows PowerShell 5.1 才能正确读取中文。

$ErrorActionPreference = "Stop"

function Resolve-Root([string]$Value) {
    if ([string]::IsNullOrWhiteSpace($Value)) { return (Get-Location).Path }
    return [System.IO.Path]::GetFullPath($Value)
}

function Get-Scalar([string]$Text, [string]$Key) {
    $match = [regex]::Match($Text, "(?m)^$([regex]::Escape($Key)):\s*(.*)$")
    if (-not $match.Success) { return "" }
    return $match.Groups[1].Value.Trim().Trim('"').Trim("'")
}

function Get-List([string]$Text, [string]$Key) {
    $items = @()
    $pattern = "(?m)^$([regex]::Escape($Key)):\s*(\[[^\]]*\])?\s*$"
    $match = [regex]::Match($Text, $pattern)
    if (-not $match.Success) { return $items }
    if ($match.Groups[2].Success) { return $items }
    $rest = $Text.Substring($match.Index + $match.Length)
    foreach ($line in ($rest -split "`n")) {
        $item = [regex]::Match($line, '^\s+-\s*(.*?)\s*$')
        if (-not $item.Success) { break }
        $items += $item.Groups[1].Value.Trim().Trim('"').Trim("'")
    }
    return $items
}

function Read-Card([string]$Path) {
    $text = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    $id = Get-Scalar $text "task_id"
    if ([string]::IsNullOrWhiteSpace($id)) { $id = [System.IO.Path]::GetFileNameWithoutExtension($Path) }
    $verificationRaw = Get-Scalar $text "verification"
    $verification = @($verificationRaw -split "\s*;\s*" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    return [PSCustomObject]@{
        Path = $Path; Text = $text; Id = $id
        Title = Get-Scalar $text "title"; Level = Get-Scalar $text "change_level"; Status = Get-Scalar $text "status"
        Owner = Get-Scalar $text "owner"; BaseCommit = Get-Scalar $text "base_commit"; ImplementingAt = Get-Scalar $text "implementing_at"
        BlockedReason = Get-Scalar $text "blocked_reason"; FeatureRoot = Get-Scalar $text "feature_root"
        ScopePaths = @(Get-List $text "scope_paths"); Verification = $verification
    }
}

function Find-Card([string]$Root, [string]$Name) {
    if (Test-Path -LiteralPath $Name -PathType Leaf) { return (Resolve-Path -LiteralPath $Name).Path }
    $id = $Name -replace '^TASK-', ''
    $candidates = @((Join-Path $Root "tasks\TASK-$id.yaml"))
    $candidates += @(Get-ChildItem -LiteralPath $Root -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq "projects" } | ForEach-Object {
        Get-ChildItem -LiteralPath $_.FullName -Directory -ErrorAction SilentlyContinue | ForEach-Object { Join-Path $_.FullName "tasks\TASK-$id.yaml" }
    })
    foreach ($candidate in $candidates) { if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate } }
    return ""
}

function Read-Trace([string]$Path) {
    $records = @()
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $records }
    $index = 0
    foreach ($line in (Get-Content -LiteralPath $Path -Encoding UTF8)) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        $index++
        try { $record = $line | ConvertFrom-Json } catch { $record = [PSCustomObject]@{ command = "?"; verdict = "FAIL"; reason = "trace line is not valid JSON" } }
        $records += [PSCustomObject]@{
            No = $index; Ts = $record.ts; Command = $record.command; Actor = $record.actor
            Before = $record.status_before; After = $record.status_after; Verdict = $record.verdict; Reason = $record.reason
            Evidence = @($record.evidence | Where-Object { -not [string]::IsNullOrWhiteSpace("$_") }); Head = $record.head; DurationMs = $record.duration_ms
        }
    }
    return $records
}

function Read-Header([string]$Path) {
    $lines = @(Get-Content -LiteralPath $Path -Encoding UTF8 -TotalCount 20 -ErrorAction SilentlyContinue)
    if ($lines.Count -eq 0 -or $lines[0] -notmatch '^\s*<!--\s*xueguo-evidence\s*$') { return $null }
    $header = @{}
    for ($index = 1; $index -lt $lines.Count; $index++) {
        if ($lines[$index] -match '^\s*-->') { break }
        $field = [regex]::Match($lines[$index], '^\s*([a-z_]+):\s*(.*?)\s*$')
        if ($field.Success) { $header[$field.Groups[1].Value] = $field.Groups[2].Value.Trim().Trim('"').Trim("'") }
    }
    return $header
}

function ConvertTo-GlobRegex([string]$Pattern) {
    $normalized = $Pattern.Replace("\", "/").Trim().TrimEnd("/")
    $escaped = [regex]::Escape($normalized)
    $escaped = $escaped -replace '\\\*\\\*/', '(?:.*/)?'
    $escaped = $escaped -replace '\\\*\\\*', '.*'
    $escaped = $escaped -replace '\\\*', '[^/]*'
    return '^' + $escaped + '(?:/.*)?$'
}

function Invoke-Git([string]$Root, [string[]]$Arguments) {
    try {
        $output = @(& git -C $Root @Arguments 2>$null)
        return [PSCustomObject]@{ Ok = ($LASTEXITCODE -eq 0); Text = (@($output) -join "`n") }
    } catch { return [PSCustomObject]@{ Ok = $false; Text = "" } }
}

function Get-Time([string]$Text) {
    $value = [DateTimeOffset]::MinValue
    $style = [System.Globalization.DateTimeStyles]::RoundtripKind
    if (-not [DateTimeOffset]::TryParse($Text, [System.Globalization.CultureInfo]::InvariantCulture, $style, [ref]$value)) { return $null }
    return $value
}

function Format-Time([string]$Text) {
    $value = Get-Time $Text
    if ($null -eq $value) { return $Text }
    return $value.ToLocalTime().ToString("MM-dd HH:mm:ss")
}

function Shorten([string]$Text, [int]$Max) {
    $flat = ($Text -replace '[\r\n]+', ' ').Trim()
    if ($flat.Length -le $Max) { return $flat }
    return $flat.Substring(0, $Max - 1) + "..."
}

function Add-Finding([string]$Level, [string]$Text, [string]$Step) {
    $script:findings += [PSCustomObject]@{ Level = $Level; Text = $Text; Step = $Step }
}

function Get-Status($Card, $Records) {
    $ordered = @("DRAFT", "ROUTED", "SPEC_READY", "READY_TO_IMPLEMENT", "ANALYZED", "IMPLEMENTING", "VERIFYING", "VERIFIED", "TEST_EXECUTING", "FINISHED")
    $rank = $ordered.IndexOf($Card.Status)
    if ($rank -ge 0) { return $rank }
    return -1
}

$root = Resolve-Root $ProjectRoot
$traceRoot = Join-Path $root "status\trace"
$evidenceRoot = Join-Path $root "status\evidence"
$headResult = Invoke-Git $root @("rev-parse", "--short", "HEAD")
$head = if ($headResult.Ok) { $headResult.Text.Trim() } else { "" }
$lines = New-Object System.Collections.Generic.List[string]

# ---------------- 总览模式 ----------------
if ([string]::IsNullOrWhiteSpace($Task)) {
    $rows = @()
    $files = @()
    if (Test-Path -LiteralPath $traceRoot -PathType Container) { $files = @(Get-ChildItem -LiteralPath $traceRoot -Filter "*.jsonl" -File) }
    foreach ($file in ($files | Sort-Object Name)) {
        $records = @(Read-Trace $file.FullName)
        $cardPath = Find-Card $root $file.BaseName
        $status = ""
        if ($cardPath -ne "") { $status = (Read-Card $cardPath).Status }
        $failed = @($records | Where-Object { $_.Verdict -ne "PASS" })
        $last = if ($records.Count -gt 0) { $records[-1] } else { $null }
        $evidenceCommits = @($records | ForEach-Object { $_.Head } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        $stale = ($head -ne "" -and $evidenceCommits.Count -gt 0 -and $evidenceCommits[-1] -ne $head)
        $rows += [PSCustomObject]@{ task = $file.BaseName; status = $status; calls = $records.Count; failed = $failed.Count; last_command = $last.Command; last_time = (Format-Time $last.Ts); code_changed_after = $stale }
    }
    if ($Json) { $rows | ConvertTo-Json -Depth 4; exit 0 }
    $lines.Add("# 链路总览")
    $lines.Add("")
    $lines.Add("- 项目根目录：$root")
    $lines.Add("- 当前提交：$head")
    $lines.Add("- 有轨迹记录的任务数：$($rows.Count)")
    $lines.Add("")
    if ($rows.Count -eq 0) {
        $lines.Add("在 $traceRoot 下没有找到轨迹记录。编排器每次被调用时写入一行轨迹。")
    } else {
        $lines.Add("| 任务 | 状态 | 调用次数 | 被拒绝 | 最后命令 | 最后调用时间 | 调用之后代码有新提交 |")
        $lines.Add("|---|---|---|---|---|---|---|")
        foreach ($row in $rows) {
            $drift = if ($row.code_changed_after) { "是" } else { "否" }
            $lines.Add("| $($row.task) | $($row.status) | $($row.calls) | $($row.failed) | $($row.last_command) | $($row.last_time) | $drift |")
        }
        $lines.Add("")
        $lines.Add("加 -Task <任务号> 重新执行，可查看单个任务的链路。")
    }
} else {
    # ---------------- 单任务模式 ----------------
    $cardPath = Find-Card $root $Task
    if ($cardPath -eq "") { throw "在 $root 下没有找到「$Task」对应的任务卡。请传入任务卡路径，或任务号（如 TASK-1001）。" }
    $card = Read-Card $cardPath
    $records = @(Read-Trace (Join-Path $traceRoot "$($card.Id).jsonl"))
    $script:findings = @()

    $startRecorded = @($records | Where-Object { $_.Command -eq "start" -and $_.Verdict -eq "PASS" }).Count -gt 0
    $verifyRecorded = @($records | Where-Object { $_.Command -eq "verify" -and $_.Verdict -eq "PASS" }).Count -gt 0
    $visited = @($records | Where-Object { $_.After -in @("BLOCKED", "NEEDS_HUMAN") })
    $finished = (Get-Status $card $records) -ge 0 -and $card.Status -in @("VERIFIED", "TEST_EXECUTING", "FINISHED")

    $rejected = @($records | Where-Object { $_.Verdict -ne "PASS" })
    if ($rejected.Count -gt 0) {
        $steps = ($rejected | ForEach-Object {  步"第 $($_.No) 步" }) -join ", "
        Add-Finding "HIGH" "$($rejected.Count) 次调用被编排器拒绝，见 $steps" $steps
    }
    if ($records.Count -gt 0 -and $records[-1].After -ne $card.Status) {
        Add-Finding "MEDIUM" "任务卡状态（$($card.Status)）与轨迹最后一条记录（$($records[-1].After)）不一致：任务卡在编排器之外被改动，或由旧版编排器写入。"  步"第 $($records[-1].No) 步"
    }
    if ($records.Count -gt 0 -and -not $startRecorded -and -not [string]::IsNullOrWhiteSpace($card.ImplementingAt)) {
        Add-Finding "MEDIUM" "任务已进入实现，但轨迹里没有成功的 start 记录，实现阶段的轨迹不完整。" "-"
    }
    if ($finished -and -not $verifyRecorded) {
        Add-Finding "MEDIUM" "任务状态为 $($card.Status)，但轨迹里没有成功的 verify 记录：验证在启用轨迹之前完成。" "-"
    }
    if ($visited.Count -gt 0) {
        $steps = ($visited | ForEach-Object {  步"第 $($_.No) 步" }) -join ", "
        Add-Finding "MEDIUM" "任务曾进入 BLOCKED 或 NEEDS_HUMAN，见 $steps" $steps
    }
    $runLength = 0; $previous = ""
    foreach ($record in $records) {
        if ($record.Command -eq $previous -and $record.Verdict -ne "PASS") { $runLength++ } elseif ($record.Verdict -ne "PASS") { $runLength = 1; $previous = $record.Command } else { $runLength = 0 }
        if ($runLength -eq 3) { Add-Finding "LOW" "到第 $($record.No) 步，同一命令已连续失败 3 次，疑似反复试错。"  步"第 $($record.No) 步"; $runLength = 0 }
    }
    $unlabelled = @($records | Where-Object { [string]::IsNullOrWhiteSpace($_.Actor) })
    if ($unlabelled.Count -eq $records.Count -and $records.Count -gt 0) {
        Add-Finding "LOW" "所有调用都没有操作者标识，无法区分人工调用和 Agent 调用。调用编排器时加 -Actor <标识>。" "-"
    }

    # 证据：任务卡和轨迹引用的证据文件。
    $referenced = New-Object System.Collections.Generic.List[string]
    foreach ($item in (@($card.Verification) + @($records | ForEach-Object { $_.Evidence }))) {
        $full = if ([System.IO.Path]::IsPathRooted($item)) { $item } else { Join-Path $root $item }
        if (-not $referenced.Contains($full)) { $referenced.Add($full) }
    }
    $implemented = Get-Time $card.ImplementingAt
    $evidenceRows = @()
    foreach ($path in $referenced) {
        $exists = Test-Path -LiteralPath $path -PathType Leaf
        $relative = if ($path.StartsWith($root, [System.StringComparison]::OrdinalIgnoreCase)) { $path.Substring($root.Length).TrimStart('\', '/') } else { $path }
        $kind = "-"; $verdict = "-"; $commit = "-"; $produced = "-"
        if (-not $exists) {
            Add-Finding "HIGH" "证据文件不存在：$relative" "-"
        } else {
            $header = Read-Header $path
            if ($null -eq $header) {
                $verdict = "无证据头"
                Add-Finding "HIGH" "证据文件没有证据头：$relative" "-"
            } else {
                $kind = $header["kind"]; $verdict = $header["verdict"]; $commit = $header["commit"]; $produced = $header["produced_at"]
                if ($verdict -ne "PASS") { Add-Finding "HIGH" "证据结论为 $verdict：$relative" "-" }
                if ($header["task_id"] -ne $card.Id) { Add-Finding "HIGH" "证据属于其他任务（$($header['task_id'])）：$relative" "-" }
                if ($implemented -ne $null) {
                    $producedTime = Get-Time $produced
                    if ($producedTime -ne $null -and $producedTime -le $implemented) { Add-Finding "MEDIUM" "证据取证时间早于进入实现的时间：$relative" "-" }
                }
                if ($head -ne "" -and $commit -ne "-" -and $commit -ne $head) {
                    Add-Finding "HIGH" "取证之后代码又有新提交（证据提交 $($commit.Substring(0, [Math]::Min(7, $commit.Length)))，当前提交 $head）：$relative" "-"
                }
            }
        }
        $evidenceRows += [PSCustomObject]@{ path = $relative; exists = $exists; kind = $kind; verdict = $verdict; commit = $commit; produced = $produced }
    }
    if ($referenced.Count -eq 0 -and $finished) { Add-Finding "MEDIUM" "任务卡没有登记证据。" "-" }

    # 改动范围：基线提交之后的改动文件与任务卡声明的范围比对，规则与编排器一致。
    $scopeRows = @(); $changedCount = 0; $violations = @(); $upgradeHits = @(); $scopeError = ""
    $upgradePatterns = @('(^|/)[^/]*-api(/|$)', '(^|/)dto(/|$)', '\.sql$', '-mapping\.json$', '(^|/)mq(/|$)')
    if ([string]::IsNullOrWhiteSpace($card.BaseCommit)) { $scopeError = "任务卡未登记基线提交。" }
    elseif (-not (Invoke-Git $root @("rev-parse", "--is-inside-work-tree")).Ok) { $scopeError = "项目根目录不是可用的 Git 仓库。" }
    elseif (-not (Invoke-Git $root @("cat-file", "-e", "$($card.BaseCommit)^{commit}")).Ok) { $scopeError = "基线提交 $($card.BaseCommit) 不存在。" }
    elseif ($card.ScopePaths.Count -eq 0) { $scopeError = "任务卡未声明改动范围。" }
    else {
        $changed = @()
        foreach ($text in @((Invoke-Git $root @("diff", "--name-only", $card.BaseCommit)).Text, (Invoke-Git $root @("ls-files", "--others", "--exclude-standard")).Text)) {
            foreach ($name in ($text -split "`n")) {
                $flat = $name.Trim().Replace("\", "/")
                if ($flat -ne "" -and $flat -notmatch '^(docs/features|tasks|status|\.workbuddy)/') { $changed += $flat }
            }
        }
        $changed = @($changed | Sort-Object -Unique)
        $changedCount = $changed.Count
        $patterns = @($card.ScopePaths | ForEach-Object { ConvertTo-GlobRegex $_ })
        $violations = @($changed | Where-Object { $file = $_; @($patterns | Where-Object { $file -match $_ }).Count -eq 0 })
        if ($card.Level -in @("L0", "L1")) {
            $upgradeHits = @($changed | Where-Object { $file = $_; @($upgradePatterns | Where-Object { $file -match $_ }).Count -gt 0 })
        }
        foreach ($file in $violations) { Add-Finding "HIGH" "改动文件越出声明范围：$file" "-" }
        foreach ($file in $upgradeHits) { Add-Finding "HIGH" "$($card.Level) 级任务改到了契约、SQL、ES 或 MQ 文件，需要升级变更级别：$file" "-" }
        $scopeRows = $changed
    }
    if ($scopeError -ne "" -and (Get-Status $card $records) -ge 0) { Add-Finding "MEDIUM" "无法比对改动范围：$scopeError" "-" }

    $high = @($script:findings | Where-Object { $_.Level -eq "HIGH" }).Count
    $medium = @($script:findings | Where-Object { $_.Level -eq "MEDIUM" }).Count
    $low = @($script:findings | Where-Object { $_.Level -eq "LOW" }).Count

    if ($Json) {
        [PSCustomObject]@{ task = $card.Id; status = $card.Status; change_level = $card.Level; owner = $card.Owner; current_commit = $head
            calls = $records.Count; rejected = $rejected.Count; findings = $script:findings; evidence = $evidenceRows; changed_files = $scopeRows } | ConvertTo-Json -Depth 6
        exit 0
    }

    $lines.Add("# 链路：$($card.Id)")
    $lines.Add("")
    $lines.Add("- 任务名称：$($card.Title)")
    $lines.Add("- 变更级别：$($card.Level)")
    $lines.Add("- 状态：$($card.Status)")
    $lines.Add("- 责任人：$($card.Owner)")
    $lines.Add("- 基线提交：$($card.BaseCommit)，当前提交：$head")
    $lines.Add("- 进入实现的时间：$(Format-Time $card.ImplementingAt)")
    if (-not [string]::IsNullOrWhiteSpace($card.BlockedReason)) { $lines.Add("- 阻塞原因：$($card.BlockedReason)") }
    $lines.Add("- 声明的改动范围：$($card.ScopePaths -join ', ')")
    $lines.Add("")
    $lines.Add("## 异常发现")
    $lines.Add("")
    if ($script:findings.Count -eq 0) {
        $lines.Add("未发现异常。高 0 项，中 0 项，低 0 项。")
    } else {
        $lines.Add("发现高 $high 项、中 $medium 项、低 $low 项，先看标为「高」的条目。")
        $lines.Add("")
        foreach ($finding in $script:findings) {
            $levelLabel = @{ HIGH = "高"; MEDIUM = "中"; LOW = "低" }[$finding.Level]
            $lines.Add("- [$($levelLabel)] $($finding.Text)（见 $($finding.Step)）") }
    }
    $lines.Add("")
    $lines.Add("## 轨迹时间线")
    $lines.Add("")
    if ($records.Count -eq 0) {
        $lines.Add("没有轨迹记录。编排器每次被调用时，会在 status\trace\$($card.Id).jsonl 追加一行。")
    } else {
        $lines.Add("| 步骤 | 时间 | 命令 | 操作者 | 状态变化 | 结论 | 提交 | 耗时（毫秒） | 原因 |")
        $lines.Add("|---|---|---|---|---|---|---|---|---|")
        foreach ($record in $records) {
            $lines.Add("| $($record.No) | $(Format-Time $record.Ts) | $($record.Command) | $($record.Actor) | $($record.Before) > $($record.After) | $($record.Verdict) | $($record.Head) | $($record.DurationMs) | $(Shorten $record.Reason 160) |")
        }
    }
    $lines.Add("")
    $lines.Add("## 证据")
    $lines.Add("")
    if ($evidenceRows.Count -eq 0) {
        $lines.Add("任务卡和轨迹都没有引用证据。")
    } else {
        $lines.Add("| 文件 | 是否存在 | 类型 | 结论 | 取证时提交 | 取证时间 |")
        $lines.Add("|---|---|---|---|---|---|")
        foreach ($row in $evidenceRows) { $lines.Add("| $($row.path) | $($row.exists) | $($row.kind) | $($row.verdict) | $($row.commit) | $(Format-Time $row.produced) |") }
    }
    $lines.Add("")
    $lines.Add("## 改动范围")
    $lines.Add("")
    if ($scopeError -ne "") {
        $lines.Add("无法比对改动范围：$scopeError")
    } else {
        $lines.Add("基线提交之后的改动文件共 $changedCount 个，其中越出声明范围 $($violations.Count) 个，需要升级变更级别 $($upgradeHits.Count) 个。")
        $lines.Add("")
        foreach ($file in $scopeRows) {
            $mark = if ($violations -contains $file) { "OUT_OF_SCOPE" } elseif ($upgradeHits -contains $file) { "NEEDS_UPGRADE" } else { "" }
            $lines.Add("- $file $mark")
        }
    }
}

$text = ($lines -join [Environment]::NewLine) + [Environment]::NewLine
if (-not [string]::IsNullOrWhiteSpace($OutFile)) {
    $full = if ([System.IO.Path]::IsPathRooted($OutFile)) { $OutFile } else { Join-Path (Get-Location).Path $OutFile }
    $parent = Split-Path -Parent $full
    if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
    [System.IO.File]::WriteAllText($full, $text, (New-Object System.Text.UTF8Encoding($false)))
    Write-Output "链路视图已写入：$full"
} else {
    Write-Output $text
}
