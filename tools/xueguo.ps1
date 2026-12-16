param(
    [Parameter(Mandatory = $true)]
    [ValidateSet("new", "route", "next", "spec-ready", "check", "start", "verify", "finish", "status", "advance", "test-cases", "scope-check", "trace", "review", "ops")]
    [string]$Command,
    [string]$TaskFile,
    [string]$TaskId,
    [string]$Title,
    [ValidateSet("L0", "L1", "L2", "L3")]
    [string]$ChangeLevel,
    [string]$Owner = "",
    [string[]]$ScopePaths = @(),
    [string]$BaseCommit = "",
    [string]$ProjectRoot = "",
    [string]$FeatureRoot = "",
    [string]$BaseRef = "",
    [string]$RepositoryPath = "",
    [string]$ScriptPath = "",
    [string[]]$MavenArgs = @(),
    [string[]]$Evidence = @(),
    [switch]$Auto,
    [string]$Actor = "",
    [string]$ContextId = "",
    [string]$ReviewerContext = "",
    [string]$ReviewFile = "",
    [string]$Summary = "",
    [ValidateSet("P1", "P2", "P3")]
    [string]$Severity = "P2",
    [string]$Source = "operations",
    [string]$FollowupTaskId = ""
)

$ErrorActionPreference = "Stop"

function Get-ProjectRoot {
    if (-not [string]::IsNullOrWhiteSpace($ProjectRoot)) { return [System.IO.Path]::GetFullPath($ProjectRoot) }
    $scriptParent = Split-Path -Parent $PSScriptRoot
    if ((Split-Path -Leaf $PSScriptRoot) -eq ".agent-workflow") { return [System.IO.Path]::GetFullPath($scriptParent) }
    return [System.IO.Path]::GetFullPath((Get-Location).Path)
}

function Resolve-TaskFile {
    if ([string]::IsNullOrWhiteSpace($TaskFile)) { throw "TaskFile is required." }
    if ([System.IO.Path]::IsPathRooted($TaskFile)) { return [System.IO.Path]::GetFullPath($TaskFile) }
    return [System.IO.Path]::GetFullPath((Join-Path (Get-ProjectRoot) $TaskFile))
}

function Get-YamlScalar([string]$Content, [string]$Key) {
    $match = [regex]::Match($Content, "(?m)^$([regex]::Escape($Key)):\s*(.*)$")
    if (-not $match.Success) { return $null }
    return $match.Groups[1].Value.Trim().Trim('"').Trim("'")
}

function Set-YamlScalar([string]$Content, [string]$Key, [string]$Value) {
    $escaped = $Value.Replace("`r", " ").Replace("`n", " ")
    $pattern = "(?m)^$([regex]::Escape($Key)):\s*.*$"
    $replacement = "${Key}: $escaped"
    if ($Content -notmatch $pattern) { return ($Content.TrimEnd() + "`r`n$replacement`r`n") }
    return [regex]::Replace($Content, $pattern, $replacement, 1)
}

function Set-TaskStatus([string]$Content, [string]$Status, [string]$NextAction) {
    $updated = Set-YamlScalar $Content "status" $Status
    $updated = Set-YamlScalar $updated "next_action" $NextAction
    return Set-YamlScalar $updated "updated_at" ([DateTime]::UtcNow.ToString("o"))
}

# 任务卡和证据文件统一写成带 BOM 的 UTF-8，保证 Windows PowerShell 5.1 能正确读取中文。
function Write-Task([string]$Path, [string]$Content) {
    $encoding = New-Object System.Text.UTF8Encoding($true)
    [System.IO.File]::WriteAllText($Path, $Content, $encoding)
}

function Escape-Yaml([string]$Value) { return $Value.Replace("`r", " ").Replace("`n", " ").Replace('"', '\"') }

# 占位值视为未填写：空、null、模板占位符，以及以"待"开头的待办标记。
function Test-Placeholder([string]$Value) {
    if ([string]::IsNullOrWhiteSpace($Value)) { return $true }
    $trimmed = $Value.Trim().Trim('"').Trim("'")
    if ($trimmed -eq "") { return $true }
    if ($trimmed -match '^(?i:null|~|TBD|N/A)$') { return $true }
    if ($trimmed -match '^待') { return $true }
    if ($trimmed -match '^\{\{.*\}\}$' -or $trimmed -match '^\$\{.*\}$') { return $true }
    return $false
}

function Test-HumanGateRequired([string]$Content) { return $Content -match '(?m)^\s+required:\s*true\s*$' }

# 读取任务卡的改动范围声明（scope_paths），支持列表和行内数组两种写法。
function Get-TaskScopePaths([string]$Content) {
    $values = @()
    $match = [regex]::Match($Content, '(?m)^scope_paths:[ \t]*(\[[^\r\n]*\])?[ \t]*\r?\n?((?:[ \t]+-[ \t]*[^\r\n]*(?:\r?\n|$))*)')
    if (-not $match.Success) { return $values }
    if ($match.Groups[1].Success) {
        foreach ($item in ($match.Groups[1].Value.Trim().Trim('[').Trim(']').Split(','))) {
            $clean = $item.Trim().Trim('"').Trim("'")
            if ($clean -ne "") { $values += $clean }
        }
    }
    foreach ($line in ($match.Groups[2].Value -split '\r?\n')) {
        $item = [regex]::Match($line, '^[ \t]+-[ \t]*(.+?)[ \t]*$')
        if ($item.Success) {
            $clean = $item.Groups[1].Value.Trim().Trim('"').Trim("'")
            if ($clean -ne "") { $values += $clean }
        }
    }
    return $values
}

function Read-Task {
    $path = Resolve-TaskFile
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Task file does not exist: $path" }
    $content = Get-Content -LiteralPath $path -Raw -Encoding UTF8
    $baseCommit = ""
    $baseMatch = [regex]::Match($content, '(?m)^\s+base_commit:[ \t]*["'']?([^"''\s]+)')
    if ($baseMatch.Success) { $baseCommit = $baseMatch.Groups[1].Value }
    return [PSCustomObject]@{
        Path = $path
        Content = $content
        TaskId = Get-YamlScalar $content "task_id"
        Title = Get-YamlScalar $content "title"
        ChangeLevel = Get-YamlScalar $content "change_level"
        Status = Get-YamlScalar $content "status"
        NextAction = Get-YamlScalar $content "next_action"
        Owner = Get-YamlScalar $content "owner"
        FeatureRoot = Get-YamlScalar $content "feature_root"
        ImplementingAt = Get-YamlScalar $content "implementing_at"
        BaseCommit = $baseCommit
        ScopePaths = @(Get-TaskScopePaths $content)
        ImplementerContext = Get-YamlScalar $content "implementer_context"
        ReviewRef = Get-YamlScalar $content "review_ref"
        ReviewerContext = Get-YamlScalar $content "reviewer_context"
        ReviewCommit = Get-YamlScalar $content "review_commit"
        OriginTask = Get-YamlScalar $content "origin_task"
        OriginOpsSignal = Get-YamlScalar $content "origin_ops_signal"
        LastOpsSignal = Get-YamlScalar $content "last_ops_signal"
    }
}

function Get-NextAction([string]$Status) {
    switch ($Status) {
        "DRAFT" { return "Run route to classify and select the minimum workflow." }
        "ROUTED" { return "Create or update the Feature Spec, then run spec-ready." }
        "SPEC_READY" { return "Run check with FeatureRoot before implementation." }
        "ANALYZED" { return "Recommended: generate bloom adversarial test cases (bloom-testcase-gen) into <FeatureRoot>\test-cases.md, then run start before changing business code." }
        "READY_TO_IMPLEMENT" { return "Recommended: generate bloom adversarial test cases (bloom-testcase-gen) into <FeatureRoot>\test-cases.md, then run start before changing business code." }
        "IMPLEMENTING" { return "Run independent review (review command) for L2/L3, then run verify with tool-produced evidence or explicit Maven arguments." }
        "VERIFYING" { return "Complete verification evidence, then finish." }
        "VERIFIED" { return "Run finish to generate the delivery summary; or run test-cases to start adversarial test-case execution (interactive confirm)." }
        "TEST_EXECUTING" { return "Execute adversarial test cases per test-cases.md; report only failures; run verify when done to return to VERIFIED." }
        "FINISHED" { return "No further workflow action is required. Run ops to record post-release signals or create a follow-up task; run test-cases to start adversarial test-case execution if needed." }
        "NEEDS_HUMAN" { return "Record the human decision, then run route again." }
        "BLOCKED" { return "Resolve the blocking reason, update the task card, then run route again." }
        default { return "Inspect the task state and choose an explicit next action." }
    }
}

# ---------------- Git、证据、范围比对、验收记录 ----------------

