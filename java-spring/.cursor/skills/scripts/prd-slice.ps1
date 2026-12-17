param(
    [Parameter(Mandatory = $true)] [string]$FeatureRoot,
    [string]$PrdPath = "",
    [int]$MaxTokens = 0,
    [switch]$Force
)

# PRD 机械切片脚本：按语义边界贪心装箱，把 PRD 原文切成不超过 token 预算的段，
# 生成 slice-inventory.md 索引与 slices/SL-xxx.md 逐字原文段文件。
# 切分是确定性机械操作，禁止模型手工切分或改写切片原文；抽取阶段按段顺序读取。
# token 预算：-MaxTokens 优先，其次向上查找 .agent-workflow/config.yaml 的 prd_slice_max_tokens，缺省 6000。

$ErrorActionPreference = "Stop"
$root = [System.IO.Path]::GetFullPath($FeatureRoot)
if (-not (Test-Path -LiteralPath $root -PathType Container)) {
    throw "Feature directory does not exist: $root"
}

$sliceInventoryPath = Join-Path $root "slice-inventory.md"
$slicesDir = Join-Path $root "slices"
if ((Test-Path -LiteralPath $sliceInventoryPath) -or (Test-Path -LiteralPath $slicesDir)) {
    if (-not $Force) {
        throw "Slice inventory already exists; pass -Force to regenerate (existing slice status and FR assignments will be reset)."
    }
}

# 定位 PRD：显式 -PrdPath 优先，否则取特性目录下唯一的 prd*.md。
# 多份并存（如 prd-v1.0.md 与 prd-v1.3.md）时拒绝自动挑选，避免静默切到旧版本。
$prdFile = ""
if (-not [string]::IsNullOrWhiteSpace($PrdPath)) {
    $prdFile = [System.IO.Path]::GetFullPath($PrdPath)
} else {
    $candidates = @(Get-ChildItem -LiteralPath $root -File -Filter "prd*.md" | Sort-Object Name)
    if ($candidates.Count -gt 1) {
        $candidateNames = ($candidates | ForEach-Object { $_.Name }) -join ", "
        throw "Multiple PRD candidates found in feature directory ($candidateNames); pass -PrdPath to choose the current version explicitly."
    }
    if ($candidates.Count -eq 1) { $prdFile = $candidates[0].FullName }
}
if ([string]::IsNullOrWhiteSpace($prdFile) -or -not (Test-Path -LiteralPath $prdFile -PathType Leaf)) {
    throw "PRD file not found; archive the PRD into the feature directory (prd*.md) or pass -PrdPath."
}

# 解析 token 预算。
$maxTokens = $MaxTokens
if ($maxTokens -le 0) {
    $dir = $root
    while ($true) {
        $configCandidate = Join-Path $dir ".agent-workflow\config.yaml"
        if (Test-Path -LiteralPath $configCandidate -PathType Leaf) {
            $configText = Get-Content -LiteralPath $configCandidate -Raw -Encoding UTF8
            $configMatch = [regex]::Match($configText, '(?m)^\s*prd_slice_max_tokens:\s*(\d+)\s*$')
            if ($configMatch.Success) { $maxTokens = [int]$configMatch.Groups[1].Value }
            break
        }
        $parent = Split-Path -Parent $dir
        if ([string]::IsNullOrEmpty($parent) -or $parent -eq $dir) { break }
        $dir = $parent
    }
}
if ($maxTokens -le 0) { $maxTokens = 6000 }
if ($maxTokens -lt 500) { throw "prd_slice_max_tokens must be at least 500 tokens to avoid unusable fragments." }

function Get-EstimatedTokens([string]$Text) {
    # 保守估算：中日韩字符每字约 1.5 token，其余非空白字符每 4 字符约 1 token，整体上浮 10% 余量。
    if ([string]::IsNullOrEmpty($Text)) { return 0 }
    $cjk = [regex]::Matches($Text, "[\p{IsCJKUnifiedIdeographs}\p{IsCJKSymbolsandPunctuation}\p{IsHalfwidthandFullwidthForms}]").Count
    $rest = [regex]::Matches($Text, "\S").Count - $cjk
    if ($rest -lt 0) { $rest = 0 }
    return [int][math]::Ceiling(($cjk * 1.5 + $rest / 4.0) * 1.1)
}

function Get-LinesToken([object[]]$LineEntries) {
    $text = ($LineEntries | ForEach-Object { [string]$_.Text }) -join "`n"
    return Get-EstimatedTokens $text
}

