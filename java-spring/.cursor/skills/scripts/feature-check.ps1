param(
    [Parameter(Mandatory = $true)] [string]$FeatureRoot,
    [string]$BaseRef = ""
)

$ErrorActionPreference = "Stop"
$root = [System.IO.Path]::GetFullPath($FeatureRoot)
if (-not (Test-Path -LiteralPath $root -PathType Container)) {
    throw "Feature directory does not exist: $root"
}

$critical = @()
$warnings = @()
$script:featureCritical = @()
function Read-FeatureFile([string]$Name) {
    $path = Join-Path $root $Name
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        $script:featureCritical += "Missing feature file: $Name"
        return ""
    }
    return Get-Content -LiteralPath $path -Raw -Encoding UTF8
}

$spec = Read-FeatureFile "spec.md"
$tasks = Read-FeatureFile "tasks.md"
$verify = Read-FeatureFile "verify.md"
$critical += $script:featureCritical
$constitutionPath = [System.IO.Path]::GetFullPath((Join-Path $root "..\..\constitution.md"))
if (-not (Test-Path -LiteralPath $constitutionPath -PathType Leaf)) {
    $warnings += "Constitution file is unavailable: $constitutionPath"
} else {
    $constitution = Get-Content -LiteralPath $constitutionPath -Raw -Encoding UTF8
}

foreach ($heading in @("Problem Statement", "Success Metrics", "User Stories", "Acceptance Criteria", "Non-Goals", "Constraints")) {
    if ($spec -notmatch "(?im)^#{1,3}\s+$([regex]::Escape($heading))\s*$") {
        $critical += "Spec is missing required section: $heading"
    }
}

function Get-Ids([string]$Text, [string]$Prefix) {
    return [regex]::Matches($Text, "\b$Prefix-\d+\b") | ForEach-Object { $_.Value } | Sort-Object -Unique
}

function Get-RawIds([string]$Text, [string]$Prefix) {
    return [regex]::Matches($Text, "\b$Prefix-\d+\b") | ForEach-Object { $_.Value }
}

$acIds = @(Get-Ids $spec "AC")
$smIds = @(Get-Ids $spec "SM")
$duplicateAcIds = @(Get-RawIds $spec "AC" | Group-Object | Where-Object Count -gt 1 | Select-Object -ExpandProperty Name)
$duplicateSmIds = @(Get-RawIds $spec "SM" | Group-Object | Where-Object Count -gt 1 | Select-Object -ExpandProperty Name)
if ($acIds.Count -eq 0) { $critical += "Spec has no AC-xxx Acceptance Criteria IDs" }
if ($smIds.Count -eq 0) { $warnings += "Spec has no SM-xxx Success Metrics IDs" }
if ($duplicateAcIds.Count -gt 0) { $critical += "Duplicate Acceptance Criteria IDs: $($duplicateAcIds -join ', ')" }
if ($duplicateSmIds.Count -gt 0) { $critical += "Duplicate Success Metrics IDs: $($duplicateSmIds -join ', ')" }

if ($tasks -notmatch "(?im)spec_refs") { $critical += "tasks.md is missing spec_refs mapping" }
if ($tasks -notmatch "(?im)deliverable") { $critical += "tasks.md is missing deliverable mapping" }
if ($tasks -notmatch "(?im)verification") { $critical += "tasks.md is missing verification mapping" }
if ($verify -notmatch "(?im)Acceptance Criteria") { $critical += "verify.md is missing Acceptance Criteria mapping" }
if ($verify -notmatch "(?im)Constitution") { $critical += "verify.md is missing Constitution check" }

foreach ($id in $acIds + $smIds) {
    if ($tasks -notmatch [regex]::Escape($id)) { $critical += "$id is not referenced by tasks.md" }
    if ($verify -notmatch [regex]::Escape($id)) { $critical += "$id is not referenced by verify.md" }
}

# --- 1.7 additions: requirements inventory, source inventory, child features, open questions ---

