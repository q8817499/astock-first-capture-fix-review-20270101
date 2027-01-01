# -*- coding: utf-8 -*-
"""
AStockMA20 前向学习 Top12 冻结快照生成器。

从生产输出只读提取 Top12 决策截面，生成日常全量快照，并逐行复算核验。
规则：只提取现有生产输出，不修改生产文件，不补造缺失值，不重新排序，
不把缺失写成 0。输入缺失或异常时明确失败（非零退出），不静默产出空表。
"""

import argparse
import csv
import hashlib
import json
import os
import sys
from datetime import datetime
from pathlib import Path

TOP12_FIELDS = [
    'date', 'rank', 'code', 'name', 'close', 'pct_chg', 'turnover_rate',
    'amount', 'volume_ratio', 'pe_ttm', 'pb', 'total_mv', 'circ_mv',
    'score', 'fish_grade', 'fish_grade_label', 'fish_head', 'fish_notes',
    'v1_signal', 'v2_signal', 'risk_flags', 'selected', 'strategy_used',
]

REQUIRED_POOL_COLS = {'date', 'code', 'name', 'close', 'pct_chg', 'turnover_rate', 'amount'}
REQUIRED_SCORE_COLS = {'date', 'code', 'score', 'fish_grade'}


def sha256_file(p):
    h = hashlib.sha256()
    with open(p, 'rb') as f:
        for chunk in iter(lambda: f.read(1 << 20), b''):
            h.update(chunk)
    return h.hexdigest().upper()


def norm_code(x):
    s = str(x or '').strip()
    if s.isdigit() and len(s) <= 6:
        return s.zfill(6)
    return s


def read_csv_rows(path):
    with open(path, 'r', encoding='utf-8-sig', newline='') as f:
        return list(csv.DictReader(f))


def fail(msg):
    print(json.dumps({'error': msg}, ensure_ascii=False))
    sys.exit(2)


def resolve_inputs(date, prod_dir):
    prod = Path(prod_dir)
    pool = prod / 'fish_pick' / f'鱼头候选_{date}.csv'
    score = prod / 'fish_score' / f'鱼头评分计划_{date}.csv'
    regime = prod / 'market_regime' / f'regime_{date}.json'
    status = prod / 'fish_score' / f'鱼头模块状态_{date}.json'
    for p in (pool, score, regime, status):
        if not p.is_file():
            fail(f'MISSING_INPUT: {p}')
        if p.stat().st_size <= 0:
            fail(f'EMPTY_INPUT: {p}')
    return {'pool': str(pool), 'score': str(score), 'regime': str(regime), 'status': str(status)}


def decide_top12(pool_rows, score_rows):
    if not pool_rows:
        fail('POOL_EMPTY: 鱼头候选为空')
    pool_header = set(pool_rows[0].keys())
    missing_pool = REQUIRED_POOL_COLS - pool_header
    if missing_pool:
        fail(f'POOL_COLUMNS_MISSING: {sorted(missing_pool)}')
    if not score_rows:
        fail('SCORE_EMPTY: 评分计划为空')
    score_header = set(score_rows[0].keys())
    missing_score = REQUIRED_SCORE_COLS - score_header
    if missing_score:
        fail(f'SCORE_COLUMNS_MISSING: {sorted(missing_score)}')
    scored = {}
    for r in score_rows:
        c = norm_code(r.get('code'))
        if not c:
            continue
        if c in scored:
            fail(f'SCORE_DUPLICATE: {c}')
        scored[c] = r
    if not scored:
        fail('SCORE_EMPTY: 评分计划没有有效代码')
    candidates = []
    seen = set()
    for r in pool_rows:
        c = norm_code(r.get('code'))
        if not c:
            continue
        if c in seen:
            fail(f'POOL_DUPLICATE: {c}')
        seen.add(c)
        sr = scored.get(c)
        if sr is None:
            continue
        try:
            score = float(sr.get('score') or '')
        except Exception:
            fail(f'SCORE_INVALID: {c} score={sr.get("score")!r}')
        candidates.append((score, c, r, sr))
    if not candidates:
        fail('NO_SCORED_CANDIDATES: 候选池与评分交集为空')
    candidates.sort(key=lambda x: (-x[0], x[1]))
    chosen = candidates[:12]
    return chosen


def as_text(v):
    if v is None:
        return ''
    return str(v).strip()


def num_text(v, default=''):
    s = as_text(v)
    return s if s else default


