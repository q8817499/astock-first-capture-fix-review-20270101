# AStockMA20 20:35 只读漂移复核（隔离修复候选）
# 目的：读取首采正式目录、清单与上游四源，只读校验内容哈希、时间戳、完整性和采集后稳定性。
# 输出结果：PASS / SOURCE_DRIFT / NOT_VERIFIABLE
# 退出码：PASS=0，NOT_VERIFIABLE=2，SOURCE_DRIFT=3
# 本脚本不修改正式快照目录和生产源文件；仅在指定 -ReportPath 时写出复核报告。

param(
    [Parameter(Mandatory=$true)][string]$Date,
    [string]$OutRoot = 'C:\Users\西早\AStockMA20_DQI_LAB\POST_HOC_EXPERIMENT_01\forward_samples',
    [string]$ReportPath = '',
    [datetime]$NowOverride = [datetime]::MinValue
)

$ErrorActionPreference = 'Stop'

function Get-NormalizedFullPath([string]$Path) {
    return [System.IO.Path]::GetFullPath($Path).TrimEnd('\')
}

function Get-Sha256Hex([string]$Path) {
    return (Get-FileHash -Algorithm SHA256 -LiteralPath $Path).Hash.ToUpperInvariant()
}

function Read-JsonFile([string]$Path) {
    return (Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json)
}

function Write-Utf8NoBom([string]$Path, [string]$Text) {
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($Path, $Text, [System.Text.UTF8Encoding]::new($false))
}

$OutRoot = Get-NormalizedFullPath $OutRoot
$outdir = Join-Path $OutRoot $Date
$blockedDir = Join-Path $OutRoot '_blocked'
$now = if ($NowOverride -ne [datetime]::MinValue) { $NowOverride } else { Get-Date }

$notVerifiable = New-Object System.Collections.ArrayList
$driftReasons = New-Object System.Collections.ArrayList
$checks = [ordered]@{}
$captureState = 'UNKNOWN'
$captureKind = $null
$status = $null

function Add-NV([string]$Reason) { [void]$notVerifiable.Add($Reason) }
function Add-Drift([string]$Reason) { [void]$driftReasons.Add($Reason) }

# 1) 首采目录是否存在；不存在时尝试从 _blocked 记录判断状态
if (-not (Test-Path -LiteralPath $outdir -PathType Container)) {
    $latestBlocked = $null
    if (Test-Path -LiteralPath $blockedDir -PathType Container) {
        $records = @(Get-ChildItem -LiteralPath $blockedDir -File -Filter "*_${Date}_*.json" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime)
        if ($records.Count -gt 0) {
            $latestBlocked = $records[$records.Count - 1]
            try {
                $br = Read-JsonFile $latestBlocked.FullName
                if ($br.PSObject.Properties['run_status']) { $captureState = [string]$br.run_status }
                elseif ($br.PSObject.Properties['status']) { $captureState = [string]$br.status }
            } catch {
                $captureState = 'BLOCKED_RECORD_UNREADABLE'
            }
        }
    }
    if ($captureState -eq 'UNKNOWN') { $captureState = 'NOT_STARTED' }
    Add-NV "FIRST_CAPTURE_MISSING: 正式目录不存在，capture_state=$captureState"
    $checks['capture_dir_exists'] = $false
    $checks['capture_state'] = $captureState
} else {
    $checks['capture_dir_exists'] = $true
    $required = New-Object System.Collections.ArrayList

    $statusPath = Join-Path $outdir "daily_status_$Date.json"
    $sumsPath = Join-Path $outdir "SHA256SUMS_$Date.txt"
    if (-not (Test-Path -LiteralPath $statusPath -PathType Leaf)) {
        Add-NV "MISSING_FILE: daily_status_$Date.json"
    } else {
        try {
            $status = Read-JsonFile $statusPath
            if ($status.PSObject.Properties['capture_kind']) { $captureKind = [string]$status.capture_kind }
            if ($status.PSObject.Properties['run_status']) {
                $captureState = [string]$status.run_status
                if ($captureState -ne 'SUCCESS') { Add-NV "RUN_STATUS_NOT_SUCCESS: $captureState" }
            } else {
                Add-NV "RUN_STATUS_FIELD_MISSING"
            }
        } catch {
            Add-NV "STATUS_JSON_INVALID: $($_.Exception.Message)"
        }
    }
    if (-not (Test-Path -LiteralPath $sumsPath -PathType Leaf)) {
        Add-NV "MISSING_FILE: SHA256SUMS_$Date.txt"
    }

    # 目录存在但无有效 daily_status 时，从 _blocked 记录判断首采状态（如 COLLECT_ERROR）
    if ($captureState -eq 'UNKNOWN' -or $null -eq $status) {
        if (Test-Path -LiteralPath $blockedDir -PathType Container) {
            $records = @(Get-ChildItem -LiteralPath $blockedDir -File -Filter "*_${Date}_*.json" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime)
            if ($records.Count -gt 0) {
                try {
                    $br = Read-JsonFile $records[$records.Count - 1].FullName
                    if ($br.PSObject.Properties['run_status']) { $captureState = [string]$br.run_status }
                    elseif ($br.PSObject.Properties['status']) { $captureState = [string]$br.status }
                } catch { }
            }
        }
    }

    if ($null -ne $status) {
        $common = @(
            "daily_status_$Date.json",
            "SHA256SUMS_$Date.txt",
            "daily_pool_status_$Date.json",
            "daily_v1v2_snapshot_$Date.manifest.json"
        )
        foreach ($f in $common) { [void]$required.Add($f) }
        if ($captureKind -eq 'SCORED') {
            foreach ($f in @(
                "daily_pool_$Date.csv",
                "daily_pool_score_$Date.csv",
                "daily_regime_$Date.json",
                "daily_top12_$Date.csv",
                "daily_top12_$Date.manifest.json",
                "daily_top12_$Date.verify.json"
            )) { [void]$required.Add($f) }
        } elseif ($captureKind -eq 'EMPTY') {
            [void]$required.Add("daily_calc_marker_$Date.txt")
        } else {
            Add-NV "UNKNOWN_CAPTURE_KIND: $captureKind"
        }

        # V1/V2 证据文件从 manifest 判定
        $v12Path = Join-Path $outdir "daily_v1v2_snapshot_$Date.manifest.json"
        if (Test-Path -LiteralPath $v12Path -PathType Leaf) {
            try {
                $v12 = Read-JsonFile $v12Path
                foreach ($v in @('V1', 'V2')) {
                    $s = $v12.sources.$v
                    $st = [string]$s.status
                    if ($st -eq 'RECOMMENDATIONS_PRESENT') {
                        [void]$required.Add("daily_${v}_snapshot_$Date.csv")
                    } elseif ($st -eq 'ZERO_RECOMMENDATIONS') {
                        if ($s.PSObject.Properties['xlsx_copy'] -and $s.xlsx_copy) {
                            [void]$required.Add((Split-Path -Leaf ([string]$s.xlsx_copy)))
                        } else {
                            Add-NV "V12_ZERO_WITHOUT_XLSX_COPY: $v"
                        }
                    } elseif ($st -eq 'MISSING_SOURCE_DATA') {
                        # 合法缺失状态，不要求文件
                    } else {
                        Add-NV "V12_UNKNOWN_STATUS: $v=$st"
                    }
                }
            } catch {
                Add-NV "V12_MANIFEST_INVALID: $($_.Exception.Message)"
            }
        }

        foreach ($f in $required) {
            $p = Join-Path $outdir $f
            if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { Add-NV "MISSING_FILE: $f" }
        }

        # 2) SHA256SUMS 完整性与目录文件集合一致性
        if (Test-Path -LiteralPath $sumsPath -PathType Leaf) {
            $recorded = @{}
            $badLines = 0
            foreach ($line in @(Get-Content -LiteralPath $sumsPath -Encoding UTF8)) {
                if ([string]::IsNullOrWhiteSpace($line)) { continue }
                if ($line -match '^([0-9A-Fa-f]{64})\s{2}(.+)$') {
                    $recorded[$Matches[2].Trim()] = $Matches[1].ToUpperInvariant()
                } else {
                    $badLines++
                }
            }
            if ($badLines -gt 0) { Add-NV "SHA256SUMS_BAD_LINES: $badLines" }
            if ($recorded.Count -eq 0) { Add-NV "SHA256SUMS_EMPTY" }
            $actualFiles = @(Get-ChildItem -LiteralPath $outdir -File | Where-Object { $_.Name -ne "SHA256SUMS_$Date.txt" } | Sort-Object Name)
            foreach ($f in $actualFiles) {
                if (-not $recorded.ContainsKey($f.Name)) {
                    Add-NV "UNLISTED_FILE: $($f.Name)"
                } else {
                    $h = Get-Sha256Hex $f.FullName
                    if ($h -ne $recorded[$f.Name]) { Add-NV "SNAPSHOT_HASH_MISMATCH: $($f.Name)" }
                }
            }
            foreach ($name in @($recorded.Keys)) {
                if (-not (Test-Path -LiteralPath (Join-Path $outdir $name) -PathType Leaf)) {
                    Add-NV "LISTED_FILE_MISSING: $name"
                }
            }
            $checks['sha256sums_entries'] = $recorded.Count
        }

        # 3) source/copy 哈希一致性与状态字段
        if ($status.PSObject.Properties['source_sha256'] -and $status.PSObject.Properties['source_copy_sha256']) {
            $srcKeys = @($status.source_sha256.PSObject.Properties.Name)
            $copyKeys = @($status.source_copy_sha256.PSObject.Properties.Name)
            foreach ($k in $srcKeys) {
                if (-not ($copyKeys -contains $k)) { Add-NV "COPY_HASH_KEY_MISSING: $k"; continue }
                if ([string]$status.source_sha256.$k -ne [string]$status.source_copy_sha256.$k) { Add-NV "SOURCE_COPY_HASH_DIFF: $k" }
            }
        } else {
            Add-NV "STATUS_SOURCE_HASH_FIELDS_MISSING"
        }

        # 4) 时间戳合格性
        $collectedAt = $null
        try {
            $collectedAt = [datetime]::ParseExact([string]$status.collected_at_actual, 'yyyy-MM-dd HH:mm:ss', [System.Globalization.CultureInfo]::InvariantCulture)
            if ($collectedAt.ToString('yyyyMMdd') -ne $Date) { Add-NV "COLLECTED_AT_WRONG_DATE: $($status.collected_at_actual)" }
            $gate1830 = [datetime]::ParseExact("$Date 18:20", 'yyyyMMdd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture)
            if ($collectedAt -lt $gate1830) { Add-NV "COLLECTED_AT_BEFORE_1820: $($status.collected_at_actual)" }
        } catch {
            Add-NV "COLLECTED_AT_INVALID: $($status.collected_at_actual)"
        }
        $taskLastRun = $null
        try {
            $taskLastRun = [datetime]::ParseExact([string]$status.gates.task_last_run_time, 'yyyy-MM-dd HH:mm:ss', [System.Globalization.CultureInfo]::InvariantCulture)
            if ($taskLastRun.ToString('yyyyMMdd') -ne $Date) { Add-NV "TASK_LAST_RUN_WRONG_DATE: $($status.gates.task_last_run_time)" }
            if ($null -ne $collectedAt -and $taskLastRun -gt $collectedAt) { Add-NV "TASK_LAST_RUN_AFTER_COLLECTION" }
        } catch {
            Add-NV "TASK_LAST_RUN_TIME_INVALID: $($status.gates.task_last_run_time)"
        }
        if ($status.PSObject.Properties['gates']) {
            if ([int]$status.gates.task_last_result -ne 0) { Add-NV "TASK_LAST_RESULT_NONZERO: $($status.gates.task_last_result)" }
            if ($status.gates.PSObject.Properties['cron_log_last_exit'] -and $null -ne $status.gates.cron_log_last_exit -and [int]$status.gates.cron_log_last_exit -ne 0) { Add-NV "CRON_LOG_EXIT_NONZERO: $($status.gates.cron_log_last_exit)" }
            if (-not $status.gates.PSObject.Properties['freshness_result'] -or [string]$status.gates.freshness_result -ne 'PASS') { Add-NV "FRESHNESS_GATE_NOT_PASS" }
        } else {
            Add-NV "STATUS_GATES_MISSING"
        }

        # 源文件 mtime 必须落在本次上游任务启动之后、采集完成之前
        if ($status.PSObject.Properties['source_mtime']) {
            $mkeys = @($status.source_mtime.PSObject.Properties.Name)
            $sk = if ($status.PSObject.Properties['source_sha256']) { @($status.source_sha256.PSObject.Properties.Name) } else { @() }
            foreach ($k in $sk) {
                if (-not ($mkeys -contains $k)) { Add-NV "SOURCE_MTIME_MISSING: $k"; continue }
                try {
                    $mt = [datetime]::ParseExact([string]$status.source_mtime.$k, 'yyyy-MM-dd HH:mm:ss', [System.Globalization.CultureInfo]::InvariantCulture)
                    if ($mt.ToString('yyyyMMdd') -ne $Date) { Add-NV "SOURCE_MTIME_WRONG_DATE: $k=$($status.source_mtime.$k)" }
                    if ($null -ne $taskLastRun -and $mt -lt $taskLastRun.AddSeconds(-2)) { Add-NV "SOURCE_MTIME_BEFORE_TASK_RUN: $k" }
                    if ($null -ne $collectedAt -and $mt -gt $collectedAt.AddSeconds(5)) { Add-NV "SOURCE_MTIME_AFTER_COLLECTION: $k" }
                } catch {
                    Add-NV "SOURCE_MTIME_INVALID: $k"
                }
            }
        } else {
            Add-NV "STATUS_SOURCE_MTIME_MISSING"
        }

        # 5) manifest 与实际文件对账
        if ($captureKind -eq 'SCORED') {
            $t12mPath = Join-Path $outdir "daily_top12_$Date.manifest.json"
            $t12vPath = Join-Path $outdir "daily_top12_$Date.verify.json"
            $t12csv = Join-Path $outdir "daily_top12_$Date.csv"
            if ((Test-Path -LiteralPath $t12mPath -PathType Leaf) -and (Test-Path -LiteralPath $t12csv -PathType Leaf)) {
                try {
                    $t12m = Read-JsonFile $t12mPath
                    if ([string]$t12m.status -ne 'EXTRACTED') { Add-NV "TOP12_MANIFEST_STATUS: $($t12m.status)" }
                    if ([string]$t12m.date -ne $Date) { Add-NV "TOP12_MANIFEST_DATE_MISMATCH" }
                    if ([string]$t12m.output_sha256 -ne (Get-Sha256Hex $t12csv)) { Add-NV "TOP12_OUTPUT_HASH_MISMATCH" }
                    if ($status.PSObject.Properties['source_sha256']) {
                        if ([string]$t12m.source_sha256.plan -ne [string]$status.source_sha256.plan) { Add-NV "TOP12_SOURCE_HASH_PLAN_MISMATCH" }
                        if ([string]$t12m.source_sha256.pool -ne [string]$status.source_sha256.pool) { Add-NV "TOP12_SOURCE_HASH_POOL_MISMATCH" }
                        if ([string]$t12m.source_sha256.regime -ne [string]$status.source_sha256.regime) { Add-NV "TOP12_SOURCE_HASH_REGIME_MISMATCH" }
                    }
                } catch { Add-NV "TOP12_MANIFEST_INVALID: $($_.Exception.Message)" }
            }
            if (Test-Path -LiteralPath $t12vPath -PathType Leaf) {
                try {
                    $t12v = Read-JsonFile $t12vPath
                    if ([string]$t12v.result -ne 'PASS') { Add-NV "TOP12_VERIFY_NOT_PASS: $($t12v.result)" }
                } catch { Add-NV "TOP12_VERIFY_INVALID: $($_.Exception.Message)" }
            }
        }

        # V1/V2 manifest 与实际快照哈希
        if (Test-Path -LiteralPath $v12Path -PathType Leaf) {
            try {
                $v12 = Read-JsonFile $v12Path
                foreach ($v in @('V1', 'V2')) {
                    $s = $v12.sources.$v
                    $st = [string]$s.status
                    if ($st -eq 'RECOMMENDATIONS_PRESENT') {
                        $snapName = Split-Path -Leaf ([string]$s.snapshot)
                        $snapPath = Join-Path $outdir $snapName
                        if (Test-Path -LiteralPath $snapPath -PathType Leaf) {
                            if ([string]$s.snapshot_sha256 -ne (Get-Sha256Hex $snapPath)) { Add-NV "V12_SNAPSHOT_HASH_MISMATCH: $v" }
                        }
                    } elseif ($st -eq 'ZERO_RECOMMENDATIONS') {
                        $xn = Split-Path -Leaf ([string]$s.xlsx_copy)
                        $xp = Join-Path $outdir $xn
                        if (Test-Path -LiteralPath $xp -PathType Leaf) {
                            if ([string]$s.xlsx_copy_sha256 -ne (Get-Sha256Hex $xp)) { Add-NV "V12_XLSX_HASH_MISMATCH: $v" }
                            if ($s.PSObject.Properties['copy_identical'] -and -not [bool]$s.copy_identical) { Add-NV "V12_XLSX_COPY_NOT_IDENTICAL: $v" }
                        }
                    }
                }
            } catch { Add-NV "V12_MANIFEST_RECHECK_FAILED: $($_.Exception.Message)" }
        }

        # 6) 采集后上游源文件漂移检测（只读）
        if ($status.PSObject.Properties['source_meta'] -and $status.PSObject.Properties['source_sha256']) {
            foreach ($k in @($status.source_sha256.PSObject.Properties.Name)) {
                $meta = $status.source_meta.$k
                if ($null -eq $meta -or -not $meta.PSObject.Properties['path']) { Add-NV "SOURCE_META_MISSING: $k"; continue }
                $sp = [string]$meta.path
                if (-not (Test-Path -LiteralPath $sp -PathType Leaf)) {
                    Add-Drift "SOURCE_FILE_MISSING_AFTER_CAPTURE: $k path=$sp"
                    continue
                }
                $curItem = Get-Item -LiteralPath $sp
                $curHash = Get-Sha256Hex $sp
                if ($curHash -ne [string]$status.source_sha256.$k) { Add-Drift "SOURCE_HASH_CHANGED: $k" }
                if ($meta.PSObject.Properties['bytes'] -and [int64]$curItem.Length -ne [int64]$meta.bytes) { Add-Drift "SOURCE_SIZE_CHANGED: $k" }
                if ($meta.PSObject.Properties['mtime']) {
                    $curMtime = $curItem.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss')
                    if ($curMtime -ne [string]$meta.mtime) { Add-Drift "SOURCE_MTIME_CHANGED: $k" }
                }
            }
        }
    }
}

# 汇总结果
$result = 'PASS'
$allReasons = @()
if ($notVerifiable.Count -gt 0) {
    $result = 'NOT_VERIFIABLE'
    $allReasons = @($notVerifiable) + @($driftReasons)
} elseif ($driftReasons.Count -gt 0) {
    $result = 'SOURCE_DRIFT'
    $allReasons = @($driftReasons)
}

if ($captureState -eq 'UNKNOWN' -and $status -and $status.PSObject.Properties['run_status']) { $captureState = [string]$status.run_status }
if ($captureState -eq 'UNKNOWN' -and $result -eq 'PASS') { $captureState = 'SUCCESS' }

$report = [ordered]@{
    review_type    = '20:35_READONLY_SOURCE_DRIFT_CHECK'
    date           = $Date
    reviewed_at    = $now.ToString('yyyy-MM-dd HH:mm:ss')
    result         = $result
    capture_state  = $captureState
    capture_kind   = $captureKind
    reasons        = $allReasons
    checks         = $checks
    readonly       = $true
}

$json = $report | ConvertTo-Json -Depth 8
if ($ReportPath) {
    Write-Utf8NoBom (Get-NormalizedFullPath $ReportPath) $json
}
Write-Output $json

if ($result -eq 'PASS') { exit 0 }
if ($result -eq 'SOURCE_DRIFT') { exit 3 }
exit 2