$inventoryPath = Join-Path $root "requirements-inventory.md"
if (Test-Path -LiteralPath $inventoryPath -PathType Leaf) {
    $inventory = Get-Content -LiteralPath $inventoryPath -Raw -Encoding UTF8
    if ($inventory -notmatch "(?im)^#{1,3}\s+FR ") { $warnings += "Requirements inventory has no FR table section" }
    $unassigned = [regex]::Match($inventory, "(?m)未归属[^\r\n|]*\|\s*(\d+)\s*\|")
    if (-not $unassigned.Success) {
        $warnings += "Requirements inventory coverage table has no unassigned counter"
    } elseif ([int]$unassigned.Groups[1].Value -gt 0) {
        $critical += "Requirements inventory has $($unassigned.Groups[1].Value) unassigned FR items"
    }
} else {
    $warnings += "Requirements inventory is missing; L2/L3 features should include requirements-inventory.md"
}

$statusValue = ""
$statusPath = Join-Path $root "status.yaml"
if (Test-Path -LiteralPath $statusPath -PathType Leaf) {
    $statusContent = Get-Content -LiteralPath $statusPath -Raw -Encoding UTF8
    $statusMatch = [regex]::Match($statusContent, '(?m)^status:\s*"?([A-Za-z-]+)"?')
    if ($statusMatch.Success) { $statusValue = $statusMatch.Groups[1].Value.ToLowerInvariant() }
}

$sourceInventoryPath = Join-Path $root "source-inventory.md"
if (Test-Path -LiteralPath $sourceInventoryPath -PathType Leaf) {
    $sourceInventory = Get-Content -LiteralPath $sourceInventoryPath -Raw -Encoding UTF8
    $pending = [regex]::Match($sourceInventory, "(?m)pending[^\r\n|]*\|\s*(\d+)\s*\|")
    if (-not $pending.Success) {
        $warnings += "Source inventory coverage table has no pending counter"
    } elseif (($statusValue -eq "ready" -or $statusValue -eq "done") -and [int]$pending.Groups[1].Value -gt 0) {
        $critical += "Source inventory still has $($pending.Groups[1].Value) pending items while status is $statusValue"
    }
} else {
    $warnings += "Source inventory is missing; L2/L3 features should include source-inventory.md"
}

