// 本地验证启动页三条线路的选路逻辑（不依赖浏览器）
const fs = require('fs');
const vm = require('vm');

const html = fs.readFileSync(process.argv[2], 'utf8');
const script = html.split('<script>')[1].split('</script>')[0];

const DELAY = { 'https://acc.240513.xyz': 900, 'https://acc.v4.240513.xyz:6': 300, 'https://acc.v6.240513.xyz:8': 40 };
const DEAD = new Set((process.argv[3] || '').split(',').filter(Boolean));

function run(deadSet, store) {
  return new Promise((done) => {
    const out = { jumped: '', listShown: false, msg: [] };
    const el = (id) => ({
      id, style: {}, textContent: '',
      addEventListener() {},
      getAttribute: () => null,
      closest: () => null,
    });
    const nodes = { msg: el('msg'), state: el('state'), list: el('list'), retry: el('retry') };
    const sandbox = {
      console,
      AbortController,
      setTimeout, clearTimeout, Date, Promise, JSON,
      performance: { now: () => Date.now() },
      addEventListener() {},
      document: {
        getElementById: (id) => nodes[id],
        addEventListener() {},
      },
      localStorage: {
        getItem: (k) => (k in store ? store[k] : null),
        setItem: (k, v) => { store[k] = v; },
      },
      fetch: (url, opt) => {
        const base = Object.keys(DELAY).find((b) => url.startsWith(b));
        if (deadSet.has(base)) return Promise.reject(new Error('net'));
        return new Promise((res) => setTimeout(() => res({ ok: true }), DELAY[base]));
      },
      location: { replace: (u) => { out.jumped = u; done(out); } },
    };
    sandbox.window = sandbox;
    const t = setInterval(() => {
      out.listShown = nodes.list.style.display === 'block';
      out.cur = nodes.msg.textContent;
    }, 20);
    sandbox.setTimeout(() => { clearInterval(t); done(out); }, 6000);
    try {
      vm.runInNewContext(script, sandbox, { timeout: 5000 });
    } catch (e) {
      clearInterval(t); done({ err: String(e) });
    }
  });
}

(async () => {
  let errs = 0;
  const chk = (name, cond, extra = '') => {
    console.log((cond ? '  ok   ' : '  FAIL ') + name + (cond ? '' : ' ' + extra));
    if (!cond) errs++;
  };

  process.stdout.write('全部线路正常 → 应选最快 v6(:8)\n');
  let r = await run(new Set(), {});
  chk('选中最快线路', r.jumped === 'https://acc.v6.240513.xyz:8/', r.jumped);

  process.stdout.write('v6 挂了 → 应选 v4(:6)\n');
  r = await run(new Set(['https://acc.v6.240513.xyz:8']), {});
  chk('自动降级到 v4', r.jumped === 'https://acc.v4.240513.xyz:6/', r.jumped);

  process.stdout.write('全部不通 → 应显示手动列表\n');
  r = await run(new Set(Object.keys(DELAY)), {});
  chk('不跳转', !r.jumped, r.jumped);
  chk('列表可见', r.listShown === true);

  process.stdout.write('缓存命中（上次 v4）→ 应先试 v4\n');
  const store = { 'acc.entry.v1': JSON.stringify({ base: 'https://acc.v4.240513.xyz:6', ts: Date.now() }) };
  r = await run(new Set(), store);
  chk('走缓存线路', r.jumped === 'https://acc.v4.240513.xyz:6/', r.jumped);

  process.stdout.write('缓存线路也挂了 → 应回落并发探活\n');
  r = await run(new Set(['https://acc.v4.240513.xyz:6']), { 'acc.entry.v1': JSON.stringify({ base: 'https://acc.v4.240513.xyz:6', ts: Date.now() }) });
  chk('回落选最快', r.jumped === 'https://acc.v6.240513.xyz:8/', r.jumped);

  console.log(errs ? `\n${errs} 项失败` : '\n全部通过');
  process.exit(errs ? 1 : 0);
})();