# 执行一次 Git 调用，不抛异常；返回是否成功、输出文本和退出码。
function Invoke-Git([string]$Directory, [string[]]$GitArguments) {
    $previous = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $output = @()
    $code = 1
    try {
        $output = @(& git -C $Directory -c core.quotepath=false @GitArguments 2>$null)
        $code = $LASTEXITCODE
    } catch {
        $code = 1
    } finally {
        $ErrorActionPreference = $previous
    }
    return [PSCustomObject]@{ Ok = ($code -eq 0); Text = (@($output) -join "`n"); Code = $code }
}

function Get-CurrentCommit([string]$Directory) {
    if (-not (Test-Path -LiteralPath $Directory -PathType Container)) { return "" }
    $result = Invoke-Git $Directory @("rev-parse", "HEAD")
    if (-not $result.Ok) { return "" }
    return $result.Text.Trim()
}

$script:AllowedEvidenceKinds = @("api-probe", "maven", "feature-check", "script")

function Get-EvidenceDirectory() {
    $directory = Join-Path (Get-ProjectRoot) "status\evidence"
    if (-not (Test-Path -LiteralPath $directory)) { New-Item -ItemType Directory -Force -Path $directory | Out-Null }
    return $directory
}

# 写出带证据头的证据文件，返回文件路径。证据头只允许由脚本写入。
function New-EvidenceFile($Task, [string]$Kind, [string]$Verdict, [string[]]$Body) {
    $commit = Get-CurrentCommit (Get-ProjectRoot)
    $name = "$($Task.TaskId)-$Kind-$([DateTime]::UtcNow.ToString('yyyyMMddHHmmssfff')).md"
    $path = Join-Path (Get-EvidenceDirectory) $name
    $lines = @(
        "<!-- xueguo-evidence",
        "task_id: $($Task.TaskId)",
        "kind: $Kind",
        "verdict: $Verdict",
        "produced_at: $([DateTime]::UtcNow.ToString('o'))",
        "commit: $commit",
        "producer: xueguo.ps1 ($Kind)",
        "-->",
        ""
    ) + @($Body)
    Write-Task $path (($lines -join [Environment]::NewLine).TrimEnd() + [Environment]::NewLine)
    return $path
}

# 读取证据文件开头的证据头；没有证据头时返回 $null。
function Read-EvidenceHeader([string]$Path) {
    $lines = @(Get-Content -LiteralPath $Path -Encoding UTF8 -TotalCount 20 -ErrorAction SilentlyContinue)
    if ($lines.Count -eq 0) { return $null }
    if ($lines[0] -notmatch '^\s*<!--\s*xueguo-evidence\s*$') { return $null }
    $header = @{}
    for ($index = 1; $index -lt $lines.Count; $index++) {
        if ($lines[$index] -match '^\s*-->') { break }
        $field = [regex]::Match($lines[$index], '^\s*([a-z_]+):\s*(.*?)\s*$')
        if ($field.Success) { $header[$field.Groups[1].Value] = $field.Groups[2].Value.Trim().Trim('"').Trim("'") }
    }
    return $header
}

function Get-TimeValue([string]$Text) {
    $value = [DateTimeOffset]::MinValue
    $style = [System.Globalization.DateTimeStyles]::RoundtripKind
    $culture = [System.Globalization.CultureInfo]::InvariantCulture
    if (-not [DateTimeOffset]::TryParse($Text, $culture, $style, [ref]$value)) { return $null }
    return $value
}

# 校验一份证据文件，返回不通过的原因列表；空列表表示通过。
# TrustProduced 为真时跳过提交号和时间比对，仅用于编排器在本次调用中刚产出的证据。
function Test-EvidenceFile([string]$Path, $Task, [bool]$TrustProduced) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return @("证据文件不存在：$Path") }
    if ((Get-Item -LiteralPath $Path).Length -eq 0) { return @("证据文件为空：$Path") }
    $header = Read-EvidenceHeader $Path
    if ($null -eq $header) { return @("证据文件缺少证据头，证据必须由探针、Maven 或规格门禁脚本产出：$Path") }

    $reasons = @()
    foreach ($key in @("task_id", "kind", "verdict", "produced_at", "commit")) {
        if (-not $header.ContainsKey($key) -or [string]::IsNullOrWhiteSpace($header[$key])) { $reasons += "证据头缺少字段 $key：$Path" }
    }
    if ($reasons.Count -gt 0) { return $reasons }

    if ($header["task_id"] -ne $Task.TaskId) { $reasons += "证据的任务号不符（证据为 $($header['task_id'])，当前任务为 $($Task.TaskId)）：$Path" }
    if ($script:AllowedEvidenceKinds -notcontains $header["kind"]) { $reasons += "证据类型不允许（$($header['kind'])）：$Path" }
    if ($header["verdict"] -ne "PASS") { $reasons += "证据的结论不是通过（$($header['verdict'])）：$Path" }

    if (-not $TrustProduced) {
        if ([string]::IsNullOrWhiteSpace($Task.ImplementingAt)) {
            $reasons += "任务卡缺少进入实现的时间，请重新执行 start 后取证：$Path"
        } else {
            $produced = Get-TimeValue $header["produced_at"]
            $implemented = Get-TimeValue $Task.ImplementingAt
            if ($null -eq $produced -or $null -eq $implemented) {
                $reasons += "证据或任务卡的时间格式无法解析：$Path"
            } elseif ($produced -le $implemented) {
                $reasons += "证据的取证时间早于或等于进入实现的时间，需要重新取证：$Path"
            }
        }
        $head = Get-CurrentCommit (Get-ProjectRoot)
        if ([string]::IsNullOrWhiteSpace($head)) {
            $reasons += "无法读取当前提交号，Git 仓库不可用：$Path"
        } elseif ($header["commit"] -ne $head) {
            $reasons += "取证之后又产生了新的提交，需要重新取证（证据提交 $($header['commit'].Substring(0, 7))，当前提交 $($head.Substring(0, 7))）：$Path"
        }
    }
    return $reasons
}

