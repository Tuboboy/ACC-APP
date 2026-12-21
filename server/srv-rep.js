'use strict';
/**
 * 报告取数（服务端）— v1.0 · 2026-12-22
 *
 * 目的：把「一键生成报告」里从附表汇总报告要素（送审/审定/审减、设计费、监理费、
 * 审计费、参建单位、结算规模、审减原因）的口径从客户端搬到服务端，客户端只做展示。
 * 与 /api/check/sheet 同一套入参思路：客户端把工作簿解析成网格上传，服务端算。
 *
 * 入参：POST /api/rep  { grid: { 表名: [[单元格, ...], ...] }, codes?: [项目编码...] }
 * 出参：{ ok:true, data:{ codes, names, count, firstName, submit, audit, bear,
 *       designSubmit, designAudit, supSubmit, supAudit, cut, designCut, supCut,
 *       submitAll, auditAll, cutAll, finalAll, feeAll, parties, scale, reasons } }
 *
 * 口径来源：网页 acc.html 的 __repCollect（b）／App 的 ChkEngine.collectRep，
 * 两者逐项一致；本文件是同一套逻辑的 Node 版本，只依赖纯网格，不依赖 xlsx 解析库，
 * 所以可以原样放进任意 1.9.2xx 版本的服务端（见 docs/server-rep-api.md 的接入说明）。
 */

/* 与 srv-check.js / 网页 SHEET 一致的 20 张标准表名中，报告取数用到的 7 张 */
const SH = {
  summary: '竣工结算审核汇总对比表',
  design: '设计费审核汇总对比表',
  sup: '监理费审核汇总对比表',
  reason: '费用审减原因分析表',
  scale: '结算审核规模情况表',
  fee: '审计费计算表',
  sel: '无敌自查'
};

/* ======================= 单元格取值（对齐 sv / nv / r2） ======================= */

const EPS = 2.220446049250313e-16;

function cell(rows, r, c) {
  if (!rows || r < 1 || c < 1) return null;
  const row = rows[r - 1];
  if (!row || c > row.length) return null;
  const v = row[c - 1];
  return v === undefined ? null : v;
}

function sv(v) {
  if (v === null || v === undefined) return '';
  return String(v).trim();
}

function nv(v) {
  if (v === null || v === undefined) return 0;
  if (typeof v === 'number') return isFinite(v) ? v : 0;
  if (typeof v === 'boolean') return v ? 1 : 0;
  let s = String(v);
  if (!s) return 0;
  s = s.replace(/[,，\s\u00a0¥￥%]/g, '');
  const m = /^[+-]?(\d+(\.\d*)?|\.\d+)([eE][+-]?\d+)?/.exec(s);
  if (!m) return 0;
  const d = Number(m[0]);
  return isFinite(d) ? d : 0;
}

function r2(x) {
  const v = Number(x);
  if (!isFinite(v)) return 0;
  return Math.round(100 * (v + EPS)) / 100;
}

/* ======================= 表头识别（对齐 hdrKey / findColByHeader） ======================= */

function hdrKey(v) {
  let s = sv(v);
  if (!s) return '';
  s = s.replace(/[ \u3000\t\n]/g, '');
  let out = '';
  let depth = 0;
  for (const ch of s) {
    if (ch === '（' || ch === '(') { depth++; continue; }
    if (ch === '）' || ch === ')') { if (depth > 0) depth--; continue; }
    if (depth === 0) out += ch;
  }
  return out.replace(/[\u2460-\u2469]/g, '');
}

function findColByHeader(rows, key, sub) {
  if (!rows || !rows.length) return 0;
  const lim = Math.min(rows.length, 8);
  for (let r = 1; r <= lim; r++) {
    const row = rows[r - 1];
    if (!row || !row.length) continue;
    for (let c = 1; c <= row.length; c++) {
      const t = hdrKey(cell(rows, r, c));
      if (!t || t.indexOf(key) < 0) continue;
      if (!sub) return c;
      for (let cc = c; cc <= c + 8; cc++) {
        for (let rr = r + 1; rr <= Math.min(lim, r + 3); rr++) {
          if (hdrKey(cell(rows, rr, cc)) === sub) return cc;
        }
      }
      return c;
    }
  }
  return 0;
}

