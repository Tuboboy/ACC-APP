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
      '.topbar{display:none !important;}',
      '.topbar-inner{display:none !important;}',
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
