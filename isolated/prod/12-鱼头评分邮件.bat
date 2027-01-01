@echo off
echo [1/4] 鱼头评分(仅决策日)
python "C:\Users\西早\AStockMA20\fish_score_batch.py" --mode daily
echo fish daily end (exit %errorlevel%)
echo [2/4] ...
if exist "C:\Users\西早\AStockMA20\fish_score_build_report.py" python "C:\Users\西早\AStockMA20\fish_score_build_report.py"
echo [3/4] 生成鱼头计划并发送
python "C:\Users\西早\AStockMA20\fish_head_mail.py" --auto
set RC=%errorlevel%
echo [4/4] fish score done (exit %RC%)
exit /b %RC%
