# 交付包说明（独立审查用）

本仓库镜像执行方交付 ZIP `AStockMA20_FirstCapture_Precondition_Fix_01_Delivery_20270101.zip` 的完整文本交付物，并补充了生产基线原件副本，便于独立审查逐文件比较。打包过程未修改任何代码、测试结果或原报告，也未触碰生产环境。

## 目录结构

- `isolated/prod/`：隔离的批处理与 VBS 副本（`12-鱼头评分邮件.bat` 已修改，`run_hidden.vbs` 原样）。
- `isolated/forward_samples/_tools/`：隔离修复候选代码（`first_collect.ps1`、`check_drift_2035.ps1`、`top12_extract.py`、`v1v2_snapshot.py`）。
- `baseline/`：基线哈希、计划任务 XML，以及新增的 `originals/` 生产原件副本。
- `tests/run_fixture_tests.ps1`、`tests/test_results.json`：14 项离线测试脚本与汇总结果。
- `tests/run_logs_combined.txt`：从原交付包 `tests/runs` 中汇集的各测试运行 `fc_out_*.txt` 原始输出（仓库镜像补充文件，不改变原包）。
- `reports/`：修复报告、测试报告、基线核验、变更清单、统一差异、回滚说明及 `SHA256SUMS.txt`。

## 哈希清单说明

1. `reports/SHA256SUMS.txt` 是执行方原交付清单，共 21 条，路径相对于交付目录根。
2. 原交付 ZIP 的 SHA256：`F733107014EB8413F856D30F0234B99CFA1724BE6C53B8DE9D80F425D1ECE83A`，大小 246,649 字节。
3. 原始交付 ZIP 仍保留在对话附件及本地路径；本仓库提供可直接在线读取的文本镜像，便于通过 `https://cdn.jsdelivr.net/gh/q8817499/astock-first-capture-fix-review-20270101@main/...` 读取各文件。

## 关于 20:35 复核的 `NOT_STARTED`

`capture_state=NOT_STARTED` 只出现在 `check_drift_2035.ps1` 成功运行后写出/输出的复核 JSON 中（字段含 `review_type`、`reviewed_at`、`result=NOT_VERIFIABLE`）。如果 20:35 复核脚本自身没有运行，则不会有任何复核报告文件；两者可以用“是否存在复核 JSON 及其 `reviewed_at`”区分。
