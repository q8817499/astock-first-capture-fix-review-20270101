# 交付包说明（独立审查用）

**完整交付 ZIP（公开下载，已回抓校验）：**

- URL: https://envs.sh/q072fgzZ.zip
- 大小: 246,649 字节
- SHA256: `F733107014EB8413F856D30F0234B99CFA1724BE6C53B8DE9D80F425D1ECE83A`

该 ZIP 包含 250 个文件及包根 `DELIVERY_PACKAGE_SHA256SUMS.txt`（249 条，逐项覆盖除自身外的所有文件）。外部审查请优先下载该 ZIP 并复算整包哈希。

本 GitHub 仓库是便于在线阅读的文本镜像，包含关键修复代码、报告与测试结果；镜像可能不含 ZIP 中全部二进制/UTF-16 基线原件，逐字节校验以 ZIP 为准。

## 已镜像的关键文件

- `isolated/forward_samples/_tools/first_collect.ps1`（与原始交付哈希一致）
- `isolated/forward_samples/_tools/check_drift_2035.ps1`（与原始交付哈希一致）
- `isolated/prod/12-鱼头评分邮件.bat`、`run_hidden.vbs`
- `reports/TEST_REPORT.md`、`reports/ROLLBACK.md`、`reports/BASELINE_VERIFICATION.json`、`reports/SHA256SUMS.txt`
- `tests/test_results.json`

## 关于 20:35 复核的 `NOT_STARTED`

`capture_state=NOT_STARTED` 只出现在 `check_drift_2035.ps1` 成功运行后写出/输出的复核 JSON 中（字段含 `review_type`、`reviewed_at`、`result=NOT_VERIFIABLE`）。如果 20:35 复核脚本自身没有运行，则不会有任何复核报告文件；两者可用“是否存在复核 JSON 及其 `reviewed_at`”区分。