$lines = @(Get-Content -LiteralPath $prdFile -Encoding UTF8)
$totalLines = $lines.Count
if ($totalLines -eq 0 -or ([string]::IsNullOrWhiteSpace(($lines -join "")))) {
    throw "PRD file is empty: $prdFile"
}

# 第一步：按标题行把全文分成节；节内保留标题行原文，保证切片逐字覆盖全文。
# 代码围栏（``` / ~~~）内的行不识别为标题，避免把代码注释当成章节标题切断语义边界。
$sections = @()
$sectionTitle = "(前言)"
$sectionLines = New-Object System.Collections.Generic.List[object]
$inFence = $false
for ($i = 0; $i -lt $totalLines; $i++) {
    $line = $lines[$i]
    $trimLine = ([string]$line).TrimStart()
    $isHeading = $false
    if ($inFence) {
        if ($trimLine -match '^(`{3,}|~{3,})\s*$') { $inFence = $false }
    } elseif ($trimLine -match '^(`{3,}|~{3,})') {
        $inFence = $true
    } elseif ($line -match '^\s*#{1,6}\s+\S') {
        $isHeading = $true
    }
    if ($isHeading) {
        if ($sectionLines.Count -gt 0) {
            $sections += ,@{ Title = $sectionTitle; Lines = $sectionLines.ToArray(); SectionId = $sections.Count }
        }
        $sectionTitle = ($line -replace '^\s*#{1,6}\s+', '').Trim()
        $sectionLines = New-Object System.Collections.Generic.List[object]
    }
    [void]$sectionLines.Add(@{ Text = $line; No = $i })
}
if ($sectionLines.Count -gt 0) {
    $sections += ,@{ Title = $sectionTitle; Lines = $sectionLines.ToArray(); SectionId = $sections.Count }
}

# 粘贴的纯文本（整篇没有任何 Markdown 标题）兜底：用首行非空文本作为文档标题，
# 避免所有切片的章节路径都是"(前言)（续 n）"。
if ($sections.Count -eq 1 -and $sections[0].Title -eq "(前言)") {
    $firstTextLine = @($lines | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) }) | Select-Object -First 1
    if ($null -ne $firstTextLine) {
        $fallbackTitle = ([string]$firstTextLine).Trim() -replace '\|', '/'
        if ($fallbackTitle.Length -gt 40) { $fallbackTitle = $fallbackTitle.Substring(0, 40) + "…" }
        if (-not [string]::IsNullOrWhiteSpace($fallbackTitle)) { $sections[0].Title = $fallbackTitle }
    }
}

# 第二步：把每节展开为可装箱的最小单元。
# 节能整装则一个单元；装不下按空行切段；单段仍超限按行硬切。单元内保留行号以便追溯起止行。
$allUnits = @()
foreach ($section in $sections) {
    if ((Get-LinesToken $section.Lines) -le $maxTokens) {
        $allUnits += ,@{ Title = $section.Title; Lines = $section.Lines; SectionId = $section.SectionId }
        continue
    }
    $paragraphs = @()
    $paraLines = New-Object System.Collections.Generic.List[object]
    foreach ($entry in $section.Lines) {
        [void]$paraLines.Add($entry)
        if ([string]::IsNullOrWhiteSpace([string]$entry.Text)) {
            $paragraphs += ,@($paraLines.ToArray())
            $paraLines = New-Object System.Collections.Generic.List[object]
        }
    }
    if ($paraLines.Count -gt 0) { $paragraphs += ,@($paraLines.ToArray()) }

    $pending = New-Object System.Collections.Generic.List[object]
    $pendingTokens = 0
    foreach ($paragraph in $paragraphs) {
        $paraTokens = Get-LinesToken $paragraph
        if ($paraTokens -gt $maxTokens) {
            # 段落自身超限：先落袋已累积内容，再按行硬切该段落。
            if ($pending.Count -gt 0) {
                $allUnits += ,@{ Title = $section.Title; Lines = $pending.ToArray(); SectionId = $section.SectionId }
                $pending = New-Object System.Collections.Generic.List[object]
                $pendingTokens = 0
            }
            foreach ($entry in $paragraph) {
                $entryTokens = Get-EstimatedTokens ([string]$entry.Text)
                if ($pending.Count -gt 0 -and ($pendingTokens + $entryTokens) -gt $maxTokens) {
                    $allUnits += ,@{ Title = $section.Title; Lines = $pending.ToArray(); SectionId = $section.SectionId }
                    $pending = New-Object System.Collections.Generic.List[object]
                    $pendingTokens = 0
                }
                $pending.Add($entry)
                $pendingTokens += $entryTokens
            }
            continue
        }
        if ($pending.Count -gt 0 -and ($pendingTokens + $paraTokens) -gt $maxTokens) {
            $allUnits += ,@{ Title = $section.Title; Lines = $pending.ToArray(); SectionId = $section.SectionId }
            $pending = New-Object System.Collections.Generic.List[object]
            $pendingTokens = 0
        }
        foreach ($entry in $paragraph) { $pending.Add($entry) }
        $pendingTokens += $paraTokens
    }
    if ($pending.Count -gt 0) {
        $allUnits += ,@{ Title = $section.Title; Lines = $pending.ToArray(); SectionId = $section.SectionId }
    }
}

