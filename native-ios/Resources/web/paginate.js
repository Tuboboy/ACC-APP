/* Word 预览补强：表格框线兜底 + 真 A4 分页（表格跨页拆行、表头自动重复）
   为什么自己做：docx-preview 不会在表格内部断页，长表会整张撑在一页里，
   而 iOS 的 QuickLook 又没有分页。这里按页高把内容切页，视觉上等同电脑端 Word。

   大文件策略（5MB+ / 几千行表格）：
   1) 拆表只复制需要的那几行，不再整表 clone 后删行；
   2) 一节一节处理，每节处理完立刻让出主线程，页面边排边出、能报进度；
   3) 新的页节插进去成功后才删原节，中途出错原内容还在，不会白屏。 */

(function () {
  // 表格完全没有框线（或框线淡到看不见）时补上黑细线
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
      var m = /rgba?\((\d+),\s*(\d+),\s*(\d+)/.exec(col);
      var light = m && (+m[1] > 198 && +m[2] > 198 && +m[3] > 198);
      if (w < 0.4 || light) t.classList.add('docx-grid');
    }
  }

  function px(v) { var n = parseFloat(v); return isFinite(n) ? n : 0; }

  function rowsOf(tbl) {
    var list = tbl.tBodies && tbl.tBodies.length ? tbl.tBodies[0].rows : tbl.rows;
    return Array.prototype.slice.call(list || []);
  }

  function headerRowsOf(tbl) {
    if (tbl.tHead && tbl.tHead.rows.length) return Array.prototype.slice.call(tbl.tHead.rows);
    return [];
  }

  /* 只复制表格外壳（tblPr / colgroup / thead / caption），不复制几千行数据 */
  function tableShell(tbl) {
    var t = tbl.cloneNode(false);
    var kids = tbl.children;
    for (var i = 0; i < kids.length; i++) {
      var k = kids[i];
      var tag = k.tagName;
      if (tag === 'THEAD' || tag === 'COLGROUP' || tag === 'CAPTION') {
        t.appendChild(k.cloneNode(true));
      } else if (tag === 'TBODY') {
        var tb = document.createElement('tbody');
        for (var a = 0; a < k.attributes.length; a++) {
          tb.setAttribute(k.attributes[a].name, k.attributes[a].value);
        }
        t.appendChild(tb);
      }
    }
    return t;
  }

  function bodyOf(t) { return (t.tBodies && t.tBodies.length) ? t.tBodies[0] : t; }

  // 从整张表里取一段行，组成一张新表（保留表头；修正跨页的 rowspan）
  function sliceTable(tbl, dataRows, from, count, headRows) {
    var t = tableShell(tbl);
    var body = bodyOf(t);

    // 续页补一行表头（原表没有 thead 的情况）
    if (from > 0 && headRows.length === 0 && dataRows[0]) {
      body.appendChild(dataRows[0].cloneNode(true));
    }

    var end = Math.min(dataRows.length, from + count);
    for (var i = from; i < end; i++) body.appendChild(dataRows[i].cloneNode(true));

    // 跨页的合并单元格：把 rowspan 收到本页范围内
    var rows = Array.prototype.slice.call(body.rows);
    var total = rows.length;
    for (var r = 0; r < total; r++) {
      var cells = rows[r].cells;
      for (var c = 0; c < cells.length; c++) {
        var cell = cells[c];
        var rs = parseInt(cell.getAttribute('rowspan') || '1', 10);
        if (rs > 1 && r + rs > total) cell.setAttribute('rowspan', String(total - r));
      }
    }
    return t;
  }

  /* 把一节按 A4 页高拆成若干节；只有一页时返回 null（不用动） */
  function paginateSection(sec) {
    var art = sec.querySelector('article') || sec;
    var cs = getComputedStyle(sec);
    var pageH = px(cs.minHeight) || px(cs.height) || 1123;
    var padT = px(cs.paddingTop), padB = px(cs.paddingBottom);
    /* docx-preview 会给页面加 CSS zoom 做宽度自适应：样式里的尺寸是未缩放的，
       量出来（getBoundingClientRect）的是缩放后的。两边必须统一到同一坐标系，
       否则会按“放大后的行高 + 未缩放页高”算，一页塞进两倍的行、内容溢出页面。 */
    var wCss = px(cs.width), wRect = sec.getBoundingClientRect().width;
    var k = (wCss > 50 && wRect > 50) ? (wRect / wCss) : 1;
    if (!isFinite(k) || k <= 0) k = 1;

    var avail = (pageH - padT - padB) * k;
    if (avail < 200) avail = (pageH - 120) * k;

    var contentH = art.scrollHeight || art.offsetHeight;
    if (contentH * k <= avail + 2) return null;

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
        if (!headRows.length && dataRows.length) headH = dataRows[0].getBoundingClientRect().height;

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
          cur.push(sliceTable(el, dataRows, idx, take, headRows));
          used += sum + (idx > 0 || used > 0 ? headH : 0);
          idx += take;
          if (idx < dataRows.length) flush();
        }
        continue;
      }

      if (used + h > avail && used > 0) flush();
      cur.push(el.cloneNode(true));
      used += h;
    }
    flush();

    if (pages.length <= 1) return null;

    var result = [];
    for (var p = 0; p < pages.length; p++) {
      var ns = sec.cloneNode(false);
      var na = document.createElement(art.tagName);
      if (art.className) na.className = art.className;
      na.setAttribute('style', art.getAttribute('style') || '');
      for (var k = 0; k < pages[p].length; k++) na.appendChild(pages[p][k]);
      ns.appendChild(na);
      result.push(ns);
    }
    return result;
  }

  window.accFixBorders = fixBorders;

  /* 逐节分页：每节处理完插进 DOM、删掉原节，然后让出主线程 */
  window.accPaginateDocxAsync = function (onProgress) {
    var secs = Array.prototype.slice.call(document.querySelectorAll('section.docx'));
    if (!secs.length) return Promise.resolve(0);

    var pagesTotal = 0;
    var i = -1;

    return new Promise(function (resolve) {
      function next() {
        i++;
        if (i >= secs.length) { resolve(pagesTotal); return; }
        var sec = secs[i];
        if (!sec.parentNode) { next(); return; }

        var built = null;
        try { built = paginateSection(sec); } catch (e) { built = null; }

        if (built && built.length > 1) {
          var host = sec.parentNode;
          for (var k = 0; k < built.length; k++) host.insertBefore(built[k], sec);
          host.removeChild(sec);
          pagesTotal += built.length;
        } else {
          pagesTotal += 1;
        }

        if (onProgress) { try { onProgress(pagesTotal, secs.length); } catch (e) {} }
        setTimeout(next, 0);
      }
      setTimeout(next, 0);
    });
  };

  // 同步兼容入口：内部照样分片，只是不回调进度
  window.accPaginateDocx = function () {
    window.accPaginateDocxAsync(null);
    return 0;
  };
})();
