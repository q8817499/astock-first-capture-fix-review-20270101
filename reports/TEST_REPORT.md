# 首采前置条件专项隔离修复：离线测试报告

执行时间：2027-01-01（Asia/Shanghai）
实验目录：`C:\Users\西早\AStockMA20_DQI_LAB\FIRST_CAPTURE_PRECONDITION_FIX_01`
测试脚本：`tests\run_fixture_tests.ps1`
原始结果：`tests\test_results.json`
总结论：**PASS（14/14）**

## 一、执行方式与环境

- 运行命令：`powershell.exe -NoProfile -ExecutionPolicy Bypass -File tests\run_fixture_tests.ps1`（Windows PowerShell 5.1）。
- Python 解释器：`%LOCALAPPDATA%\Programs\Python\Python312\python.exe`；pandas 3.1.2。
- Python 语法检查：`top12_extract.py`、`v1v2_snapshot.py` 均通过 `py_compile`（exit 0）。
- 所有夹具均创建在 `tests\runs\` 临时目录内；未访问生产 `output`、未修改正式 `forward_samples`、未修改计划任务、未联网。
- 测试脚本不调用真实 `12-鱼头评分邮件.bat`；T01 通过同模式的最小批处理与隔离的 `run_hidden.vbs` 验证退出码传播。

## 二、测试用例明细

| 编号 | 覆盖场景 | 结果 | 关键实测证据 |
| --- | --- | --- | --- |
| T01 | 18:10 批处理退出码传播 | PASS | 静态检查：`set "RC=%ERRORLEVEL%"` 紧接 Python 行、末尾 `exit /b %RC%`；经隔离 VBS 包装运行模拟批处理，Python `sys.exit(7)` 返回退出码 7 |
| T02 | 上游任务失败 | PASS | 任务 `LastTaskResult=1` → 首采 exit 2；生成 `precheck_blocked_20270104_*.json`，原因“上游任务退出码非 0（1），不采集”；无日期目录；20:35 复核 `NOT_VERIFIABLE/PRECHECK_BLOCKED` |
| T03 | 任务结果 0 但 cron 退出码非 0 | PASS | `cron.log` 最后 `fish daily end (exit 1)` → exit 2，原因“cron.log 最后一次结束退出码为 1，不采集”；无日期目录 |
| T04 | 旧文件冒充本次产物 | PASS | 四源文件 mtime 为 17:00:00，早于本次任务启动 18:10:10 → exit 2，原因“源文件不新鲜（早于本次上游任务启动）”；无日期目录 |
| T05 | SCORED 正常首采 + 20:35 复核 | PASS | exit 0；`run_status=SUCCESS`、`capture_kind=SCORED`、`overall_status=EXTRACTED`、`freshness_result=PASS`；Top12/V1/V2 文件齐备；复核 PASS；复核前后目录摘要一致（只读） |
| T06 | 合法 EMPTY 状态 | PASS | exit 0；`run_status=SUCCESS`、`capture_kind=EMPTY`、`overall_status=EMPTY_POOL`；`daily_calc_marker_20270104.txt` 存在；未生成 Top12 文件；复核 PASS |
| T07 | 采集阶段中断 | PASS | V1 源 CSV 结构异常导致阶段 8 失败 → exit 4；生成 `collect_error_20270104_*.json`，`run_status=COLLECT_ERROR`、`snapshot_dir_created=true`、`partial_files` 含已复制 `daily_pool_20270104.csv`；无 `precheck_blocked` 记录；无最终 `daily_status`；复核 `NOT_VERIFIABLE/COLLECT_ERROR` |
| T08 | 重复运行 | PASS | 首次 exit 0；重复运行 exit 3；生成 `duplicate_run_blocked_20270104_*.json`（`run_status=DUPLICATE_RUN_BLOCKED`）；既有日期目录摘要前后一致，未被覆盖 |
| T09 | 采集后上游源文件漂移 | PASS | 修改 `regime_20270104.json` 内容与 mtime 后复核 exit 3、`result=SOURCE_DRIFT`，原因含 `SOURCE_HASH_CHANGED`、`SOURCE_SIZE_CHANGED`、`SOURCE_MTIME_CHANGED` |
| T10 | 正式快照被篡改 | PASS | 修改正式目录 `daily_pool_20270104.csv` 后复核 exit 2、`result=NOT_VERIFIABLE`，原因 `SNAPSHOT_HASH_MISMATCH` |
| T11 | 首采未启动/无证据 | PASS | 空根目录无日期目录、无阻塞记录 → 复核 exit 2、`result=NOT_VERIFIABLE`、`capture_state=NOT_STARTED`，原因 `FIRST_CAPTURE_MISSING` |
| T12 | `-SkipGates` 指向正式目录 | PASS | exit 2；标准错误匹配 `SkipGates_ONLY_ALLOWED_UNDER_DRYRUN`；除测试脚本日志外零写入，`forward_samples` 与 `prod_output` 均未创建 |
| T13 | `-SkipGates` 仅允许 `_dryrun` | PASS | `-OutRoot <FormalRoot>\_dryrun -SkipGates` → exit 0；`skipgates_used=true`；正式日期目录不存在 |
| T14 | 时间戳不合格（重算清单后） | PASS | 将 `collected_at_actual` 篡改为 17:00:00 并重算 SHA256 清单后复核 exit 2、`NOT_VERIFIABLE`，原因含 `COLLECTED_AT_BEFORE_1820`（同时识别 `TASK_LAST_RUN_AFTER_COLLECTION`、`SOURCE_MTIME_AFTER_COLLECTION`） |

## 三、结论与边界

- 六项修复均有对应离线测试证据，全部 14 项测试通过。
- 所有失败、旧文件、中断、重复运行、漂移、篡改、时间戳异常和门槛绕过场景均未产生虚假的首采成功证据：要么不创建正式日期目录，要么只留下明确的阻塞/错误记录并由复核判定 `NOT_VERIFIABLE` 或 `SOURCE_DRIFT`。
- 这些是离线夹具测试结果，不代表 2027-01-04 真实首采已执行或已通过；真实首采需在部署另行获批后进行。