# 把范围声明里的路径模式转换为正则：** 匹配多级目录，* 匹配单级，目录名同时匹配其下全部内容。
function ConvertTo-GlobRegex([string]$Pattern) {
    $normalized = $Pattern.Replace("\", "/").Trim().TrimEnd("/")
    $escaped = [regex]::Escape($normalized)
    $escaped = $escaped -replace '\\\*\\\*/', '(?:.*/)?'
    $escaped = $escaped -replace '\\\*\\\*', '.*'
    $escaped = $escaped -replace '\\\*', '[^/]*'
    return '^' + $escaped + '(?:/.*)?$'
}

# 取出基线提交之后的全部改动文件；规格文档、任务卡、状态目录和宿主会话记忆不计入。
function Get-ChangedFiles($Task) {
    $root = Get-ProjectRoot
    if ([string]::IsNullOrWhiteSpace($Task.BaseCommit)) { return [PSCustomObject]@{ Error = "任务卡未登记基线提交（repositories 下的 base_commit）"; Files = @() } }
    $repository = Invoke-Git $root @("rev-parse", "--is-inside-work-tree")
    if (-not $repository.Ok) { return [PSCustomObject]@{ Error = "当前项目目录不是可用的 Git 仓库，无法比对改动范围：$root"; Files = @() } }
    $base = Invoke-Git $root @("cat-file", "-e", "$($Task.BaseCommit)^{commit}")
    if (-not $base.Ok) { return [PSCustomObject]@{ Error = "任务卡登记的基线提交不存在：$($Task.BaseCommit)"; Files = @() } }

    $files = @()
    $tracked = Invoke-Git $root @("diff", "--name-only", $Task.BaseCommit)
    $untracked = Invoke-Git $root @("ls-files", "--others", "--exclude-standard")
    foreach ($source in @($tracked.Text, $untracked.Text)) {
        foreach ($line in ($source -split "`n")) {
            $name = $line.Trim().Replace("\", "/")
            if ($name -ne "") { $files += $name }
        }
    }
    $files = @($files | Where-Object { $_ -notmatch '^(docs/features|tasks|status|\.workbuddy)/' } | Sort-Object -Unique)
    return [PSCustomObject]@{ Error = ""; Files = $files }
}

$script:UpgradePatterns = @('(^|/)[^/]*-api(/|$)', '(^|/)dto(/|$)', '\.sql$', '-mapping\.json$', '(^|/)mq(/|$)')

# 比对实际改动与任务卡声明；返回声明问题、越界文件和需要升级的文件。
function Invoke-ScopeCheck($Task) {
    $result = [PSCustomObject]@{ DeclarationError = ""; Violations = @(); UpgradeHits = @(); Files = @() }
    $changed = Get-ChangedFiles $Task
    if ($changed.Error -ne "") { $result.DeclarationError = $changed.Error; return $result }
    $result.Files = $changed.Files
    if (@($Task.ScopePaths).Count -eq 0) {
        $result.DeclarationError = "任务卡未声明改动范围（scope_paths），请先在任务卡中登记"
        return $result
    }
    $patterns = @($Task.ScopePaths | ForEach-Object { ConvertTo-GlobRegex $_ })
    $result.Violations = @($changed.Files | Where-Object {
        $file = $_
        $matched = @($patterns | Where-Object { $file -match $_ })
        $matched.Count -eq 0
    })
    if ($Task.ChangeLevel -in @("L0", "L1")) {
        $result.UpgradeHits = @($changed.Files | Where-Object {
            $file = $_
            $matched = @($script:UpgradePatterns | Where-Object { $file -match $_ })
            $matched.Count -gt 0
        })
    }
    return $result
}

# 把任务置为 BLOCKED 并以失败结束本次调用。
function Enter-Blocked($Task, [string]$Reason, [string]$Message) {
    $content = Set-YamlScalar $Task.Content "blocked_reason" ($Reason.Replace("`r", " ").Replace("`n", " "))
    Write-Task $Task.Path (Set-TaskStatus $content "BLOCKED" (Get-NextAction "BLOCKED"))
    throw $Message
}

function Resolve-FeaturePath($Task) {
    $value = $FeatureRoot
    if ([string]::IsNullOrWhiteSpace($value)) { $value = $Task.FeatureRoot }
    if ([string]::IsNullOrWhiteSpace($value)) { throw "FeatureRoot is required (pass -FeatureRoot or set feature_root in the task card)." }
    if ([System.IO.Path]::IsPathRooted($value)) { return [System.IO.Path]::GetFullPath($value) }
    return [System.IO.Path]::GetFullPath((Join-Path (Get-ProjectRoot) $value))
}

function Get-ContextValue([string]$Text, [string]$Label) {
    $match = [regex]::Match($Text, "(?m)^\s*-\s*$Label\s*[：:]\s*(.*?)\s*$")
    if (-not $match.Success) { return "" }
    return $match.Groups[1].Value.Trim()
}

# L2/L3 的验收记录检查：每条验收标准标为通过且证据栏不为空，引用的证据必须存在且结论为通过，实现与验证上下文均已登记且不同。
function Test-AcceptanceRecord($Task, [string]$FeaturePath) {
    $specPath = Join-Path $FeaturePath "spec.md"
    $verifyPath = Join-Path $FeaturePath "verify.md"
    if (-not (Test-Path -LiteralPath $specPath -PathType Leaf)) { return @("验收检查缺少 spec.md：$FeaturePath") }
    if (-not (Test-Path -LiteralPath $verifyPath -PathType Leaf)) { return @("验收检查缺少 verify.md：$FeaturePath") }

    $reasons = @()
    $spec = Get-Content -LiteralPath $specPath -Raw -Encoding UTF8
    $verifyLines = @(Get-Content -LiteralPath $verifyPath -Encoding UTF8)
    $verifyText = $verifyLines -join "`n"
    $acceptanceIds = @([regex]::Matches($spec, "\bAC-\d+\b") | ForEach-Object { $_.Value } | Sort-Object -Unique)
    foreach ($id in $acceptanceIds) {
        $row = $verifyLines | Where-Object { $_ -match "^\|\s*$([regex]::Escape($id))\s*\|" } | Select-Object -First 1
        if ($null -eq $row) { $reasons += "验收记录缺少 $id 的回填行"; continue }
        $cells = @($row.Split('|') | ForEach-Object { $_.Trim() })
        $result = ""
        $evidence = ""
        if ($cells.Count -gt 3) { $result = $cells[3] }
        if ($cells.Count -gt 4) { $evidence = $cells[4] }
        if ($result -notmatch '^(?i:通过|PASS)$') { $reasons += "$id 未标记为通过（当前为：$result）" }
        if (Test-Placeholder $evidence) { $reasons += "$id 的证据栏为空" }
        foreach ($reference in @([regex]::Matches($evidence, '[A-Za-z0-9_\-./\\]+\.(?:md|txt|log|json|xml)') | ForEach-Object { $_.Value })) {
            if ($reference -notmatch '[/\\]') { continue }
            $referencePath = if ([System.IO.Path]::IsPathRooted($reference)) { $reference } else { Join-Path (Get-ProjectRoot) $reference }
            if (-not (Test-Path -LiteralPath $referencePath -PathType Leaf)) {
                $reasons += "$id 引用的证据文件不存在：$reference"
                continue
            }
            $header = Read-EvidenceHeader $referencePath
            if ($null -eq $header -or -not $header.ContainsKey("verdict") -or $header["verdict"] -ne "PASS") {
                $reasons += "$id 引用的证据不是工具产出的通过证据：$reference"
            }
        }
    }

    $implementer = Get-ContextValue $verifyText "实现上下文"
    $verifier = Get-ContextValue $verifyText "验证上下文"
    $implementerMissing = Test-Placeholder $implementer
    $verifierMissing = Test-Placeholder $verifier
    if ($implementerMissing) { $reasons += "验收记录未登记实现上下文" }
    if ($verifierMissing) { $reasons += "验收记录未登记验证上下文" }
    if (-not $implementerMissing -and -not $verifierMissing -and $implementer -eq $verifier) {
        $reasons += "验收记录的实现上下文与验证上下文相同，验收必须由实现之外的上下文完成"
    }
    # 上下文锚定：实现上下文以 start 登记为准，验证上下文以 review 登记的评审上下文为准，不再只信 verify.md 的自报值。
    if (Test-Placeholder $task.ImplementerContext) {
        $reasons += "任务卡未登记实现上下文（start 需要 -ContextId），无法锚定验收独立性"
    } elseif (-not $implementerMissing -and $implementer -ne $task.ImplementerContext) {
        $reasons += "验收记录中的实现上下文（$implementer）与 start 登记的实现上下文（$($task.ImplementerContext)）不一致"
    }
    if (-not (Test-Placeholder $task.ReviewerContext) -and -not $verifierMissing -and $verifier -ne $task.ReviewerContext) {
        $reasons += "验收记录中的验证上下文（$verifier）与独立评审登记的评审上下文（$($task.ReviewerContext)）不一致"
    }
    return $reasons
}

# ---------------- 独立评审门禁 ----------------

function Read-CommentEnvelope([string]$Path, [string]$Marker) {
    $lines = @(Get-Content -LiteralPath $Path -Encoding UTF8 -TotalCount 40 -ErrorAction SilentlyContinue)
    if ($lines.Count -eq 0) { return $null }
    if ($lines[0] -notmatch ("^\s*<!--\s*" + [regex]::Escape($Marker) + "\s*$")) { return $null }
    $fields = @{}
    for ($index = 1; $index -lt $lines.Count; $index++) {
        if ($lines[$index] -match '^\s*-->') { break }
        $field = [regex]::Match($lines[$index], '^\s*([a-z_]+):\s*(.*?)\s*$')
        if ($field.Success) { $fields[$field.Groups[1].Value] = $field.Groups[2].Value.Trim() }
    }
    return $fields
}

$script:ReviewRequiredFields = @("task_id", "reviewer_context", "reviewed_commit", "verdict", "findings_open", "produced_at", "reviewed_files")

function ConvertTo-ReviewedFileList([string]$Value) {
    if ([string]::IsNullOrWhiteSpace($Value)) { return @() }
    return @($Value.Split(',') | ForEach-Object { $_.Trim().Replace("\", "/") -replace '^\./', '' } | Where-Object { $_ -ne "" })
}

# 校验评审信封内容：任务号、结论、未关闭发现、上下文独立、时间、提交新鲜度、改动文件覆盖。
function Test-ReviewCore($Task, $Fields) {
    if ($null -eq $Fields) { return @("评审文件缺少 xueguo-review 头") }
    $reasons = @()
    foreach ($key in $script:ReviewRequiredFields) {
        if (-not $Fields.ContainsKey($key)) { $reasons += "评审头缺少字段 $key" }
    }
    if ($reasons.Count -gt 0) { return $reasons }
    if ($Fields["task_id"] -ne $Task.TaskId) { $reasons += "评审的任务号不符（评审为 $($Fields['task_id'])，当前任务为 $($Task.TaskId)）" }
    if ($Fields["verdict"] -ne "PASS") { $reasons += "评审结论不是通过（$($Fields['verdict'])）" }
    if ($Fields["findings_open"] -ne "0") { $reasons += "评审仍有未关闭发现（findings_open=$($Fields['findings_open'])），修正后需重新评审" }
    if (Test-Placeholder $Task.ImplementerContext) {
        $reasons += "任务卡未登记实现上下文（start 需要 -ContextId），无法证明评审独立"
    } elseif ($Fields["reviewer_context"] -eq $Task.ImplementerContext) {
        $reasons += "评审上下文与实现上下文相同（$($Fields['reviewer_context'])），评审必须由独立上下文的只读子代理完成"
    }
    if (Test-Placeholder $Fields["reviewer_context"]) { $reasons += "评审头缺少有效的 reviewer_context" }

    $produced = Get-TimeValue $Fields["produced_at"]
    $implemented = Get-TimeValue $Task.ImplementingAt
    if ($null -eq $produced) { $reasons += "评审时间格式无法解析：$($Fields['produced_at'])" }
    elseif ($null -ne $implemented -and $produced -le $implemented) { $reasons += "评审时间早于或等于进入实现的时间，需要重新评审" }

    $head = Get-CurrentCommit (Get-ProjectRoot)
    if ([string]::IsNullOrWhiteSpace($head)) {
        $reasons += "无法读取当前提交号，Git 仓库不可用"
    } elseif ($Fields["reviewed_commit"] -ne $head) {
        $reviewed = $Fields["reviewed_commit"]
        if ($reviewed.Length -gt 7) { $reviewed = $reviewed.Substring(0, 7) }
        $reasons += "评审之后又产生了新的提交（评审提交 $reviewed，当前提交 $($head.Substring(0, 7))），需要重新评审"
    }

    $changed = Get-ChangedFiles $Task
    if ($changed.Error -ne "") {
        $reasons += $changed.Error
    } else {
        $reviewedFiles = @(ConvertTo-ReviewedFileList $Fields["reviewed_files"])
        foreach ($file in $changed.Files) {
            if ($reviewedFiles -notcontains $file) { $reasons += "评审报告未覆盖改动文件：$file" }
        }
    }
    return $reasons
}

function Invoke-Review {
    $task = Read-Task
    if ($task.Status -notin @("IMPLEMENTING", "VERIFYING")) { throw "review requires IMPLEMENTING or VERIFYING; actual status: $($task.Status)" }
    if (Test-Placeholder $ReviewerContext) { throw "review requires -ReviewerContext <独立评审子代理或会话标识>。" }
    if ([string]::IsNullOrWhiteSpace($ReviewFile)) { throw "review requires -ReviewFile <评审报告路径>。" }
    $root = Get-ProjectRoot
    $reportPath = if ([System.IO.Path]::IsPathRooted($ReviewFile)) { [System.IO.Path]::GetFullPath($ReviewFile) } else { [System.IO.Path]::GetFullPath((Join-Path $root $ReviewFile)) }
    if (-not (Test-Path -LiteralPath $reportPath -PathType Leaf)) { throw "评审报告不存在：$reportPath" }
    if ((Get-Item -LiteralPath $reportPath).Length -eq 0) { throw "评审报告为空：$reportPath" }
    $fields = Read-CommentEnvelope $reportPath "xueguo-review"
    if ($null -eq $fields) { throw "评审报告缺少 xueguo-review 头：$reportPath" }

    $reasons = @()
    foreach ($key in $script:ReviewRequiredFields) {
        if (-not $fields.ContainsKey($key)) { $reasons += "评审头缺少字段 $key" }
    }
    if ($reasons.Count -eq 0) {
        if ($fields["reviewer_context"] -ne $ReviewerContext) {
            $reasons += "评审报告的 reviewer_context（$($fields['reviewer_context'])）与 -ReviewerContext（$ReviewerContext）不一致"
        }
        $reasons += @(Test-ReviewCore $task $fields)
    }
    if ($reasons.Count -gt 0) {
        $list = ($reasons | ForEach-Object { "- $_" }) -join [Environment]::NewLine
        throw "评审记录校验未通过，任务状态不变：$([Environment]::NewLine)$list"
    }

    $changed = Get-ChangedFiles $task
    $recordDir = Join-Path $root "status\reviews"
    if (-not (Test-Path -LiteralPath $recordDir)) { New-Item -ItemType Directory -Force -Path $recordDir | Out-Null }
    $recordRel = "status/reviews/$($task.TaskId)-review.md"
    $recordPath = Join-Path $root ($recordRel.Replace("/", "\"))
    $now = [DateTime]::UtcNow.ToString("o")
    $record = @(
        "<!-- xueguo-review",
        "task_id: $($task.TaskId)",
        "reviewer_context: $($fields['reviewer_context'])",
        "reviewed_commit: $($fields['reviewed_commit'])",
        "verdict: PASS",
        "findings_open: 0",
        "produced_at: $now",
        "producer: xueguo.ps1 (review)",
        "reviewed_files: $((@($changed.Files)) -join ', ')",
        "-->",
        "",
        "# 独立评审记录：$($task.TaskId)",
        "",
        "- 评审来源报告：$ReviewFile",
        "- 实现上下文：$($task.ImplementerContext)",
        "- 评审上下文：$($fields['reviewer_context'])",
        "- 被评审提交：$($fields['reviewed_commit'])",
        "- 覆盖改动文件数：$(@($changed.Files).Count)",
        ""
    )
    Write-Task $recordPath (($record -join [Environment]::NewLine) + [Environment]::NewLine)
    $content = Set-YamlScalar $task.Content "review_ref" $recordRel
    $content = Set-YamlScalar $content "reviewer_context" (Escape-Yaml $fields["reviewer_context"])
    $content = Set-YamlScalar $content "review_commit" $fields["reviewed_commit"]
    Write-Task $task.Path $content
    $script:traceEvidence = @($recordPath)
    Write-Output "Review recorded: $recordPath"
    Write-Output "Reviewer context: $($fields['reviewer_context']); reviewed commit: $($fields['reviewed_commit'])"
}

function Test-TaskReview($Task) {
    if (Test-Placeholder $Task.ReviewRef) {
        return @("任务尚未完成独立评审：请由只读子代理评审后执行 review 命令登记（任务卡缺少 review_ref）")
    }
    $root = Get-ProjectRoot
    $recordPath = if ([System.IO.Path]::IsPathRooted($Task.ReviewRef)) { $Task.ReviewRef } else { Join-Path $root ($Task.ReviewRef.Replace("/", "\")) }
    if (-not (Test-Path -LiteralPath $recordPath -PathType Leaf)) { return @("独立评审记录不存在：$($Task.ReviewRef)") }
    if ((Get-Item -LiteralPath $recordPath).Length -eq 0) { return @("独立评审记录为空：$($Task.ReviewRef)") }
    $fields = Read-CommentEnvelope $recordPath "xueguo-review"
    if ($null -eq $fields) { return @("独立评审记录缺少 xueguo-review 头：$($Task.ReviewRef)") }
    if (-not $fields.ContainsKey("producer") -or $fields["producer"] -ne "xueguo.ps1 (review)") {
        return @("独立评审记录不是由编排器 review 命令产出：$($Task.ReviewRef)")
    }
    return @(Test-ReviewCore $Task $fields)
}

# ---------------- 执行轨迹 ----------------

$script:traceWatch = [System.Diagnostics.Stopwatch]::StartNew()
$script:traceFailed = $false
$script:traceTask = ""
$script:traceBefore = ""
$script:traceAfter = ""
$script:traceVerdict = "PASS"
$script:traceReason = ""
$script:traceEvidence = @()
$script:traceHead = ""

function Write-Trace {
    if ([string]::IsNullOrWhiteSpace($script:traceTask)) { return }
    try {
        $directory = Join-Path (Get-ProjectRoot) "status\trace"
        if (-not (Test-Path -LiteralPath $directory)) { New-Item -ItemType Directory -Force -Path $directory | Out-Null }
        $entry = [ordered]@{
            ts = [DateTime]::UtcNow.ToString("o")
            command = $Command
            task_id = $script:traceTask
            status_before = $script:traceBefore
            status_after = $script:traceAfter
            verdict = $script:traceVerdict
            reason = $script:traceReason
            evidence = @($script:traceEvidence)
            head = $script:traceHead
            duration_ms = $script:traceWatch.ElapsedMilliseconds
        }
        if (-not [string]::IsNullOrWhiteSpace($Actor)) { $entry["actor"] = $Actor }
        $line = ($entry | ConvertTo-Json -Compress)
        $path = Join-Path $directory "$($script:traceTask).jsonl"
        $encoding = New-Object System.Text.UTF8Encoding($false)
        if (Test-Path -LiteralPath $path) {
            [System.IO.File]::AppendAllText($path, $line + [Environment]::NewLine, $encoding)
        } else {
            [System.IO.File]::WriteAllText($path, $line + [Environment]::NewLine, $encoding)
        }
    } catch {
        $script:traceFailed = $true
        Write-Warning "执行轨迹写入失败：$($_.Exception.Message)"
    }
}

function Show-Trace {
    $task = Read-Task
    $path = Join-Path (Get-ProjectRoot) "status\trace\$($task.TaskId).jsonl"
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        Write-Output "任务 $($task.TaskId) 没有执行轨迹记录。"
        return
    }
    $index = 0
    foreach ($line in (Get-Content -LiteralPath $path -Encoding UTF8)) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        $record = $line | ConvertFrom-Json
        $index++
        $suffix = ""
        if (-not [string]::IsNullOrWhiteSpace($record.reason)) { $suffix = "  [$($record.reason)]" }
        Write-Output ("{0}. {1}  {2}  {3} -> {4}  {5}{6}" -f $index, $record.ts, $record.command, $record.status_before, $record.status_after, $record.verdict, $suffix)
    }
}

function Show-ScopeCheck($Task) {
    $scope = Invoke-ScopeCheck $Task
    if ($scope.DeclarationError -ne "") { throw $scope.DeclarationError }
    Write-Output "任务 $($task.TaskId) 的改动文件共 $($scope.Files.Count) 个："
    $scope.Files | ForEach-Object { Write-Output "  $_" }
    if ($scope.Violations.Count -gt 0) {
        Write-Output "越出声明范围的文件："
        $scope.Violations | ForEach-Object { Write-Output "  $_" }
    }
    if ($scope.UpgradeHits.Count -gt 0) {
        Write-Output "L0/L1 任务不应改动的文件（需要升级到 L2 或 L3）："
        $scope.UpgradeHits | ForEach-Object { Write-Output "  $_" }
    }
    if ($scope.Violations.Count -eq 0 -and $scope.UpgradeHits.Count -eq 0) {
        Write-Output "范围比对通过。"
        return
    }
    $parts = @()
    if ($scope.Violations.Count -gt 0) { $parts += "$($scope.Violations.Count) 个文件越出声明范围" }
    if ($scope.UpgradeHits.Count -gt 0) { $parts += "$($scope.UpgradeHits.Count) 个文件需要升级变更级别" }
    throw "范围比对未通过：$($parts -join '；')。"
}

# ---------------- 任务命令 ----------------

function Resolve-OwnerValue {
    if (-not [string]::IsNullOrWhiteSpace($Owner)) { return $Owner }
    $configPath = Join-Path (Get-ProjectRoot) ".agent-workflow\config.yaml"
    if (Test-Path -LiteralPath $configPath -PathType Leaf) {
        $config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8
        $ownerMatch = [regex]::Match($config, '(?m)^\s*default_owner:\s*(.+?)\s*$')
        if ($ownerMatch.Success) { return $ownerMatch.Groups[1].Value.Trim().Trim('"').Trim("'") }
    }
    return ""
}

# 写出一张任务卡（new 与 ops 跟进任务共用）；ExtraFields 用于追加 origin_task 等来源字段。
function New-TaskCard([string]$IdValue, [string]$TitleValue, [string]$LevelValue, [string]$OwnerValue, [string]$Path, [string[]]$ProvidedScope, [string]$BaseCommitValue, [hashtable]$ExtraFields) {
    if (Test-Path -LiteralPath $Path) { throw "Refusing to overwrite existing task: $Path" }
    $parent = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
    $retrospective = if ($LevelValue -in @("L2", "L3")) { "true" } else { "false" }
    $scopeLines = @()
    $providedScope = @($ProvidedScope | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    if ($providedScope.Count -eq 0) {
        $scopeLines += "scope_paths: []"
    } else {
        $scopeLines += "scope_paths:"
        foreach ($pattern in $providedScope) { $scopeLines += "  - $pattern" }
    }
    $body = @"
schema_version: 2
task_id: $IdValue
title: "$(Escape-Yaml $TitleValue)"
change_level: $LevelValue
requirement_id: N/A
requirement_version: N/A
status: DRAFT
owner: "$(Escape-Yaml $OwnerValue)"
execution:
  executor: AI
  uncertainty: MEDIUM
  reason: "Workflow runner task"
  system_automation: []
  human_gate:
    required: false
    owner: null
    reason: null
repositories:
  - name: ""
    branch: ""
    base_commit: $BaseCommitValue
    changed_modules: []
$($scopeLines -join "`r`n")
scope_summary: ""
must_read: []
spec_refs: []
deliverable: ""
verification: ""
conflict_level: GREEN
dependencies: []
verification_levels: []
memory_inputs: []
retrospective_required: $retrospective
next_action: "Run route to classify and select the minimum workflow."
updated_at: "$([DateTime]::UtcNow.ToString("o"))"
"@
    if ($null -ne $ExtraFields) {
        foreach ($key in $ExtraFields.Keys) { $body = Set-YamlScalar $body $key ([string]$ExtraFields[$key]) }
    }
    Write-Task $Path $body.TrimStart()
    return $Path
}

function New-Task {
    if ([string]::IsNullOrWhiteSpace($TaskId) -or [string]::IsNullOrWhiteSpace($Title) -or [string]::IsNullOrWhiteSpace($ChangeLevel)) { throw "new requires TaskId, Title and ChangeLevel." }
    $ownerValue = Resolve-OwnerValue
    if (Test-Placeholder $ownerValue) {
        throw "任务必须登记责任人（owner，必须为人）：请传入 -Owner，或在 .agent-workflow/config.yaml 中配置 default_owner。"
    }
    $id = $TaskId -replace '^TASK-', ''
    $taskIdValue = "TASK-$id"
    $path = if ([string]::IsNullOrWhiteSpace($TaskFile)) { Join-Path (Join-Path (Get-ProjectRoot) "tasks") "$taskIdValue.yaml" } else { Resolve-TaskFile }
    $baseCommitValue = $BaseCommit
    if ([string]::IsNullOrWhiteSpace($baseCommitValue)) { $baseCommitValue = Get-CurrentCommit (Get-ProjectRoot) }
    $null = New-TaskCard $taskIdValue $Title $ChangeLevel $ownerValue $path $ScopePaths $baseCommitValue $null
    Write-Output "Created task: $path"
}

function Route-Task {
    $task = Read-Task
    if ($task.ChangeLevel -notin @("L0", "L1", "L2", "L3")) { throw "Task change_level must be L0, L1, L2 or L3." }
    if ($task.Status -notin @("DRAFT", "ROUTED", "READY_TO_IMPLEMENT", "NEEDS_HUMAN", "BLOCKED")) { throw "Task cannot be routed from status $($task.Status)." }
    if ($task.ChangeLevel -eq "L3" -and (Test-HumanGateRequired $task.Content)) {
        Write-Task $task.Path (Set-TaskStatus $task.Content "NEEDS_HUMAN" (Get-NextAction "NEEDS_HUMAN"))
        Write-Output "Task $($task.TaskId) is blocked by a required human decision."
        return
    }
    $nextStatus = if ($task.ChangeLevel -in @("L0", "L1")) { "READY_TO_IMPLEMENT" } else { "ROUTED" }
    $content = Set-TaskStatus $task.Content $nextStatus (Get-NextAction $nextStatus)
    Write-Task $task.Path $content
    Write-Output "Task $($task.TaskId) routed as $($task.ChangeLevel): $nextStatus"
    Write-Output "Next: $(Get-NextAction $nextStatus)"
}

function Show-Status {
    $task = Read-Task
    Write-Output "Task: $($task.TaskId)"
    Write-Output "Title: $($task.Title)"
    Write-Output "Change level: $($task.ChangeLevel)"
    Write-Output "Status: $($task.Status)"
    Write-Output "Next: $(Get-NextAction $task.Status)"
}

function Resolve-ImplementerContext {
    $context = $ContextId
    if ([string]::IsNullOrWhiteSpace($context)) { $context = $Actor }
    return $context
}

function Start-Task {
    $task = Read-Task
    if ($task.Status -notin @("READY_TO_IMPLEMENT", "ANALYZED")) { throw "Task must be READY_TO_IMPLEMENT or ANALYZED before start; actual status: $($task.Status)" }
    if ($task.ChangeLevel -eq "L3" -and (Test-HumanGateRequired $task.Content)) { throw "L3 task cannot start while human_gate.required is true." }
    if (Test-Placeholder $task.Owner) { throw "任务卡未登记责任人（owner，必须为人），不能开始实现。" }
    $context = Resolve-ImplementerContext
    if ($task.ChangeLevel -in @("L2", "L3") -and (Test-Placeholder $context)) {
        throw "L2/L3 任务进入实现前必须登记实现上下文：请传入 -ContextId <会话或子代理标识>（也可用 -Actor 作为上下文标识）。后续独立评审的评审上下文必须与之不同。"
    }
    $content = Set-TaskStatus $task.Content "IMPLEMENTING" (Get-NextAction "IMPLEMENTING")
    $content = Set-YamlScalar $content "implementing_at" ([DateTime]::UtcNow.ToString("o"))
    if (-not (Test-Placeholder $context)) { $content = Set-YamlScalar $content "implementer_context" (Escape-Yaml $context) }
    Write-Task $task.Path $content
    Write-Output "Task $($task.TaskId) is now IMPLEMENTING."
    if (-not (Test-Placeholder $context)) { Write-Output "Implementer context: $context" }
}

function Mark-SpecReady {
    $task = Read-Task
    if ($task.ChangeLevel -notin @("L2", "L3")) { throw "spec-ready is only required for L2/L3 tasks." }
    if ($task.Status -ne "ROUTED") { throw "Task must be ROUTED before spec-ready; actual status: $($task.Status)" }
    if ([string]::IsNullOrWhiteSpace($FeatureRoot)) { throw "FeatureRoot is required for spec-ready." }
    $featurePath = Resolve-FeaturePath $task
    if (-not (Test-Path -LiteralPath $featurePath -PathType Container)) { throw "FeatureRoot does not exist: $featurePath" }
    foreach ($name in @("spec.md", "tasks.md", "verify.md")) {
        if (-not (Test-Path -LiteralPath (Join-Path $featurePath $name) -PathType Leaf)) { throw "Feature Spec is missing $name under $featurePath" }
    }
    $content = Set-TaskStatus $task.Content "SPEC_READY" (Get-NextAction "SPEC_READY")
    $content = Set-YamlScalar $content "feature_root" $FeatureRoot
    Write-Task $task.Path $content
    Write-Output "Feature Spec files are present: $($task.TaskId) is SPEC_READY."
}

# 按项目配置 framework.skill_root 定位技能目录；缺失时探测 .cursor/skills、.claude/skills，最后回退框架仓平台包。
function Get-SkillRoot {
    $root = Get-ProjectRoot
    $configPath = Join-Path $root ".agent-workflow\config.yaml"
    if (Test-Path -LiteralPath $configPath -PathType Leaf) {
        $config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8
        $match = [regex]::Match($config, '(?m)^\s*skill_root:\s*["'']?([^\s"''#]+)')
        if ($match.Success) {
            $relative = $match.Groups[1].Value.Trim().Trim('"').Trim("'")
            if ($relative -ne "") {
                $candidate = Join-Path $root ($relative.Replace("/", "\"))
                if (Test-Path -LiteralPath $candidate -PathType Container) { return $candidate }
            }
        }
    }
    foreach ($relative in @(".cursor\skills", ".claude\skills")) {
        $candidate = Join-Path $root $relative
        if (Test-Path -LiteralPath $candidate -PathType Container) { return $candidate }
    }
    $frameworkSkills = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot "..\java-spring\.cursor\skills"))
    if (Test-Path -LiteralPath $frameworkSkills -PathType Container) { return $frameworkSkills }
    return ""
}

function Invoke-FeatureCheck($Task) {
    $root = Get-ProjectRoot
    if ([string]::IsNullOrWhiteSpace($FeatureRoot)) { throw "FeatureRoot is required for L2/L3 checks." }
    $featurePath = Resolve-FeaturePath $Task
    $skillRoot = Get-SkillRoot
    if ([string]::IsNullOrWhiteSpace($skillRoot)) {
        throw "Skills directory was not found: check framework.skill_root in .agent-workflow\config.yaml or the installed harness skills directory."
    }
    $checker = Join-Path $skillRoot "scripts\feature-check.ps1"
    if (-not (Test-Path -LiteralPath $checker -PathType Leaf)) { throw "feature-check.ps1 was not found under $skillRoot\scripts." }
    $checkArguments = @("-ExecutionPolicy", "Bypass", "-File", $checker, "-FeatureRoot", $featurePath)
    if (-not [string]::IsNullOrWhiteSpace($BaseRef)) { $checkArguments += @("-BaseRef", $BaseRef) }
    $output = @(& powershell @checkArguments)
    $checkExit = $LASTEXITCODE
    $output | ForEach-Object { Write-Output $_ }
    $verdict = if ($checkExit -eq 0) { "PASS" } else { "FAIL" }
    $body = @("# Feature Check Evidence", "", "- Feature root: $featurePath", "- Exit code: $checkExit", "", '```text') + @($output | ForEach-Object { "$_" }) + @('```')
    $evidencePath = New-EvidenceFile $Task "feature-check" $verdict $body
    Write-Output "Feature check evidence: $evidencePath"
    if ($checkExit -ne 0) { throw "Feature check failed with exit code $checkExit." }
}

function Check-Task {
    $task = Read-Task
    if ($task.ChangeLevel -in @("L0", "L1")) {
        if ($task.Status -notin @("DRAFT", "ROUTED", "READY_TO_IMPLEMENT", "IMPLEMENTING")) { throw "L0/L1 check cannot run from status $($task.Status)." }
        Write-Task $task.Path (Set-TaskStatus $task.Content "READY_TO_IMPLEMENT" (Get-NextAction "READY_TO_IMPLEMENT"))
        Write-Output "L0/L1 check passed: full Feature Spec gate is not required."
        Write-Output "Bloom step (optional for L0/L1): generate adversarial test cases with bloom-testcase-gen into <FeatureRoot>\test-cases.md before start."
        return
    }
    if ($task.Status -notin @("SPEC_READY", "IMPLEMENTING")) { throw "L2/L3 check requires SPEC_READY or IMPLEMENTING; actual status: $($task.Status)" }
    if ($task.ChangeLevel -eq "L3" -and (Test-HumanGateRequired $task.Content)) { throw "L3 check cannot continue while human_gate.required is true." }
    Invoke-FeatureCheck $task
    # check 必须幂等：SPEC_READY 通过后进入 ANALYZED；已经 IMPLEMENTING 的任务不能被降级。
    $newStatus = if ($task.Status -eq "IMPLEMENTING") { "IMPLEMENTING" } else { "ANALYZED" }
    $content = if ($task.Status -eq "IMPLEMENTING") { $task.Content } else { Set-TaskStatus $task.Content "ANALYZED" (Get-NextAction "ANALYZED") }
    if (-not [string]::IsNullOrWhiteSpace($FeatureRoot)) { $content = Set-YamlScalar $content "feature_root" $FeatureRoot }
    Write-Task $task.Path $content
    Write-Output "L2/L3 Feature check passed: task is $newStatus."
    Write-Output "Bloom step (required before finish for L2/L3): generate adversarial test cases with bloom-testcase-gen into <FeatureRoot>\test-cases.md before start."
}

# 由编排器自己执行外部命令并产出带证据头的证据文件；Maven 验证和验证脚本共用。
# 结论按退出码写入；无论成败都保留证据文件，日志只保留摘要和尾部 200 行。
function Invoke-ExternalVerification($Task, [string]$Kind, [string]$Title, [string]$DisplayCommand, [string]$WorkingDirectory, [string]$CommitDirectory, [string]$Executable, [string[]]$Arguments) {
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    Push-Location $WorkingDirectory
    $previous = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $raw = @()
    $exitCode = 1
    try {
        $raw = @(& $Executable @Arguments 2>&1)
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previous
        Pop-Location
    }
    $lines = @($raw | ForEach-Object { "$_" })
    $verdict = if ($exitCode -eq 0) { "PASS" } else { "FAIL" }
    $summary = @($lines | Where-Object { $_ -match 'Tests run:|BUILD SUCCESS|BUILD FAILURE|\[ERROR\]|PASS|FAIL' } | Select-Object -First 50)
    $tail = @($lines | Select-Object -Last 200)
    $commit = Get-CurrentCommit $CommitDirectory
    $name = "$($Task.TaskId)-$Kind-$([DateTime]::UtcNow.ToString('yyyyMMddHHmmssfff')).md"
    $path = Join-Path (Get-EvidenceDirectory) $name
    $header = @(
        "<!-- xueguo-evidence",
        "task_id: $($Task.TaskId)",
        "kind: $Kind",
        "verdict: $verdict",
        "produced_at: $([DateTime]::UtcNow.ToString('o'))",
        "commit: $commit",
        "producer: xueguo.ps1 ($Kind)",
        "-->",
        "",
        "# $Title",
        "",
        "- Working directory: $WorkingDirectory",
        "- Command: $DisplayCommand",
        "- Exit code: $exitCode",
        "- Duration ms: $($watch.ElapsedMilliseconds)",
        "",
        "## 结果摘要",
        "",
        '```text'
    )
    $footer = @('```', "", "## 日志尾部（最多 200 行）", "", '```text')
    $body = $header + $summary + $footer + $tail + @('```')
    Write-Task $path (($body -join [Environment]::NewLine).TrimEnd() + [Environment]::NewLine)
    Write-Output "$Kind evidence: $path (exit code $exitCode)"
    return [PSCustomObject]@{ Path = $path; ExitCode = $exitCode }
}

function Invoke-MavenVerification($Task) {
    if ([string]::IsNullOrWhiteSpace($RepositoryPath)) { return $null }
    $repo = [System.IO.Path]::GetFullPath($RepositoryPath)
    if (-not (Test-Path -LiteralPath $repo -PathType Container)) { throw "RepositoryPath does not exist: $repo" }
    if ($MavenArgs.Count -eq 0) { throw "MavenArgs is required when RepositoryPath is supplied." }
    return (Invoke-ExternalVerification $Task "maven" "Maven Evidence" "mvn $($MavenArgs -join ' ')" $repo $repo "mvn" @($MavenArgs))
}

# 执行一份验证脚本（如验收冒烟脚本）并取证：脚本位于项目内，退出码为 0 才算通过。
function Invoke-ScriptVerification($Task) {
    if ([string]::IsNullOrWhiteSpace($ScriptPath)) { return $null }
    $root = Get-ProjectRoot
    $script = if ([System.IO.Path]::IsPathRooted($ScriptPath)) { [System.IO.Path]::GetFullPath($ScriptPath) } else { [System.IO.Path]::GetFullPath((Join-Path $root $ScriptPath)) }
    if (-not (Test-Path -LiteralPath $script -PathType Leaf)) { throw "ScriptPath does not exist: $script" }
    $scriptArguments = @("-ExecutionPolicy", "Bypass", "-File", $script)
    return (Invoke-ExternalVerification $Task "script" "Script Evidence" "powershell $($scriptArguments -join ' ')" $root $root "powershell" $scriptArguments)
}

function Get-RelativePath([string]$Base, [string]$Path) {
    $baseFull = [System.IO.Path]::GetFullPath($Base).TrimEnd('\', '/')
    $pathFull = [System.IO.Path]::GetFullPath($Path)
    if ($pathFull.StartsWith($baseFull + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)) {
        return $pathFull.Substring($baseFull.Length + 1).Replace("\", "/")
    }
    return $pathFull
}

function Verify-Task {
    $task = Read-Task
    if ($task.Status -notin @("IMPLEMENTING", "VERIFYING", "TEST_EXECUTING")) { throw "Task must be IMPLEMENTING or VERIFYING before verify; actual status: $($task.Status)" }

    # 1. 范围比对：声明缺失则拒绝且状态不变；越界或需要升级则进入 BLOCKED。
    $scope = Invoke-ScopeCheck $task
    if ($scope.DeclarationError -ne "") { throw $scope.DeclarationError }
    if ($scope.Violations.Count -gt 0) {
        $list = ($scope.Violations | ForEach-Object { "- $_" }) -join [Environment]::NewLine
        $reason = "改动越出任务卡声明的范围：$($scope.Violations.Count) 个文件"
        Enter-Blocked $task $reason "改动越出任务卡声明的范围，任务已进入 BLOCKED。扩大 scope_paths 后执行 route 重新路由：$([Environment]::NewLine)$list"
    }
    if ($scope.UpgradeHits.Count -gt 0) {
        $list = ($scope.UpgradeHits | ForEach-Object { "- $_" }) -join [Environment]::NewLine
        $reason = "L0/L1 任务改到了契约、SQL、ES 或 MQ 相关文件，需要升级变更级别"
        Enter-Blocked $task $reason "L0/L1 任务改到了契约、SQL、ES 或 MQ 相关文件，任务已进入 BLOCKED。请在任务卡中把变更级别升级到 L2 或 L3 后执行 route 重新路由：$([Environment]::NewLine)$list"
    }

    # 2. 证据校验：Maven 模式或验证脚本模式由编排器自己执行并取证，否则校验调用方提供的工具证据。
    $evidencePaths = @()
    $run = $null
    if (-not [string]::IsNullOrWhiteSpace($RepositoryPath)) {
        $run = Invoke-MavenVerification $task
    } elseif (-not [string]::IsNullOrWhiteSpace($ScriptPath)) {
        $run = Invoke-ScriptVerification $task
    }
    if ($null -ne $run) {
        $evidencePaths += $run.Path
        if ($run.ExitCode -ne 0) { throw "Verification command failed with exit code $($run.ExitCode); evidence: $($run.Path)" }
    } else {
        $provided = @($Evidence | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        if ($provided.Count -eq 0) { throw "Provide tool-produced Evidence files or RepositoryPath with MavenArgs for verification." }
        $failures = @()
        foreach ($item in $provided) {
            $evidencePath = if ([System.IO.Path]::IsPathRooted($item)) { $item } else { Join-Path (Get-ProjectRoot) $item }
            $evidencePaths += $evidencePath
            $failures += @(Test-EvidenceFile $evidencePath $task $false)
        }
        if ($failures.Count -gt 0) {
            $list = ($failures | ForEach-Object { "- $_" }) -join [Environment]::NewLine
            throw "证据校验未通过，任务状态不变：$([Environment]::NewLine)$list"
        }
    }

    # 3. L2/L3 验收记录与独立评审检查：上下文锚定到 start/review 登记值，且必须有编排器产出的评审记录。
    if ($task.ChangeLevel -in @("L2", "L3")) {
        $gateReasons = @()
        $gateReasons += @(Test-AcceptanceRecord $task (Resolve-FeaturePath $task))
        $gateReasons += @(Test-TaskReview $task)
        if ($gateReasons.Count -gt 0) {
            $list = ($gateReasons | ForEach-Object { "- $_" }) -join [Environment]::NewLine
            throw "验收记录与独立评审检查未通过，任务状态不变：$([Environment]::NewLine)$list"
        }
    }

    $script:traceEvidence = $evidencePaths
    $relative = @($evidencePaths | ForEach-Object { Get-RelativePath (Get-ProjectRoot) $_ })
    $content = Set-YamlScalar $task.Content "verification" ($relative -join "; ")
    Write-Task $task.Path (Set-TaskStatus $content "VERIFIED" (Get-NextAction "VERIFIED"))
    Write-Output "Verification passed: $($task.TaskId) is VERIFIED."
}

function Finish-Task {
    $task = Read-Task
    if ($task.Status -ne "VERIFIED") { throw "Task must be VERIFIED before finish; actual status: $($task.Status)" }
    if ($task.ChangeLevel -in @("L2", "L3")) {
        $featurePath = Resolve-FeaturePath $task
        $testCasePath = Join-Path $featurePath "test-cases.md"
        if (-not (Test-Path -LiteralPath $testCasePath -PathType Leaf)) {
            throw "L2/L3 任务收尾前需要布隆用例及其执行结果：缺少 $testCasePath。先用 bloom-testcase-gen 生成用例，执行后回填执行结果。"
        }
        $testCases = Get-Content -LiteralPath $testCasePath -Raw -Encoding UTF8
        if ($testCases -notmatch '(?im)^#{1,3}\s*执行结果') {
            throw "L2/L3 任务收尾前需要布隆用例的执行结果：$testCasePath 中没有「执行结果」章节。执行用例后回填结果后再执行 finish。"
        }
    }
    $statusDir = Join-Path (Get-ProjectRoot) "status"
    if (-not (Test-Path -LiteralPath $statusDir)) { New-Item -ItemType Directory -Force -Path $statusDir | Out-Null }
    $reportPath = Join-Path $statusDir "$($task.TaskId)-finish.md"
    $originLines = @()
    if (-not (Test-Placeholder $task.OriginTask)) { $originLines += "- Origin task: $($task.OriginTask)" }
    if (-not (Test-Placeholder $task.OriginOpsSignal)) { $originLines += "- Origin ops signal: $($task.OriginOpsSignal)" }
    $originBlock = ""
    if ($originLines.Count -gt 0) { $originBlock = ("`n## Origin (operations loop)`n`n" + ($originLines -join "`n") + "`n") }
    $report = @"
# Finish: $($task.TaskId)

- Title: $($task.Title)
- Change level: $($task.ChangeLevel)
- Generated at: $([DateTime]::UtcNow.ToString("o"))

## Delivery gate

The workflow runner observed a VERIFIED task state. Review changed files and remaining risks before release.
$originBlock
## Evidence and trace

- Evidence: $(Get-YamlScalar $task.Content "verification")
- Trace: status/trace/$($task.TaskId).jsonl
"@
    Write-Task $reportPath $report.TrimStart()
    Write-Task $task.Path (Set-TaskStatus $task.Content "FINISHED" (Get-NextAction "FINISHED"))
    Write-Output "Task finished: $($task.TaskId)"
    Write-Output "Delivery report: $reportPath"
}

# 运营回环：从 FINISHED 任务登记上线后的反馈/告警信号，可创建带 origin 字段的跟进任务回到正常流程。
function Invoke-Ops {
    $task = Read-Task
    if ($task.Status -ne "FINISHED") { throw "ops 只接受 FINISHED 任务：先完成 finish，再登记上线后的反馈信号（当前状态：$($task.Status)）。" }
    if (Test-Placeholder $Summary) { throw "ops 需要 -Summary <上线后的反馈或告警摘要>。" }
    $root = Get-ProjectRoot
    $opsDir = Join-Path $root "status\ops"
    if (-not (Test-Path -LiteralPath $opsDir)) { New-Item -ItemType Directory -Force -Path $opsDir | Out-Null }
    $opsPath = Join-Path $opsDir "$($task.TaskId)-ops.md"
    $existingText = ""
    if (Test-Path -LiteralPath $opsPath -PathType Leaf) { $existingText = Get-Content -LiteralPath $opsPath -Raw -Encoding UTF8 }
    $idPart = $task.TaskId -replace '^TASK-', ''
    $seq = @([regex]::Matches($existingText, "(?m)^##\s+OPS-$([regex]::Escape($idPart))-\d+")).Count + 1
    $signalId = "OPS-$idPart-$('{0:D2}' -f $seq)"

    $createdFollowup = ""
    if (-not [string]::IsNullOrWhiteSpace($FollowupTaskId)) {
        $followup = "TASK-" + ($FollowupTaskId -replace '^TASK-', '')
        if ($followup -eq $task.TaskId) { throw "跟进任务号不能与来源任务相同：$followup" }
        $followupPath = Join-Path (Join-Path $root "tasks") "$followup.yaml"
        if (Test-Path -LiteralPath $followupPath -PathType Leaf) { throw "Refusing to overwrite existing task: $followupPath" }
        $ownerValue = Resolve-OwnerValue
        if (Test-Placeholder $ownerValue) {
            throw "跟进任务必须登记责任人：请传入 -Owner，或在 .agent-workflow/config.yaml 中配置 default_owner。"
        }
        $levelValue = $ChangeLevel
        if ([string]::IsNullOrWhiteSpace($levelValue)) { $levelValue = $task.ChangeLevel }
        $followTitle = $Title
        if ([string]::IsNullOrWhiteSpace($followTitle)) { $followTitle = "跟进 $signalId：$Summary" }
        $followScope = @($ScopePaths | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        if ($followScope.Count -eq 0) { $followScope = @($task.ScopePaths) }
        $followBase = $BaseCommit
        if ([string]::IsNullOrWhiteSpace($followBase)) { $followBase = Get-CurrentCommit $root }
        $extras = @{ origin_task = $task.TaskId; origin_ops_signal = $signalId }
        $null = New-TaskCard $followup $followTitle $levelValue $ownerValue $followupPath $followScope $followBase $extras
        $createdFollowup = $followup
    }

    $disposition = if ($createdFollowup -ne "") { "followup_task" } else { "recorded" }
    $cleanSummary = $Summary.Replace("`r", " ").Replace("`n", " ")
    $block = @(
        "## $signalId",
        "",
        "- severity: $Severity",
        "- source: $Source",
        "- recorded_at: $([DateTime]::UtcNow.ToString('o'))",
        "- head_commit: $(Get-CurrentCommit $root)",
        "- origin_task: $($task.TaskId)",
        "- disposition: $disposition",
        "- followup_task: $(if ($createdFollowup -ne '') { $createdFollowup } else { 'none' })",
        "- summary: $cleanSummary",
        ""
    )
    $newline = [Environment]::NewLine
    if (Test-Path -LiteralPath $opsPath -PathType Leaf) {
        $encoding = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::AppendAllText($opsPath, ($newline + ($block -join $newline)), $encoding)
    } else {
        Write-Task $opsPath ((("# Ops Signals: $($task.TaskId)" + $newline + $newline) + ($block -join $newline)))
    }
    $content = Set-YamlScalar $task.Content "last_ops_signal" $signalId
    Write-Task $task.Path $content
    $script:traceEvidence = @($opsPath)
    Write-Output "Ops signal recorded: $signalId -> $opsPath"
    if ($createdFollowup -ne "") {
        Write-Output "Follow-up task created: $createdFollowup (DRAFT; run route to start the next cycle)"
    } else {
        Write-Output "No follow-up task requested; signal kept on the finished task."
    }
}

function Invoke-TestCases {
    $task = Read-Task
    if ($task.Status -notin @("VERIFIED", "FINISHED")) { throw "Task must be VERIFIED or FINISHED before test-cases; actual status: $($task.Status)" }
    Write-Output "About to start adversarial test-case execution for $($task.TaskId) (status $($task.Status))."
    Write-Output "Scope: run test cases per test-cases.md (or the feature test-case file); report only failures; fix and re-verify."
    if (-not $Auto) {
        # 交互模式：人工确认后发起；非交互场景（会话沟通发起/Bot 自动化）使用 -Auto 跳过询问
        $answer = Read-Host "Start test-case execution? (y/n)"
        if ($answer -notmatch '^(y|yes)$') { Write-Output "Cancelled. No state change."; return }
    }
    Write-Task $task.Path (Set-TaskStatus $task.Content "TEST_EXECUTING" (Get-NextAction "TEST_EXECUTING"))
    Write-Output "Task $($task.TaskId) is now TEST_EXECUTING."
    Write-Output "Execute the test cases and report only failures; when done, run verify with evidence to return to VERIFIED (then finish again if needed)."
}

function Invoke-Advance {
    for ($step = 0; $step -lt 10; $step++) {
        $task = Read-Task
        $status = $task.Status
        if ($status -eq "DRAFT") { Route-Task; continue }
        if ($status -eq "ROUTED") {
            if ($task.ChangeLevel -in @("L2", "L3")) { Mark-SpecReady } else { Check-Task }
            continue
        }
        if ($status -eq "SPEC_READY") { Check-Task; continue }
        if ($status -in @("READY_TO_IMPLEMENT", "ANALYZED")) {
            Start-Task
            Write-Output "Advance stopped at IMPLEMENTING: complete the implementation, then run advance again."
            return
        }
        if ($status -eq "IMPLEMENTING") {
            $hasMaven = (-not [string]::IsNullOrWhiteSpace($RepositoryPath)) -and ($MavenArgs.Count -gt 0)
            $hasScript = -not [string]::IsNullOrWhiteSpace($ScriptPath)
            $hasEvidence = @($Evidence | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }).Count -gt 0
            if ($hasMaven -or $hasScript -or $hasEvidence) { Verify-Task; continue }
            Write-Output "Advance stopped at IMPLEMENTING: finish the implementation first."
            if ($task.ChangeLevel -in @("L2", "L3")) {
                Write-Output "For L2/L3, run an independent read-only reviewer subagent, then record it with: -Command review -ReviewerContext <id> -ReviewFile <report>."
            }
            Write-Output "For verification, run advance again with tool-produced evidence in -Evidence <file>, -RepositoryPath <repo> -MavenArgs @(...), or -ScriptPath <verification script>."
            return
        }
        if ($status -eq "VERIFYING") { Verify-Task; continue }
        if ($status -eq "VERIFIED") {
            Finish-Task
            Write-Output "Tip: run test-cases to start adversarial test-case execution (D-9 bloom mode) when needed."
            return
        }
        if ($status -eq "FINISHED") { Write-Output "Task $($task.TaskId) is already FINISHED."; return }
        if ($status -in @("NEEDS_HUMAN", "BLOCKED")) {
            Write-Output "Task $($task.TaskId) is ${status}: $(Get-NextAction $status)"
            return
        }
        throw "Advance cannot proceed from status $status."
    }
    throw "Advance exceeded the maximum number of state transitions; inspect the task with -Command status."
}

# ---------------- 统一出口：每次调用写一行执行轨迹，被拒绝的调用也记录 ----------------

try {
    $headResult = Invoke-Git (Get-ProjectRoot) @("rev-parse", "--short", "HEAD")
    if ($headResult.Ok) { $script:traceHead = $headResult.Text.Trim() }
} catch {
    $script:traceHead = ""
}

try {
    if (-not [string]::IsNullOrWhiteSpace($TaskFile)) {
        $existingPath = Resolve-TaskFile
        if (Test-Path -LiteralPath $existingPath -PathType Leaf) {
            $existingContent = Get-Content -LiteralPath $existingPath -Raw -Encoding UTF8
            $script:traceTask = Get-YamlScalar $existingContent "task_id"
            $script:traceBefore = Get-YamlScalar $existingContent "status"
        }
    }
} catch {
    $script:traceTask = ""
    $script:traceBefore = ""
}
if ([string]::IsNullOrWhiteSpace($script:traceTask) -and -not [string]::IsNullOrWhiteSpace($TaskId)) {
    $script:traceTask = "TASK-$($TaskId -replace '^TASK-', '')"
}

$caughtError = $null
try {
    switch ($Command) {
        "new" { New-Task }
        "route" { Route-Task }
        "next" { Show-Status }
        "status" { Show-Status }
        "spec-ready" { Mark-SpecReady }
        "check" { Check-Task }
        "start" { Start-Task }
        "verify" { Verify-Task }
        "finish" { Finish-Task }
        "advance" { Invoke-Advance }
        "test-cases" { Invoke-TestCases }
        "scope-check" { Show-ScopeCheck (Read-Task) }
        "trace" { Show-Trace }
        "review" { Invoke-Review }
        "ops" { Invoke-Ops }
    }
} catch {
    $caughtError = $_
    $script:traceVerdict = "FAIL"
    $script:traceReason = $_.Exception.Message
}

try {
    if (-not [string]::IsNullOrWhiteSpace($script:traceTask)) {
        $afterPath = if ([string]::IsNullOrWhiteSpace($TaskFile)) { Join-Path (Join-Path (Get-ProjectRoot) "tasks") "$($script:traceTask).yaml" } else { Resolve-TaskFile }
        if (Test-Path -LiteralPath $afterPath -PathType Leaf) {
            $script:traceAfter = Get-YamlScalar (Get-Content -LiteralPath $afterPath -Raw -Encoding UTF8) "status"
        }
    }
} catch {
    $script:traceAfter = $script:traceBefore
}
Write-Trace

if ($null -ne $caughtError) { throw $caughtError }
if ($script:traceFailed) {
    Write-Output "执行轨迹未能写入，本次调用以失败结束，请检查 status 目录的写权限。"
    exit 1
}