def build_row(date, i, c, r, sr):
    d = dict(r)
    d.update(sr)
    out = {k: '' for k in TOP12_FIELDS}
    out['date'] = date
    out['rank'] = str(i + 1)
    out['code'] = c
    out['name'] = as_text(d.get('name'))
    out['close'] = num_text(d.get('close'))
    out['pct_chg'] = num_text(d.get('pct_chg'))
    out['turnover_rate'] = num_text(d.get('turnover_rate'))
    out['amount'] = num_text(d.get('amount'))
    out['volume_ratio'] = num_text(d.get('volume_ratio'))
    out['pe_ttm'] = num_text(d.get('pe_ttm'))
    out['pb'] = num_text(d.get('pb'))
    out['total_mv'] = num_text(d.get('total_mv'))
    out['circ_mv'] = num_text(d.get('circ_mv'))
    out['score'] = num_text(d.get('score'))
    out['fish_grade'] = as_text(d.get('fish_grade'))
    out['fish_grade_label'] = as_text(d.get('fish_grade_label'))
    out['fish_head'] = as_text(d.get('fish_head'))
    out['fish_notes'] = as_text(d.get('fish_notes'))
    out['v1_signal'] = as_text(d.get('v1_signal'))
    out['v2_signal'] = as_text(d.get('v2_signal'))
    out['risk_flags'] = as_text(d.get('risk_flags'))
    out['selected'] = as_text(d.get('selected'))
    out['strategy_used'] = as_text(d.get('strategy_used'))
    return out


def write_csv(path, fields, rows):
    with open(path, 'w', encoding='utf-8-sig', newline='') as f:
        w = csv.DictWriter(f, fieldnames=fields)
        w.writeheader()
        for r in rows:
            w.writerow({k: r.get(k, '') for k in fields})


def meta_date_from_rows(rows):
    ds = sorted({as_text(r.get('date')) for r in rows if as_text(r.get('date'))})
    return ds[0] if len(ds) == 1 else None, ds


def cmd_check(args):
    inputs = resolve_inputs(args.date, args.prod_dir)
    try:
        with open(inputs['status'], 'r', encoding='utf-8-sig') as f:
            st = json.load(f)
    except Exception as e:
        fail(f'STATUS_INVALID: {e}')
    if st.get('status') != 'SCORED':
        fail(f'STATUS_NOT_SCORED: {st.get("status")}')
    pool_rows = read_csv_rows(inputs['pool'])
    score_rows = read_csv_rows(inputs['score'])
    pool_dates = {as_text(r.get('date')) for r in pool_rows}
    score_dates = {as_text(r.get('date')) for r in score_rows}
    if pool_dates != {args.date}:
        fail(f'POOL_DATE_MISMATCH: {sorted(pool_dates)} != {args.date}')
    if score_dates != {args.date}:
        fail(f'SCORE_DATE_MISMATCH: {sorted(score_dates)} != {args.date}')
    chosen = decide_top12(pool_rows, score_rows)
    print(json.dumps({'result': 'READY', 'date': args.date, 'candidates': len(pool_rows), 'scored': len(score_rows), 'top12': len(chosen)}, ensure_ascii=False))
    sys.exit(0)


