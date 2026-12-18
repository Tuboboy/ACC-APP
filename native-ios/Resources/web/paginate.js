/* Word 预览补强：表格框线兜底 + 真 A4 分页（表格跨页拆行、表头自动重复）
   之所以自己做：docx-preview 不会在表格内部断页，长表会整张撑在一页里，
   而 iOS 的 QuickLook 又没有分页。这里按页高把内容切页，视觉上等同电脑端 Word。 */

(function () {
  // 表格完全没有框线时（样式定义在 styles.xml 的表样式里，docx-preview 读不到）补上
  function fixBorders(root) {
    var tables = root.querySelectorAll('section.docx table');
    for (var i = 0; i < tables.length; i++) {
      var t = tables[i];
      var cell = t.querySelector('td, th');
      if (!cell) continue;
      var w = 0, col = '';
      try {
        var cs = getComputedStyle(cell);
        w = parseFloat(cs.borderTopWidth) || 0;
        col = cs.borderTopColor || '';
      } catch (e) { w = 0; }
      // 没框线，或者框线浅到几乎看不见（网页导出常见 #D9D9D9 / 极淡灰）→ 统一换成黑色细线
      var m = /rgba?\((\d+),\s*(\d+),\s*(\d+)/.exec(col);
      var light = m && (+m[1] > 198 && +m[2] > 198 && +m[3] > 198);
      if (w < 0.4 || light) t.classList.add('docx-grid');
    }
  }

  function px(v) { var n = parseFloat(v); return isFinite(n) ? n : 0; }

  function rowsOf(tbl) {
    // 数据行（tbody 里的），没有 tbody 就全部
    var list = tbl.tBodies && tbl.tBodies.length ? tbl.tBodies[0].rows : tbl.rows;
    return Array.prototype.slice.call(list || []);
  }

  function headerRowsOf(tbl) {
    if (tbl.tHead && tbl.tHead.rows.length) return Array.prototype.slice.call(tbl.tHead.rows);
    return [];
  }

  // 从整张表里取一段行，组成一张新表（保留表头；修正跨页的 rowspan）
  function sliceTable(tbl, dataRows, from, count, headRows) {
    var t = tbl.cloneNode(true);
    var cloneRows = rowsOf(t);
    var keepFrom = from;
    var keepTo = from + count;

    // 先删掉范围外的数据行（倒序删，避免索引错位）
    for (var i = cloneRows.length - 1; i >= 0; i--) {
      if (i < keepFrom || i >= keepTo) cloneRows[i].parentNode.removeChild(cloneRows[i]);
    }
    cloneRows = rowsOf(t);

    // 继续页时补一行表头（原表没有 thead 的情况）
    if (from > 0 && headRows.length === 0 && dataRows[0]) {
      var dup = dataRows[0].cloneNode(true);
      cloneRows[0].parentNode.insertBefore(dup, cloneRows[0]);
      cloneRows = rowsOf(t);
    }

    // 跨页的合并单元格：把 rowspan 收到本页范围内
    var total = cloneRows.length;
    for (var r = 0; r < total; r++) {
      var cells = cloneRows[r].cells;
      for (var c = 0; c < cells.length; c++) {
        var cell = cells[c];
        var rs = parseInt(cell.getAttribute('rowspan') || '1', 10);
        if (rs > 1 && r + rs > total) cell.setAttribute('rowspan', String(total - r));
      }
    }
    return t;
  }

  window.accFixBorders = fixBorders;

  window.accPaginateDocx = function () {
    var secs = Array.prototype.slice.call(document.querySelectorAll('section.docx'));
    if (!secs.length) return 0;

    var out = [];
    for (var si = 0; si < secs.length; si++) {
      var sec = secs[si];
      var art = sec.querySelector('article') || sec;
      var cs = getComputedStyle(sec);
      var pageH = px(cs.minHeight) || px(cs.height) || 1123;
      var padT = px(cs.paddingTop), padB = px(cs.paddingBottom);
      var avail = pageH - padT - padB;
      if (avail < 200) avail = pageH - 120;

      var contentH = art.scrollHeight || art.offsetHeight;
      if (contentH <= avail + 2) { out.push(sec); continue; }

      var kids = Array.prototype.slice.call(art.children);
      var pages = [], cur = [], used = 0;

      function flush() { if (cur.length) { pages.push(cur); cur = []; used = 0; } }

      for (var i = 0; i < kids.length; i++) {
        var el = kids[i];
        var h = el.getBoundingClientRect().height;

        if (el.tagName === 'TABLE') {
          var dataRows = rowsOf(el);
          var headRows = headerRowsOf(el);
          var headH = 0;
          for (var hh = 0; hh < headRows.length; hh++) headH += headRows[hh].getBoundingClientRect().height;
          if (!headRows.length && dataRows.length) {
            headH = dataRows[0].getBoundingClientRect().height;   // 首页表头已含在表内
          }

          var rowH = dataRows.map(function (r) { return r.getBoundingClientRect().height + 0.5; });

          if (used > 0 && avail - used < headH + 24) flush();

          var idx = 0;
          while (idx < dataRows.length) {
            var budget = avail - used - (idx > 0 || used > 0 ? headH : 0);
            if (budget < 20 && used > 0) { flush(); continue; }
            var take = 0, sum = 0;
            while (idx + take < dataRows.length) {
              var rh = rowH[idx + take];
              if (take > 0 && sum + rh > budget) break;
              sum += rh; take++;
            }
            if (take === 0) take = 1;
            var chunk = sliceTable(el, dataRows, idx, take, headRows);
            cur.push(chunk);
            used += sum + (idx > 0 || used > 0 ? headH : 0);
            idx += take;
            if (idx < dataRows.length) flush();
          }
          continue;
        }

        if (used + h > avail && used > 0) flush();
        // 单个块比整页还高：直接占一页，避免死循环
        cur.push(el);
        used += h;
      }
      flush();

      if (pages.length <= 1) { out.push(sec); continue; }

      for (var p = 0; p < pages.length; p++) {
        var ns = sec.cloneNode(false);
        var na = document.createElement(art.tagName);
        if (art.className) na.className = art.className;
        na.setAttribute('style', art.getAttribute('style') || '');
        for (var k = 0; k < pages[p].length; k++) na.appendChild(pages[p][k]);
        ns.appendChild(na);
        out.push(ns);
      }
    }

    var wrap = document.querySelector('.docx-wrapper');
    if (!wrap) return secs.length;
    var host = secs[0].parentNode;
    for (var q = 0; q < secs.length; q++) if (secs[q].parentNode === host) host.removeChild(secs[q]);
    for (var q2 = 0; q2 < out.length; q2++) host.appendChild(out[q2]);
    return out.length;
  };
})();
