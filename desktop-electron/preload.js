// 预加载：不开放 Node 能力，仅暴露最小平台标识
window.addEventListener('DOMContentLoaded', () => {
  document.title = 'ACC核查';
});

window.accDesktop = {
  platform: process.platform,
  appVersion: process.env.npm_package_version || '1.0.0-beta'
};