def cmd_extract(args):
    inputs = resolve_inputs(args.date, args.prod_dir)
    outdir = Path(args.outdir)
    if not outdir.is_dir():
        fail(f'OUTDIR_MISSING: {outdir}')
    try:
        st = json.load(open(inputs['status'], 'r', encoding='utf-8-sig'))
        reg = json.load(open(inputs['regime'], 'r', encoding='utf-8-sig'))
    except Exception as e:
        fail(f'JSON_INVALID: {e}')
    pool_rows = read_csv_rows(inputs['pool'])
    score_rows = read_csv_rows(inputs['score'])
    pool_dates = {as_text(r.get('date')) for r in pool_rows}
    score_dates = {as_text(r.get('date')) for r in score_rows}
    if pool_dates != {args.date}:
        fail(f'POOL_DATE_MISMATCH: {sorted(pool_dates)} != {args.date}')
    if score_dates != {args.date}:
        fail(f'SCORE_DATE_MISMATCH: {sorted(score_dates)} != {args.date}')
    chosen = decide_top12(pool_rows, score_rows)
    rows = [build_row(args.date, i, c, r, sr) for i, (score, c, r, sr) in enumerate(chosen)]
    if len(rows) != 12:
        fail(f'TOP12_LENGTH_INVALID: {len(rows)}')
    top12 = outdir / f'daily_top12_{args.date}.csv'
    if top12.exists():
        fail(f'OUTPUT_EXISTS: {top12}')
    write_csv(top12, TOP12_FIELDS, rows)
    meta = {
        'date': args.date,
        'generated_at': datetime.now().strftime('%Y-%m-%d %H:%M:%S'),
        'source_files': {k: {'path': v, 'sha256': sha256_file(v), 'bytes': os.path.getsize(v)} for k, v in inputs.items()},
        'status': st.get('status'),
        'regime_level': reg.get('level'),
        'regime_source': reg.get('source'),
        'candidates': len(pool_rows),
        'scored': len(score_rows),
        'top12_rows': len(rows),
        'top12_sha256': sha256_file(top12),
        'sort_rule': 'score DESC, code ASC',
        'columns': TOP12_FIELDS,
    }
    meta_path = outdir / f'daily_top12_meta_{args.date}.json'
    with open(meta_path, 'w', encoding='utf-8', newline=''):
        json.dump(meta, f, ensure_ascii=False, indent=2)
    print(json.dumps({'result': 'OK', 'top12': str(top12), 'rows': len(rows)}, ensure_ascii=False))
    sys.exit(0)


def cmd_verify(args):
    inputs = resolve_inputs(args.date, args.prod_dir)
    outdir = Path(args.outdir)
    top12 = outdir / f'daily_top12_{args.date}.csv'
    meta_path = outdir / f'daily_top12_meta_{args.date}.json'
    if not top12.is_file():
        fail(f'TOP12_MISSING: {top12}')
    if not meta_path.is_file():
        fail(f'META_MISSING: {meta_path}')
    pool_rows = read_csv_rows(inputs['pool'])
    score_rows = read_csv_rows(inputs['score'])
    chosen = decide_top12(pool_rows, score_rows)
    expected = [build_row(args.date, i, c, r, sr) for i, (score, c, r, sr) in enumerate(chosen)]
    actual_rows = read_csv_rows(top12)
    if list(actual_rows[0].keys()) != TOP12_FIELDS:
        fail(f'COLUMNS_MISMATCH: {list(actual_rows[0].keys())}')
    if len(actual_rows) != len(expected):
        fail(f'ROWS_MISMATCH: {len(actual_rows)} != {len(expected)}')
    diffs = []
    for i, (a, e) in enumerate(zip(actual_rows, expected)):
        for k in TOP12_FIELDS:
            if as_text(a.get(k)) != as_text(e.get(k)):
                diffs.append({'row': i + 1, 'code': e['code'], 'field': k, 'actual': a.get(k), 'expected': e.get(k)})
                if len(diffs) >= 20:
                    break
        if len(diffs) >= 20:
            break
    if diffs:
        fail(f'TOP12_RECOMPUTE_MISMATCH: {json.dumps(diffs, ensure_ascii=False)}')
    meta = json.load(open(meta_path, 'r', encoding='utf-8-sig'))
    problems = []
    if meta.get('date') != args.date:
        problems.append('date')
    if meta.get('top12_rows') != len(expected):
        problems.append('top12_rows')
    if str(meta.get('top12_sha256', '')).upper() != sha256_file(top12):
        problems.append('top12_sha256')
    for k, info in (meta.get('source_files') or {}).items():
        p = inputs.get(k)
        if not p or str(info.get('path')) != str(p):
            problems.append(f'source_path:{k}')
            continue
        if str(info.get('sha256', '')).upper() != sha256_file(p):
            problems.append(f'source_sha256:{k}')
        if int(info.get('bytes', -1)) != os.path.getsize(p):
            problems.append(f'source_bytes:{k}')
    if problems:
        fail(f'META_MISMATCH: {problems}')
    print(json.dumps({'result': 'PASS', 'date': args.date, 'rows': len(expected), 'recomputed': True, 'top12_sha256': sha256_file(top12)}, ensure_ascii=False))
    sys.exit(0)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--date', required=True)
    ap.add_argument('--mode', required=True, choices=['check', 'extract', 'verify'])
    ap.add_argument('--outdir', required=True)
    ap.add_argument('--prod-dir', required=True)
    args = ap.parse_args()
    if args.mode == 'check':
        cmd_check(args)
    elif args.mode == 'extract':
        cmd_extract(args)
    else:
        cmd_verify(args)


if __name__ == '__main__':
    main()
