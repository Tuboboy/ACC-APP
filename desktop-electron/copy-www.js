// 打包前把仓库根 www/ 兜底选路页拷入本工程，供 electron-builder 打入安装包
const fs = require('fs');
const path = require('path');

const src = path.join(__dirname, '..', 'www');
const dst = path.join(__dirname, 'www');

fs.rmSync(dst, { recursive: true, force: true });
fs.cpSync(src, dst, { recursive: true });
console.log('www copied ->', dst);