/* 列位表：默认值即附表模板列号，识别到表头就用识别值 */
function cmpCols(grid) {
  const dg = grid[SH.design], jg = grid[SH.sup], sg = grid[SH.summary], fg = grid[SH.fee];
  const pick = (g, key, sub, fb) => {
    const c = findColByHeader(g, key, sub);
    return c > 0 ? c : fb;
  };
  return {
    design: {
      send: pick(dg, '送审设计费', null, 5),
      audit: pick(dg, '审定设计费', null, 6),
      cut: pick(dg, '审减设计费', null, 7),
      reason: pick(dg, '审减原因', null, 9)
    },
    sup: {
      send: pick(jg, '送审监理费', null, 5),
      audit: pick(jg, '审定监理费', null, 6),
      cut: pick(jg, '审减监理费', null, 7),
      reason: pick(jg, '审减原因', null, 9)
    },
    summary: {
      contract: pick(sg, '合同金额', null, 4),
      supp: pick(sg, '补充合同', null, 5),
      send: pick(sg, '送审结算金额', '合计', 8),
      audit: pick(sg, '审定结算金额', '合计', 11),
      adj: pick(sg, '调整金额', null, 12),
      rate: pick(sg, '调整比例', null, 13),
      bear: pick(sg, '应由施工单位承担的审计费', null, 14),
      sBuild: pick(sg, '送审结算金额', '建筑工程费', 6),
      sInst: pick(sg, '送审结算金额', '安装工程费', 7),
      aBuild: pick(sg, '审定结算金额', '建筑工程费', 9),
      aInst: pick(sg, '审定结算金额', '安装工程费', 10)
    },
    fee: {
      unit: pick(fg, '参建单位', null, 4),
      kind: pick(fg, '参建单位性质', null, 5),
      submit: pick(fg, '结算送审含税金额', null, 6),
      audit: pick(fg, '结算审定含税金额', null, 7),
      cut: pick(fg, '审减金额', null, 8),
      base: pick(fg, '计费基数', null, 9),
      cutFee: pick(fg, '审减费', null, 10),
      fee: pick(fg, '审计费', null, 11),
      bear: pick(fg, '应扣', null, 15),
      finalAmt: pick(fg, '扣减', null, 16)
    }
  };
}

/* ======================= 项目编码清单（对齐 buildMaster） ======================= */

function codeLike(s) {
  const t = sv(s);
  if (t.length < 8) return false;
  let hasLetter = false;
  for (const ch of t) {
    const c = ch.charCodeAt(0);
    const isDigit = c >= 48 && c <= 57;
    const isUpper = c >= 65 && c <= 90;
    const isLower = c >= 97 && c <= 122;
    if (isUpper || isLower) hasLetter = true;
    if (!(isDigit || isUpper || isLower)) return false;
  }
  return hasLetter;
}

function buildMaster(grid) {
  const out = [];
  const seen = new Set();
  const rows = grid[SH.summary];
  if (rows) {
    for (let n = 5; n <= rows.length; n++) {
      const code = sv(cell(rows, n, 2));
      if (code && codeLike(code) && !seen.has(code)) { seen.add(code); out.push(code); }
    }
  }
  if (!out.length) {
    const sel = grid[SH.sel];
    if (sel) {
      const top = Math.max(5, Math.min(40, sel.length));
      for (let n = 5; n <= top; n++) {
        const code = sv(cell(sel, n, 1));
        if (code && codeLike(code) && !seen.has(code)) { seen.add(code); out.push(code); }
      }
    }
  }
  return out;
}

/* ======================= 各表汇总（对齐 colSums / feeBlock / ……） ======================= */

function colSums(grid, list, sheetName, codeCol, from, cols) {
  const out = {};
  for (const c of cols) out[c] = 0;
  const rows = grid[sheetName];
  if (!rows) return out;
  const last = Math.max(from, rows.length);
  for (let i = from; i <= last && i <= rows.length; i++) {
    const code = sv(cell(rows, i, codeCol));
    if (!code) continue;
    if (list.length && list.indexOf(code) < 0) continue;
    for (const c of cols) out[c] += nv(cell(rows, i, c));
  }
  for (const c of cols) out[c] = r2(out[c]);
  return out;
}

function feeBlock(grid) {
  const byKind = {};
  let total = null;
  const rows = grid[SH.fee];
  if (!rows) return { total, byKind };
  const seq = [22, 23, 24, 25, 26, 27];
  const names = ['submit', 'audit', 'cut', 'fee', 'bear', 'finalAmt'];
  for (const r of rows) {
    const label = sv(cell([r], 1, 21));
    if (!label) continue;
    const m = {};
    seq.forEach((c, i) => { m[names[i]] = nv(cell([r], 1, c)); });
    if (m.submit === 0 && m.audit === 0) continue;
    if (label === '合计') total = m;
    else if (label === '施工' || label === '设计' || label === '监理') byKind[label] = m;
  }
  return { total, byKind };
}

function scaleBlock(grid, list) {
  const s = { tr: 0, cap: 0, line10: 0, cable: 0, line04: 0, tower: 0, pile: 0, power: 0, area: 0, extra: [] };
  const rows = grid[SH.scale];
  if (!rows) return s;
  const last = Math.max(1, rows.length);
  for (let i = 1; i <= last && i <= rows.length; i++) {
    const code = sv(cell(rows, i, 2));
    if (code.length < 6) continue;
    if (list.length && list.indexOf(code) < 0) continue;
    const val = c => nv(cell(rows, i, c));
    s.tr += val(14); s.cap += val(15); s.line10 += val(16); s.cable += val(17);
    s.line04 += val(18); s.tower += val(19); s.pile += val(20); s.power += val(21);
    s.area += val(22);
    const ex = sv(cell(rows, i, 23));
    if (ex && ex !== '无') s.extra.push(ex);
  }
  return s;
}

