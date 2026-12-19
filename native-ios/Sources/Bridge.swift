import Foundation

/// 注入到 WKWebView 的脚本：
/// 1) 在页面脚本执行前，准备好 Capacitor 兼容层，让站点 app-16.js 里的原生保存桥照常生效
/// 2) 文档加载后注入样式，隐藏网页顶栏（改由原生底部 Tab 承担导航）
/// 3) 暴露几个原生调用的小工具函数
enum Bridge {

    /// 文档开始：Capacitor 兼容 shim
    static let documentStart = #"""
(function () {
  if (!window.webkit || !window.webkit.messageHandlers || !window.webkit.messageHandlers.accNative) return;
  var seq = 0;
  var pending = {};

  function post(method, payload) {
    return new Promise(function (resolve, reject) {
      var id = 'p' + (++seq) + '_' + Date.now();
      pending[id] = { resolve: resolve, reject: reject };
      try {
        window.webkit.messageHandlers.accNative.postMessage({ id: id, method: method, payload: payload || {} });
      } catch (e) {
        delete pending[id];
        reject(e);
      }
    });
  }

  window.__accResolve = function (id, ok, data) {
    var p = pending[id];
    if (!p) return;
    delete pending[id];
    if (ok) { p.resolve(data); } else { p.reject(new Error(data || '原生处理失败')); }
  };

  function noop() { return Promise.resolve({}); }

  window.Capacitor = {
    isNativePlatform: function () { return true; },
    isPluginAvailable: function () { return true; },
    getPlatform: function () { return 'ios'; },
    convertFileSrc: function (u) { return u; },
    Plugins: {
      Filesystem: {
        writeFile: function (o) { return post('writeFile', o); },
        readFile: function () { return Promise.reject(new Error('不支持')); },
        deleteFile: noop,
        mkdir: noop
      },
      Share: {
        share: function (o) { return post('share', o); }
      },
      StatusBar: { setStyle: noop, setBackgroundColor: noop, show: noop, hide: noop },
      Keyboard: { setResizeMode: noop, setAccessoryBarVisible: noop, show: noop, hide: noop },
      App: { addListener: function () { return Promise.resolve({ remove: function () {} }); } }
    }
  };

  document.documentElement.setAttribute('data-acc-shell', 'native');
})();
"""#

    /// 文档结束：隐藏网页顶栏 + 原生交互工具
    static let documentEnd = #"""
(function () {
  try {
    var css = [
      /* 原生 Tab 承担导航时藏掉站点顶栏；进入「网页版（完整功能）」后要还原 */
      'html:not([data-acc-full="1"]) .topbar{display:none !important;}',
      'html:not([data-acc-full="1"]) .topbar-inner{display:none !important;}',
      '.acc-hide{display:none !important;}',
      'html{-webkit-text-size-adjust:100%;}',
      'body{overscroll-behavior-y:contain;}',
      '*{-webkit-tap-highlight-color:rgba(0,0,0,0);}',
      '.btn,.lg-btn{transition:transform .12s ease;}',
      '.btn:active,.lg-btn:active{transform:scale(.975);}'
    ].join('\n');
    var st = document.createElement('style');
    st.id = 'acc-native-style';
    st.textContent = css;
    (document.head || document.documentElement).appendChild(st);
  } catch (e) {}

  window.__accScrollTop = function () {
    try { window.scrollTo({ top: 0, behavior: 'smooth' }); } catch (e) { window.scrollTo(0, 0); }
    return true;
  };

  /* 模块分组：附表核查（含顶部指标、风险提示、判定结果、附表明细、核查记录）
     与报告核对（报告核对 + 生成报告）在页面上本来就是前后两段，切换 Tab 时只显示其中一段 */
  var ACC_CHK = ['kpiSec', 'chkSec', 'riskSec', 'calcNoticeSec', 'groupsSec', 'tableSec', 'tableIssueSec'];
  var ACC_CMP = ['cmpSec', 'repSec'];
  window.__accModule = function (which) {
    try {
      window.__accLastModule = (which === 'cmp') ? 'cmp' : 'chk';
      var show = which === 'cmp' ? ACC_CMP : ACC_CHK;
      var hide = which === 'cmp' ? ACC_CHK : ACC_CMP;
      hide.forEach(function (id) {
        var el = document.getElementById(id);
        if (el) el.classList.add('acc-hide');
      });
      show.forEach(function (id) {
        var el = document.getElementById(id);
        if (el) el.classList.remove('acc-hide');
      });
      /* 结果区可能由脚本动态重排，稍后再压一遍 */
      setTimeout(function () {
        hide.forEach(function (id) {
          var el = document.getElementById(id);
          if (el) el.classList.add('acc-hide');
        });
      }, 260);
      window.scrollTo(0, 0);
      return true;
    } catch (e) { return false; }
  };

  window.__accOpenRecords = function () {
    try {
      var fold = document.getElementById('btnChkFold');
      var sec = document.getElementById('histSec');
      var list = document.getElementById('historyList');
      var collapsed = false;
      if (sec) {
        var cs = window.getComputedStyle(sec);
        collapsed = cs.display === 'none' || sec.offsetHeight < 40;
      }
      if (fold && (collapsed || !(list && list.children.length))) {
        try { fold.click(); } catch (e) {}
      }
      var target = sec || list;
      setTimeout(function () {
        if (target) { try { target.scrollIntoView({ behavior: 'smooth', block: 'start' }); } catch (e) {} }
      }, 160);
      return true;
    } catch (e) { return false; }
  };

  /* 网页版（完整功能）：
     原生 Tab 模式下只显示当前模块，且站点顶栏被隐藏；整页模式下要把顶栏与全部模块还原，
     让网页版和浏览器里一模一样（顶部有 附表核查 / 报告核对 / 生成报告，左侧有模块导航） */
  var ACC_ALL = ACC_CHK.concat(ACC_CMP);
  window.__accFullMode = function (on) {
    try {
      var html = document.documentElement;
      if (on) {
        html.setAttribute('data-acc-full', '1');
        ACC_ALL.forEach(function (id) {
          var el = document.getElementById(id);
          if (el) el.classList.remove('acc-hide');
        });
        document.querySelectorAll('.acc-hide').forEach(function (el) { el.classList.remove('acc-hide'); });
        try { if (window.__buildNav) window.__buildNav(); } catch (e) {}
        return true;
      }
      html.removeAttribute('data-acc-full');
      window.__accModule(window.__accLastModule || 'chk');
      return true;
    } catch (e) { return false; }
  };

  /* 关掉当前所有浮层（全局设置、公告、各类 mask）：从网页版退出再进来不该停在旧浮层上 */
  window.__accCloseMasks = function () {
    var n = 0;
    try {
      document.querySelectorAll('.mask').forEach(function (m) {
        if (m.classList.contains('hide')) return;
        m.classList.add('hide');
        n++;
      });
    } catch (e) {}
    return n;
  };

  window.__accEnterFull = function () {
    try {
      window.__accCloseMasks();
      window.__accFullMode(true);
      window.scrollTo(0, 0);
      return true;
    } catch (e) { return false; }
  };

  window.__accClick = function (id) {
    try {
      var el = document.getElementById(id);
      if (!el) return false;
      el.click();
      return true;
    } catch (e) { return false; }
  };
})();
"""#
}