# 第三步：贪心装箱——按顺序累积单元，达到预算即封段。硬切单元自身不超过预算，装箱必然可终止。
$slices = @()
$currentUnits = New-Object System.Collections.Generic.List[object]
$currentTokens = 0
foreach ($unit in $allUnits) {
    $unitTokens = Get-LinesToken $unit.Lines
    if ($currentUnits.Count -gt 0 -and ($currentTokens + $unitTokens) -gt $maxTokens) {
        $slices += ,@($currentUnits.ToArray())
        $currentUnits = New-Object System.Collections.Generic.List[object]
        $currentTokens = 0
    }
    [void]$currentUnits.Add($unit)
    $currentTokens += $unitTokens
}
if ($currentUnits.Count -gt 0) { $slices += ,@($currentUnits.ToArray()) }
if ($slices.Count -eq 0) { throw "PRD produced no slices; file may be unreadable: $prdFile" }

# 第四步：写出切片文件与索引。切片原文逐字保留；首段无接上文，其余段落头部附前段末尾至多 3 行非空原文。
if (Test-Path -LiteralPath $slicesDir) { Remove-Item -LiteralPath $slicesDir -Recurse -Force -Confirm:$false }
New-Item -ItemType Directory -Force -Path $slicesDir | Out-Null

$utf8Bom = New-Object System.Text.UTF8Encoding($true)
$generatedAt = [DateTime]::Now.ToString("yyyy-MM-dd HH:mm:ss")
$rootPrefix = $root.TrimEnd('\', '/') + "\"
if ([System.IO.Path]::GetFullPath($prdFile).StartsWith($rootPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
    $sourceName = [System.IO.Path]::GetFullPath($prdFile).Substring($rootPrefix.Length)
} else {
    $sourceName = $prdFile
}

$indexRows = @()
$previousTail = @()
$lastSectionId = -1
$sectionPart = @{}
$totalEstimated = 0

for ($s = 0; $s -lt $slices.Count; $s++) {
    $sliceUnits = $slices[$s]
    $sliceCounter = $s + 1
    $sliceId = "SL-" + $sliceCounter.ToString("000")
    $firstUnit = $sliceUnits[0]
    $lastUnit = $sliceUnits[$sliceUnits.Count - 1]
    $startLine = $firstUnit.Lines[0].No + 1
    $endLine = $lastUnit.Lines[$lastUnit.Lines.Count - 1].No + 1
    $sliceText = ($sliceUnits | ForEach-Object { ($_.Lines | ForEach-Object { [string]$_.Text }) -join "`n" }) -join "`n"
    $estimated = Get-EstimatedTokens $sliceText
    $totalEstimated += $estimated

    # 章节路径：切片覆盖的节标题按出现顺序去重拼接；同节续段追加（续 n）。
    $isContinuation = ($firstUnit.SectionId -eq $lastSectionId)
    if ($isContinuation) {
        if (-not $sectionPart.ContainsKey($firstUnit.SectionId)) { $sectionPart[$firstUnit.SectionId] = 1 }
        $sectionPart[$firstUnit.SectionId] = $sectionPart[$firstUnit.SectionId] + 1
    }
    $seenTitles = @{}
    $titleParts = @()
    foreach ($unit in $sliceUnits) {
        if (-not $seenTitles.ContainsKey($unit.Title)) {
            $seenTitles[$unit.Title] = $true
            $titleParts += $unit.Title
        }
    }
    if ($titleParts.Count -gt 3) {
        $chapterPath = (($titleParts | Select-Object -First 3) -join " / ") + " 等"
    } else {
        $chapterPath = $titleParts -join " / "
    }
    if ($isContinuation) {
        $chapterPath = $firstUnit.Title + "（续 " + $sectionPart[$firstUnit.SectionId] + "）"
    }
    $lastSectionId = $lastUnit.SectionId

    $contentLines = @()
    $contentLines += "<!-- xueguo-slice"
    $contentLines += "slice_id: $sliceId"
    $contentLines += "source: $sourceName"
    $contentLines += "lines: $startLine-$endLine"
    $contentLines += "estimated_tokens: $estimated"
    $contentLines += "generated_at: $generatedAt"
    $contentLines += "-->"
    $contentLines += ""
    $contentLines += "# $sliceId · $chapterPath"
    $contentLines += ""
    if ($previousTail.Count -gt 0) {
        $contentLines += "> 接上文（仅用于理解语境，禁止作为 FR 抽取来源）："
        foreach ($tailLine in $previousTail) { $contentLines += "> $tailLine" }
        $contentLines += ""
    }
    $contentLines += "## 原文（逐字保留）"
    $contentLines += ""
    foreach ($entryLine in ($sliceUnits | ForEach-Object { $_.Lines } | ForEach-Object { [string]$_.Text })) {
        $contentLines += $entryLine
    }
    $slicePath = Join-Path $slicesDir ("$sliceId.md")
    [System.IO.File]::WriteAllText($slicePath, (($contentLines -join "`r`n") + "`r`n"), $utf8Bom)

    $indexRows += "| $sliceId | $chapterPath | $startLine-$endLine | $estimated | pending | 无 |"

    # 记录本段末尾非空行，作为下一段的接上文。
    $previousTail = @($sliceUnits | ForEach-Object { $_.Lines } | ForEach-Object { [string]$_.Text } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Last 3)
}

$indexLines = @()
$indexLines += "# Slice Inventory: " + (Split-Path -Leaf $root)
$indexLines += ""
$indexLines += "> PRD 原文的机械切片索引：由 prd-slice.ps1 生成，禁止手工增删段或改写切片原文。按 SL 顺序逐段读取 slices 下的切片文件抽取 FR，抽完一段把状态改为 extracted（无需求内容的章节记 empty）并在 FR 引用列登记产出的 FR 编号，同时更新下方未覆盖段计数。"
$indexLines += ""
$indexLines += "## 元信息"
$indexLines += ""
$indexLines += "| 项 | 值 |"
$indexLines += "|---|---|"
$indexLines += "| prd_ref | $sourceName |"
$indexLines += "| 切片参数 | max_tokens=$maxTokens |"
$indexLines += "| 段总数 | $($slices.Count) |"
$indexLines += "| 生成时间 | $generatedAt |"
$indexLines += "| 生成方式 | prd-slice.ps1 机械切分，原文逐字保留 |"
$indexLines += ""
$indexLines += "## 段清单"
$indexLines += ""
$indexLines += "| SL-ID | 章节路径 | 起止行 | 估算token | 状态 | FR 引用 |"
$indexLines += "|---|---|---|---|---|---|"
foreach ($row in $indexRows) { $indexLines += $row }
$indexLines += ""
$indexLines += "## 覆盖率"
$indexLines += ""
$indexLines += "| 指标 | 数量 |"
$indexLines += "|---|---|"
$indexLines += "| 段总数 | $($slices.Count) |"
$indexLines += "| extracted | 0 |"
$indexLines += "| empty | 0 |"
$indexLines += "| 未覆盖段（必须为 0） | $($slices.Count) |"
$indexLines += ""
$indexLines += "## 分段规则"
$indexLines += ""
$indexLines += "- 接上文区块只用于理解语境，禁止作为 FR 抽取来源。"
$indexLines += "- 跨段重复条目归属首个出现的段，后续段在 FR 引用列记「重复，见首段编号」，不新开 FR。"
$indexLines += "- 每段抽取完成后回写状态与 FR 引用；未覆盖段为 0 才能通过 feature-check 门禁。"
[System.IO.File]::WriteAllText($sliceInventoryPath, (($indexLines -join "`r`n") + "`r`n"), $utf8Bom)

Write-Output "PRD 切片完成: $sourceName"
Write-Output "段数: $($slices.Count) ｜ 估算总 token: $totalEstimated ｜ 单段上限: $maxTokens"
Write-Output "段清单: $sliceInventoryPath"
Write-Output "切片目录: $slicesDir"
Write-Output "下一步: 按 SL 顺序逐段抽取 FR，来源列写切片编号；抽完一段回写 slice-inventory.md 状态与未覆盖段计数。"