function reasonBlock(grid, list) {
  const out = {};
  const rows = grid[SH.reason];
  if (!rows) return out;
  for (const r of rows) {
    const code = sv(cell([r], 1, 1));
    const kind = sv(cell([r], 1, 2));
    if (!code || !kind) continue;
    if (list.length && list.indexOf(code) < 0) continue;
    const v = nv(cell([r], 1, 3));
    if (v === 0) continue;
    out[kind] = (out[kind] || 0) + v;
  }
  Object.keys(out).forEach(k => { out[k] = r2(out[k]); });
  return out;
}

function partiesBlock(grid) {
  const out = { 施工: [], 设计: [], 监理: [] };
  const rows = grid[SH.fee];
  if (!rows) return out;
  for (const r of rows) {
    let name = sv(cell([r], 1, 4));
    const kind = sv(cell([r], 1, 5));
    name = name.replace(/[（(][^）)]*[）)]\s*$/, '').trim();
    if (!name || name === '合计' || name === '无') continue;
    const arr = out[kind];
    if (!arr) continue;
    if (arr.indexOf(name) < 0) arr.push(name);
  }
  return out;
}

/* ======================= 主函数 ======================= */

/**
 * @param {Object} grid  { 表名: [[单元格, ...], ...] }
 * @param {Array}  codes 可选，项目编码清单；不传则按 buildMaster 从汇总表识别
 */
function collect(grid, codes) {
  grid = grid || {};
  const list = Array.isArray(codes) && codes.length ? codes.map(c => sv(c)).filter(Boolean) : buildMaster(grid);

  const names = [];
  for (const code of list) {
    const rows = grid[SH.summary] || [];
    let nm = '';
    for (const r of rows) {
      if (sv(cell([r], 1, 2)) === code) { nm = sv(cell([r], 1, 3)); break; }
    }
    if (nm) names.push(nm);
  }
  const firstName = list.length ? (() => {
    const rows = grid[SH.summary] || [];
    for (const r of rows) if (sv(cell([r], 1, 2)) === list[0]) return sv(cell([r], 1, 3));
    return '';
  })() : '';

  const CL = cmpCols(grid);
  const sum = colSums(grid, list, SH.summary, 2, 5, [CL.summary.send, CL.summary.audit, CL.summary.bear]);
  const design = colSums(grid, list, SH.design, 2, 5, [CL.design.send, CL.design.audit]);
  const sup = colSums(grid, list, SH.sup, 2, 5, [CL.sup.send, CL.sup.audit]);

  const k = {
    codes: list,
    names,
    count: list.length,
    firstName,
    submit: sum[CL.summary.send] || 0,
    audit: sum[CL.summary.audit] || 0,
    bear: sum[CL.summary.bear] || 0,
    designSubmit: design[CL.design.send] || 0,
    designAudit: design[CL.design.audit] || 0,
    supSubmit: sup[CL.sup.send] || 0,
    supAudit: sup[CL.sup.audit] || 0
  };
  k.cut = r2(k.submit - k.audit);
  k.designCut = r2(k.designSubmit - k.designAudit);
  k.supCut = r2(k.supSubmit - k.supAudit);
  k.submitAll = r2(k.submit + k.designSubmit + k.supSubmit);
  k.auditAll = r2(k.audit + k.designAudit + k.supAudit);
  k.cutAll = r2(k.submitAll - k.auditAll);
  k.finalAll = r2(k.auditAll - k.bear);

  const fee = feeBlock(grid);
  if (fee.total) {
    const t = fee.total;
    if (t.submit) k.submitAll = r2(t.submit);
    if (t.audit) k.auditAll = r2(t.audit);
    if (t.cut) k.cutAll = r2(t.cut);
    if (t.bear) k.bear = r2(t.bear);
    if (t.finalAmt) k.finalAll = r2(t.finalAmt);
  }

  let feeAll = 0;
  ['施工', '设计', '监理'].forEach(x => { feeAll += (fee.byKind[x] && fee.byKind[x].fee) || 0; });
  feeAll = r2(feeAll);
  if (feeAll <= 0 && fee.total && fee.total.fee > 0) feeAll = r2(fee.total.fee);
  k.feeAll = feeAll;

  k.parties = partiesBlock(grid);
  k.scale = scaleBlock(grid, list);
  k.reasons = reasonBlock(grid, list);
  return k;
}

module.exports = { collect, buildMaster, cmpCols, SH };
