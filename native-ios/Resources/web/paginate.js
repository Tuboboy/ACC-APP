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

    /* 页眉页脚是挤在页边距里的：页眉比上边距还高（带 logo、多行、带横线）时，
       正文要给它们让位，否则第一行会压在页眉上 */
    var hdEl = sec.querySelector('header'), ftEl = sec.querySelector('footer');
    var hdH = hdEl ? hdEl.getBoundingClientRect().height : 0;
    var ftH = ftEl ? ftEl.getBoundingClientRect().height : 0;
    if (hdH > padT * k) avail -= (hdH - padT * k);
    if (ftH > padB * k) avail -= (ftH - padB * k);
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
      /* 页眉 / 页脚是 section 的兄弟节点（docx-preview 用负 margin 顶到页边距里），
         必须照原顺序一起搬过去，否则一分页就全丢了 */
      var kids = Array.prototype.slice.call(sec.children);
      for (var q = 0; q < kids.length; q++) {
        var kid = kids[q];
        if (kid === art) { ns.appendChild(na); }
        else if (kid.classList && kid.classList.contains('acc-wm')) { continue; }
        else { ns.appendChild(kid.cloneNode(true)); }
      }
      if (!na.parentNode) ns.appendChild(na);
      result.push(ns);
    }
    return result;
  }


  /* ---------------- 水印 ----------------
     Word 的水印不是正文，而是画在页眉里的 VML 图形：
       文字水印  <v:shape ...><v:textpath string="受控文本"/></v:shape>
       图片水印  <v:shape ...><v:imagedata r:id="rId1"/></v:shape>
     docx-preview 完全不解析 VML，所以预览里一点水印都没有。
     这里直接从 docx 包里读页眉 XML（+ 页眉 rels 里的图片），
     取出文字/图片、宽高、旋转角，再用 CSS 叠在每一页的正文下面（和 Word 一样压字不挡字）。 */

  function unesc(v) {
    return String(v).replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>')
      .replace(/&quot;/g, '"').replace(/&apos;/g, "'");
  }

  function parseVmlWatermark(xml) {
    var blocks = String(xml).split('<v:shape');
    for (var i = 1; i < blocks.length; i++) {
      var blk = blocks[i].split('</v:shape>')[0];
      var st = /style="([^"]*)"/.exec(blk);
      var style = st ? st[1] : '';
      var wPt = (function () { var r = /width:\s*([\d.]+)pt/.exec(style); return r ? parseFloat(r[1]) : 0; })();
      var hPt = (function () { var r = /height:\s*([\d.]+)pt/.exec(style); return r ? parseFloat(r[1]) : 0; })();
      var rot = (function () { var r = /rotation:\s*(-?[\d.]+)/.exec(style); return r ? parseFloat(r[1]) : 0; })();
      if (!isFinite(rot)) rot = 0;
      var op = 1;
      var fo = /<v:fill[^>]*opacity="([\d.]+)"/.exec(blk);
      if (fo) {
        var v = parseFloat(fo[1]);
        if (isFinite(v) && v > 0 && v <= 1) op = Math.min(1, v);
      }

      // 文字水印
      var tp = /<v:textpath[^>]*string="([^"]*)"/.exec(blk);
      if (tp && unesc(tp[1]).trim()) {
        var color = '#c0c0c0';
        var fc = /fillcolor="([^"]+)"/.exec(blk) || /<v:fill[^>]*color="([^"]+)"/.exec(blk);
        if (fc && fc[1] && fc[1].toLowerCase() !== 'none') color = fc[1];
        return { kind: 'text', text: unesc(tp[1]), wPt: wPt, hPt: hPt, rot: rot,
                 color: color, opacity: Math.max(op, 0.55) };
      }

      // 图片水印
      var img = /<v:imagedata[^>]*r:id="([^"]+)"/.exec(blk);
      if (img) {
        return { kind: 'img', rId: img[1], wPt: wPt, hPt: hPt, rot: rot,
                 opacity: Math.max(op, 0.35) };
      }
    }
    return null;
  }

  /// 页眉 rels → 图片在包里的路径（media/image1.png 之类）
  function resolveRel(xml, rId) {
    var re = new RegExp('<Relationship[^>]*Id="' + rId + '"[^>]*>', 'i');
    var tag = re.exec(xml);
    if (!tag) {
      // 属性顺序不固定时再放宽一次
      var all = String(xml).split('<Relationship').filter(function (x) { return x.indexOf(rId) >= 0; });
      tag = all.length ? [all[0]] : null;
    }
    if (!tag) return '';
    var t = /Target="([^"]+)"/.exec(tag[0]);
    if (!t) return '';
    var p = unesc(t[1]).replace(/^\.\//, '');
    return p.indexOf('/') === 0 ? p.slice(1) : 'word/' + p;
  }

  function mimeOf(path) {
    var e = (path.split('.').pop() || '').toLowerCase();
    if (e === 'png') return 'image/png';
    if (e === 'gif') return 'image/gif';
    if (e === 'svg') return 'image/svg+xml';
    if (e === 'bmp') return 'image/bmp';
    return 'image/jpeg';
  }

  function paintWatermark(wm) {
    var secs = document.querySelectorAll('section.docx');
    for (var i = 0; i < secs.length; i++) {
      var sec = secs[i];
      var old = sec.querySelector('.acc-wm');
      if (old && old.parentNode) old.parentNode.removeChild(old);
      if (getComputedStyle(sec).position === 'static') sec.style.position = 'relative';

      var box = document.createElement('div');
      box.className = 'acc-wm';
      box.setAttribute('aria-hidden', 'true');
      box.style.cssText = 'position:absolute;left:0;top:0;right:0;bottom:0;overflow:hidden;' +
                          'pointer-events:none;z-index:0;';
      sec.appendChild(box);

      if (wm.kind === 'img') {
        var im = document.createElement('img');
        im.src = wm.src;
        im.style.cssText = 'position:absolute;left:50%;top:50%;transform-origin:center center;' +
                           'opacity:' + wm.opacity + ';';
        var tw = (wm.wPt && wm.wPt > 10) ? wm.wPt * 4 / 3 : sec.clientWidth * 0.6;
        var th = (wm.hPt && wm.hPt > 10) ? wm.hPt * 4 / 3 : 0;
        im.style.width = tw + 'px';
        if (th > 0) im.style.height = th + 'px';
        im.style.transform = 'translate(-50%,-50%) rotate(' + (isFinite(wm.rot) ? wm.rot : 0) + 'deg)';
        box.appendChild(im);
      } else {
        var sp = document.createElement('span');
        sp.textContent = wm.text;
        sp.style.cssText = 'position:absolute;left:50%;top:50%;white-space:nowrap;' +
                           'font-family:"Songti SC","STSong",serif;line-height:1;' +
                           'color:' + wm.color + ';opacity:' + wm.opacity + ';' +
                           'transform-origin:center center;';
        box.appendChild(sp);
        /* 按 VML 图形的宽度反推字号：先量 100px 时的宽度，再按比例缩放 */
        sp.style.fontSize = '100px';
        var natural = sp.getBoundingClientRect().width;
        if (!natural || !isFinite(natural)) natural = 600;
        var target = (wm.wPt && wm.wPt > 10) ? wm.wPt * 4 / 3 : sec.clientWidth * 0.82;
        var fs = 100 * target / natural;
        if (!isFinite(fs) || fs <= 0) fs = 40;
        fs = Math.min(fs, 190);
        sp.style.fontSize = fs + 'px';
        sp.style.transform = 'translate(-50%,-50%) rotate(' + (isFinite(wm.rot) ? wm.rot : 0) + 'deg)';
      }

      /* 正文和页眉页脚都压在水印上面：水印只在纸面之上、字之下 */
      var art = sec.querySelector('article');
      if (art) { art.style.position = 'relative'; art.style.zIndex = '1'; }
      var hd = sec.querySelector('header'), ft = sec.querySelector('footer');
      if (hd) { hd.style.position = 'relative'; hd.style.zIndex = '2'; }
      if (ft) { ft.style.position = 'relative'; ft.style.zIndex = '2'; }
    }
  }

  /// 传入 docx 的 ArrayBuffer；找到页眉里的水印（文字或图片）就画到每一页上
  window.accApplyWatermark = function (buf) {
    if (!window.JSZip || !buf) return Promise.resolve(false);
    var zip = null;
    return window.JSZip.loadAsync(buf).then(function (z) {
      zip = z;
      var names = [];
      zip.forEach(function (path) {
        if (/^word\/header[^/]*\.xml$/i.test(path)) names.push(path);
      });
      if (!names.length) return null;
      return Promise.all(names.map(function (n) { return zip.file(n).async('string'); }))
        .then(function (list) {
          for (var i = 0; i < list.length; i++) {
            var wm = parseVmlWatermark(list[i]);
            if (!wm) continue;
            if (wm.kind === 'img') {
              var relPath = 'word/_rels/' + names[i].split('/').pop() + '.rels';
              var relFile = zip.file(relPath);
              if (!relFile) continue;
              var rId = wm.rId;
              return relFile.async('string').then(function (rels) {
                var target = resolveRel(rels, rId);
                var f = target ? zip.file(target) : null;
                if (!f) return false;
                return f.async('base64').then(function (b64) {
                  wm.src = 'data:' + mimeOf(target) + ';base64,' + b64;
                  paintWatermark(wm);
                  return true;
                });
              });
            }
            paintWatermark(wm);
            return true;
          }
          return false;
        });
    }).catch(function () { return false; });
  };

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
