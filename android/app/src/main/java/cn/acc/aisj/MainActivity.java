package cn.acc.aisj;

import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.webkit.WebView;

import androidx.activity.EdgeToEdge;

import com.getcapacitor.BridgeActivity;

/**
 * 安卓壳：除网页端外不设登录有效期。
 *
 * 服务端会话是「15 分钟滑动过期 + 进程内存态」，网页端照旧按这个规则走。
 * 原生端要做到「只有主动退出登录或服务器重启才失效」，这里做两件事：
 * 1. 保活：登录态下定时用当前 Cookie 请求 /api/sess，把滑动过期一路往后推；
 * 2. 免登录：登录成功时把账号密码记在本机（与站点「记住密码」同一套编码，存 localStorage），
 *    之后重开 App 或会话过期被踢回登录页时，自动回填并点一次登录，用户看不到登录页。
 * 主动退出登录（页面调 /api/logout）会清掉记下的凭据，避免刚退出又被自动登回来。
 *
 * 注入的脚本按页面上下文幂等：每次导航后 window 标记会重置，下一次 tick 会重新挂钩 fetch。
 */
public class MainActivity extends BridgeActivity {

    /** 轮询间隔：既要让登录页尽快自动登录，也不能太频繁 */
    private static final long TICK_MS = 5000L;
    /** 保活间隔：服务端 15 分钟滑动过期，4 分钟打一枪留足余量 */
    private static final long KEEPALIVE_MS = 240000L;

    private final Handler handler = new Handler(Looper.getMainLooper());

    private final Runnable tick = new Runnable() {
        @Override
        public void run() {
            injectSessionScript();
            handler.postDelayed(this, TICK_MS);
        }
    };

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        EdgeToEdge.enable(this);
    }

    @Override
    public void onResume() {
        super.onResume();
        handler.removeCallbacks(tick);
        handler.post(tick);
    }

    @Override
    public void onPause() {
        handler.removeCallbacks(tick);
        super.onPause();
    }

    @Override
    public void onDestroy() {
        handler.removeCallbacks(tick);
        super.onDestroy();
    }

    private void injectSessionScript() {
        try {
            WebView view = getBridge() != null ? getBridge().getWebView() : null;
            if (view == null) return;
            view.evaluateJavascript(sessionScript(), null);
        } catch (Exception ignored) {
            // 页面还没加载好时注入失败属于正常，下一轮再来
        }
    }

    private String sessionScript() {
        return "(function(){"
                + "var RAW='acc_auto_creds',KA='" + KEEPALIVE_MS + "';"
                + "function tick(){try{"
                + "var n=Date.now();if(!window.__accKA)window.__accKA=n;"
                + "if(n-window.__accKA>=Number(KA)){window.__accKA=n;"
                + "if(location.pathname.indexOf('/login')<0){try{fetch('/api/sess',{credentials:'same-origin',cache:'no-store'});}catch(e){}}}"
                + "if(location.pathname.indexOf('/login')>=0){"
                + "if(sessionStorage.getItem('acc_autologin')==='1')return;"
                + "var c=readCreds();"
                + "if(!c||!c.name||!c.pwd)return;"
                + "var a=document.getElementById('lgAcc'),b=document.getElementById('lgPwd'),go=document.getElementById('lgGo');"
                + "if(!a||!b||!go)return;"
                + "if(!a.value)a.value=c.name;if(!b.value)b.value=c.pwd;"
                + "sessionStorage.setItem('acc_autologin','1');"
                + "setTimeout(function(){try{go.click();}catch(e){}},150);"
                + "}"
                + "}catch(e){}}"
                + "function readCreds(){"
                + "try{var raw=localStorage.getItem(RAW);"
                + "if(raw){var o=JSON.parse(decodeURIComponent(atob(raw)));if(o&&o.name&&o.pwd)return{name:o.name,pwd:o.pwd};}}catch(e){}"
                + "try{var r2=localStorage.getItem('wudi_remember_v1');"
                + "if(r2){var s=r2.split('').reverse().join('');var o2=JSON.parse(decodeURIComponent(atob(s)));"
                + "if(o2&&o2.a&&o2.p)return{name:o2.a,pwd:o2.p};}}catch(e){}"
                + "return null;}"
                + "if(!window.__accPatched){window.__accPatched=1;"
                + "var of=window.fetch;"
                + "if(of){window.fetch=function(input,init){"
                + "try{var url=(typeof input==='string')?input:((input&&input.url)||'');"
                + "var body=init&&init.body;"
                + "var p=of.apply(this,arguments);"
                + "if(url.indexOf('/api/login')>=0){"
                + "p.then(function(r){try{"
                + "if(r&&r.status===200&&body){var o=JSON.parse(String(body));"
                + "if(o&&o.name&&o.pwd){localStorage.setItem(RAW,btoa(encodeURIComponent(JSON.stringify({name:o.name,pwd:o.pwd}))));}}"
                + "}catch(e){}});}"
                + "if(url.indexOf('/api/logout')>=0){"
                + "p.then(function(r){try{localStorage.removeItem(RAW);sessionStorage.removeItem('acc_autologin');}catch(e){}});}"
                + "return p;"
                + "}catch(e){return of.apply(this,arguments);}};}"
                + "}"
                + "tick();"
                + "})();";
    }
}