$childFeaturesPath = Join-Path $root "child-features.md"
if (Test-Path -LiteralPath $childFeaturesPath -PathType Leaf) {
    $childLines = Get-Content -LiteralPath $childFeaturesPath -Encoding UTF8
    $childSlugs = @($childLines | Where-Object { $_ -notmatch '\|\s*slug\s*\|' } | ForEach-Object {
        [regex]::Match($_, '^\|\s*([a-z][a-z0-9-]*[a-z0-9]|[a-z])\s*\|')
    } | Where-Object { $_.Success } | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
    foreach ($childSlug in $childSlugs) {
        $childDir = Join-Path $root "..\$childSlug"
        if (-not (Test-Path -LiteralPath $childDir -PathType Container)) {
            $warnings += "Child feature directory is missing: $childSlug"
        }
    }
}

if ($spec -match '(?m)^- \[ \] OQ-') { $warnings += "Spec has unresolved open questions" }

$e2ePath = Join-Path $root "e2e.md"
if (Test-Path -LiteralPath $e2ePath -PathType Leaf) {
    $e2e = Get-Content -LiteralPath $e2ePath -Raw -Encoding UTF8
    if ($e2e -notmatch "P0") { $warnings += "E2E smoke file has no P0 scenario" }
}

# --- end 1.7 additions ---

# --- 1.13 additions: PRD slice inventory coverage ---

$sliceEnabled = $false
$sliceRef = ""
if (Test-Path -LiteralPath $inventoryPath -PathType Leaf) {
    $sliceRefMatch = [regex]::Match($inventory, "(?m)^\|\s*切片索引\s*\|\s*([^|]*?)\s*\|")
    if ($sliceRefMatch.Success) {
        $sliceRefCell = $sliceRefMatch.Groups[1].Value.Trim()
        $sliceRef = $sliceRefCell
        if ($sliceRefCell -match '^(无|否|N/?A)([（(，,\s]|$)') {
            # 显式登记"无"：未启用切片，跳过门禁。
            $sliceEnabled = $false
        } else {
            $slicePathMatch = [regex]::Match($sliceRefCell, '[A-Za-z0-9_./\\-]*slice-inventory\.md')
            if ($slicePathMatch.Success) {
                $sliceRef = $slicePathMatch.Value
                $sliceEnabled = $true
            } else {
                $warnings += "Requirements inventory slice index row has no slice-inventory.md path: $sliceRefCell"
            }
        }
    } elseif ($inventory -notmatch "(?m)^#{1,3}\s+元信息\s*$") {
        $warnings += "Requirements inventory has no meta table; slice index is unknown"
    } else {
        $warnings += "Requirements inventory meta table has no slice index row"
    }
}

if ($sliceEnabled) {
    $sliceInventoryPath = Join-Path $root ($sliceRef -replace "/", "\")
    if (Test-Path -LiteralPath $sliceInventoryPath -PathType Leaf) {
        $sliceInventory = Get-Content -LiteralPath $sliceInventoryPath -Raw -Encoding UTF8
        # 只从段清单表格行取 SL 编号与状态，避免正文里的引用文字被误判为重复编号。
        $sliceRows = @()
        foreach ($sliceLine in @($sliceInventory -split "\r?\n")) {
            $sliceRowMatch = [regex]::Match($sliceLine, '^\|\s*(SL-\d+)\s*\|([^|]*)\|([^|]*)\|([^|]*)\|([^|]*)\|([^|]*)\|')
            if ($sliceRowMatch.Success) {
                $sliceRows += @{ Id = $sliceRowMatch.Groups[1].Value.Trim(); Status = $sliceRowMatch.Groups[5].Value.Trim().ToLowerInvariant() }
            }
        }
        if ($sliceRows.Count -eq 0) { $warnings += "Slice inventory has no SL table rows" }
        $duplicateSlIds = @($sliceRows | ForEach-Object { $_.Id } | Group-Object | Where-Object Count -gt 1 | Select-Object -ExpandProperty Name)
        if ($duplicateSlIds.Count -gt 0) { $critical += "Duplicate slice IDs in slice inventory: $($duplicateSlIds -join ', ')" }

        # 段表里除 extracted/empty 以外的状态（含 pending、拼写错误、空值）都算未覆盖，不能只信覆盖率计数自报。
        $pendingRows = @($sliceRows | Where-Object { $_.Status -notin @("extracted", "empty") })
        foreach ($pendingRow in $pendingRows) {
            if ($pendingRow.Status -ne "pending") { $warnings += "Slice $($pendingRow.Id) has unrecognized status: $($pendingRow.Status)" }
        }
        if ($pendingRows.Count -gt 0) {
            $critical += "Slice inventory table still has $($pendingRows.Count) pending slices; FR extraction is incomplete"
        }
        $uncovered = [regex]::Match($sliceInventory, "(?m)未覆盖段[^\r\n|]*\|\s*(\d+)\s*\|")
        if (-not $uncovered.Success) {
            $warnings += "Slice inventory coverage table has no uncovered-slice counter"
        } else {
            $uncoveredCount = [int]$uncovered.Groups[1].Value
            if ($uncoveredCount -gt 0) {
                $critical += "Slice inventory has $uncoveredCount pending slices; FR extraction is incomplete"
            } elseif ($pendingRows.Count -gt 0) {
                $warnings += "Slice inventory coverage counter is 0 but $($pendingRows.Count) slice rows are still pending"
            }
        }

        # PRD 来源的 FR 必须回指 SL-xxx；补充材料来源豁免。只认来源列，避免陈述里提到 SL 编号被当回指。
        $inventoryLines = @(Get-Content -LiteralPath $inventoryPath -Encoding UTF8)
        $frLines = @($inventoryLines | Where-Object { $_ -match '^\|\s*FR-\d+\s*\|' })
        $sliceDir = Split-Path -Parent $sliceInventoryPath
        foreach ($frLine in $frLines) {
            $frCells = @($frLine.Split('|') | ForEach-Object { $_.Trim() })
            if ($frCells.Count -lt 4) { continue }
            $sourceCell = $frCells[3]
            if ($sourceCell -match '\bSL-\d+\b') { continue }
            if ($sourceCell -match '补充材料') { continue }
            $frId = [regex]::Match($frCells[1], 'FR-\d+').Value
            $critical += "$frId source does not reference any SL-xxx slice"
        }

        # 自动抽查：FR 陈述中的数字必须能在其 SL 源段正文中找到；未命中提示人工复核。
        # 只比对"## 原文"之后的正文（去掉 HTML 元数据头与接上文引用行），数字按边界匹配，避免子串误命中。
        function Get-SliceSourceBody([string]$Text) {
            $body = $Text -replace '(?s)<!--.*?-->', ''
            $originMarker = [regex]::Match($body, '(?m)^##\s*原文')
            if ($originMarker.Success) { $body = $body.Substring($originMarker.Index) }
            $bodyLines = @(($body -split "\r?\n") | Where-Object { $_ -notmatch '^\s*>' })
            return ($bodyLines -join "`n")
        }
        $spotChecked = 0
        foreach ($frLine in $frLines) {
            if ($spotChecked -ge 5) { break }
            $cells = @($frLine.Split('|') | ForEach-Object { $_.Trim() })
            if ($cells.Count -lt 4) { continue }
            $sourceCell = $cells[3]
            $slRefs = @([regex]::Matches($sourceCell, '\bSL-\d+\b') | ForEach-Object { $_.Value } | Sort-Object -Unique)
            if ($slRefs.Count -eq 0) { continue }
            $frId = [regex]::Match($cells[1], 'FR-\d+').Value
            $statement = $cells[2]
            $numbers = @([regex]::Matches($statement, '\d+(?:\.\d+)?') | ForEach-Object { $_.Value } | Sort-Object -Unique)
            if ($numbers.Count -eq 0) { continue }
            $sliceTexts = @()
            $sliceFilesOk = $true
            foreach ($slRef in $slRefs) {
                $sliceFile = Join-Path $sliceDir ("slices\" + $slRef + ".md")
                if (-not (Test-Path -LiteralPath $sliceFile -PathType Leaf)) {
                    $sliceFilesOk = $false
                    $warnings += "Slice file is missing: slices/$slRef.md"
                    continue
                }
                $sliceTexts += (Get-SliceSourceBody (Get-Content -LiteralPath $sliceFile -Raw -Encoding UTF8))
            }
            if (-not $sliceFilesOk -or $sliceTexts.Count -eq 0) { continue }
            foreach ($number in $numbers) {
                $found = $false
                $numberPattern = '(?<!\d)' + [regex]::Escape($number) + '(?!\d)'
                foreach ($sliceText in $sliceTexts) {
                    if ([regex]::IsMatch($sliceText, $numberPattern)) { $found = $true; break }
                }
                if (-not $found) {
                    $spotChecked++
                    $warnings += "Slice spot check: $frId states $number but its slice source does not contain it"
                    break
                }
            }
        }
    } else {
        $critical += "Slice inventory file is missing but requirements inventory registers: $sliceRef"
    }
}

# --- end 1.13 additions ---

if ([string]::IsNullOrWhiteSpace($BaseRef)) {
    $warnings += "BaseRef not supplied; code-to-Spec drift check was not run"
} else {
    $repoRoot = (& git -C $root -c core.safecrlf=false -c core.autocrlf=false rev-parse --show-toplevel 2>$null)
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($repoRoot)) {
        $warnings += "Git repository unavailable; code-to-Spec drift check was not run"
    } else {
        $changed = @((& git -C $repoRoot -c core.safecrlf=false -c core.autocrlf=false diff --name-only $BaseRef 2>$null) + (& git -C $repoRoot -c core.safecrlf=false -c core.autocrlf=false diff --cached --name-only $BaseRef 2>$null)) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique
        $featureSlug = Split-Path -Leaf $root
        $featurePrefix = "docs/features/$featureSlug/"
        $codeChanged = @($changed | Where-Object { $_ -match '(?i)(\.java$|pom\.xml$|\.sql$|application.*\.ya?ml$)' })
        $specChanged = @($changed | Where-Object { $_ -like "$featurePrefix*" })
        if ($codeChanged.Count -gt 0 -and $specChanged.Count -eq 0) {
            $critical += "Code changed without a matching feature Spec update since $BaseRef"
        }
    }
}

$name = Split-Path -Leaf $root
Write-Output "Feature Analyze: $name"
Write-Output "CRITICAL: $($critical.Count)"
Write-Output "WARNING: $($warnings.Count)"
$critical | ForEach-Object { Write-Output "CRITICAL: $_" }
$warnings | ForEach-Object { Write-Output "WARNING: $_" }
if ($critical.Count -gt 0) {
    Write-Output "Verdict: FAIL"
    exit 1
}
Write-Output "Verdict: PASS"
