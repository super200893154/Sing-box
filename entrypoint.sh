#!/bin/sh
# eooce/sing-box 的 nodejs 版有几个坑，这里统一在容器内兜住：
# 1) 只 spawn 一次 sbsh，进程死了不会自己起来 -> 外层 while 循环重启；
# 2) 订阅 path 带 ?ed=2560，sing-box / honk 等客户端会 404 -> 去掉 early-data；
# 3) sbsh 写的 vmess scy 是 none，honk（dae 系）只认 auto / aes-128-gcm，会直接拒收节点 -> 改成 auto；
# 4) sbsh 偶发解析不到 argo 域名，订阅里 host/sni 为空 -> 从容器日志抓 trycloudflare 域名回填。
# 订阅是 base64("vmess://" + base64(JSON)) 双层编码，所有改动都在内层 JSON 上做。

fix_sub() {
  while true; do
    node -e '
const fs = require("fs");
const p = (process.env.FILE_PATH || "/app/.npm") + "/sub.txt";
const log = "/tmp/app.log";
try {
  const raw = fs.readFileSync(p, "utf8").trim();
  if (raw) {
    const outer = Buffer.from(raw, "base64").toString("utf8");
    const m = outer.match(/^vmess:\/\/([A-Za-z0-9+\/=]+)\s*$/);
    if (m) {
      let json = Buffer.from(m[1], "base64").toString("utf8");
      let changed = false;
      if (json.indexOf("?ed=") >= 0) { json = json.replace(/\?ed=\d+/g, ""); changed = true; }
      let argo = "";
      try {
        const lg = fs.readFileSync(log, "utf8");
        const mm = lg.match(/ArgoDomain:[^A-Za-z0-9]*([a-z0-9.-]+\.trycloudflare\.com)/i);
        if (mm) argo = mm[1];
      } catch (e) {}
      const obj = JSON.parse(json);
      if (obj.scy === "none") { obj.scy = "auto"; changed = true; }
      if (argo && obj.host !== argo) { obj.host = argo; obj.sni = argo; changed = true; }
      if (changed) {
        const fixed = "vmess://" + Buffer.from(JSON.stringify(obj), "utf8").toString("base64");
        fs.writeFileSync(p, Buffer.from(fixed, "utf8").toString("base64"));
        console.log("[fix_sub] subscription updated (argo=" + argo + ")");
      }
    }
  }
} catch (e) {}
' 2>/dev/null
    sleep 10
  done
}

fix_sub &

while true; do
  node /app/index.js 2>&1 | tee /tmp/app.log
  echo "[supervisor] restarting in 10s"
  sleep 10
done