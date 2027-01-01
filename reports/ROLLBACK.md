# 首采前置条件专项隔离修复：回滚说明

生成时间：2027-01-01（Asia/Shanghai）
适用范围：独立实验目录 `C:\Users\西早\AStockMA20_DQI_LAB\FIRST_CAPTURE_PRECONDITION_FIX_01`

## 一、生产环境回滚结论

**本轮没有修改生产环境，因此生产环境无需回滚。**

本轮仅创建/修改实验目录内文件，未修改：

- `C:\Users\西早\AStockMA20\12-鱼头评分邮件.bat`
- `C:\Users\西早\AStockMA20\run_hidden.vbs`
- `C:\Users\西早\AStockMA20_DQI_LAB\POST_HOC_EXPERIMENT_01\forward_samples\_tools\first_collect.ps1`
- `C:\Users\西早\AStockMA20_DQI_LAB\POST_HOC_EXPERIMENT_01\forward_samples\_tools\top12_extract.py`
- `C:\Users\西早\AStockMA20_DQI_LAB\POST_HOC_EXPERIMENT_01\forward_samples\_tools\v1v2_snapshot.py`
- 任何正式 `forward_samples` 数据、计划任务或冻结内存优化文件。

`reports\BASELINE_VERIFICATION.json` 记录了 5 个生产原件与基线哈希一致的只读核验结果。

## 二、隔离实验目录回滚

如需撤销隔离修复、回到修复前状态：

1. 停止使用隔离目录中的候选脚本，不要再对其运行任何测试。
2. 将以下 4 个被修改的隔离副本删除，或用生产原件重新复制覆盖（只操作 `FIRST_CAPTURE_PRECONDITION_FIX_01\isolated\` 内副本，不得改动生产源文件）：
   - `isolated\prod\12-鱼头评分邮件.bat`（生产基线 SHA256：`58DA1B1FD7494B9EB268DE1BE00BF1FD406EF94F84B60E2F2ED45F8E859E6EC7`）
   - `isolated\forward_samples\_tools\first_collect.ps1`（生产基线 SHA256：`6E0C192C1D06041B3857184A3C085FCA8A1B4BCC1219FE1BC400D588A5E1E009`）
   - `isolated\forward_samples\_tools\top12_extract.py`（生产基线 SHA256：`B9F17C8A01FD67ABE39C1BD9163B2724869BB8F74B77FB5B5075D4F1A4036529`）
   - `isolated\forward_samples\_tools\v1v2_snapshot.py`（生产基线 SHA256：`DB3EDE115111888BBB90A5109EA0A73CB91E3DED58B103103D771A6313CA5278`）
3. 删除本轮新增的隔离文件（仅实验目录内）：
   - `isolated\forward_samples\_tools\check_drift_2035.ps1`
   - `tests\run_fixture_tests.ps1`
   - `tests\build_manifest.py`
   - `tests\test_results.json`、`tests\runs\`
   - `reports\` 下本轮生成的报告、差异、清单文件
4. `isolated\prod\run_hidden.vbs` 与生产原件一致，可不处理。
5. `baseline\` 下的基线哈希与任务 XML 建议保留作为审计证据；如整体废弃实验目录，可由用户另行决定。

隔离目录整体不属于生产资产，直接保留或整体删除均不会影响生产；但建议保留至独立审查结束。

## 三、若未来单独批准部署后的生产回滚（仅备查，当前未授权）

仅在用户另行明确批准部署后，若部署后发现异常，可按以下基线恢复：

- 用基线版本恢复 `12-鱼头评分邮件.bat`，恢复其 Python 退出码传播前的原始行为（原基线 SHA256 见上）。
- 用基线版本恢复 `_tools\first_collect.ps1`、`_tools\top12_extract.py`、`_tools\v1v2_snapshot.py` 到部署前哈希。
- 删除部署时新增的 `_tools\check_drift_2035.ps1`（若已部署），并撤销新增的 20:35 计划任务（若已创建）。
- 不删除已经产生的 2027-01-04 正式 `forward_samples\<date>` 证据与 `_blocked` 记录；生产回滚只恢复程序文件，不篡改既有证据。
- 回滚后复核上述 4 个文件哈希是否等于各自基线 SHA256，并核对两个计划任务状态。

上述“未来部署后回滚”只是备查说明，**本轮未执行，也不构成部署授权**。
