#!/bin/sh
# eooce/sing-box 的 nodejs 版有几个坑，这里统一在容器内兜住：
# 1) 只 spawn 一次 sbsh，进程死了不会自己起来 -> 外层 while 循环重启；
# 2) 订阅 path 带 ?ed=2560，sing-box / honk 等客户端会 404 -> 去掉 early-data；
# 3) sbsh 写的 vmess scy 是 none，honk（dae 系）只认 auto / aes-128-gcm，会直接拒收节点 -> 改成 auto；
# 4) sbsh 偶发解析不到 argo 域名，订阅里 host/sni 为空 -> 直接从 cloudflared 进程持有的 fd 里读
#    （sbsh 会把记录域名的那份日志删掉，但 fd 还指向同一个 inode，仍可读），再兜底扫文件。
# 订阅是 base64("vmess://" + base64(JSON)) 双层编码，所有改动都在内层 JSON 上做。

fix_sub() {
  while true; do
    node -e '
const fs = require("fs");
const { execSync } = require("child_process");
const p = (process.env.FILE_PATH || "/app/.npm") + "/sub.txt";
const RE = /([a-z0-9-]+\.trycloudflare\.com)/i;

function argoFromProcesses() {
  try {
    const ps = execSync("ps -eo pid,args", { encoding: "utf8", timeout: 3000 });
    for (const line of ps.split("\n")) {
      if (!/cloudflared/i.test(line)) continue;
      const pid = line.trim().split(/\s+/)[0];
      for (const fd of ["1", "2"]) {
        const path = "/proc/" + pid + "/fd/" + fd;
        try {
          const tgt = fs.readlinkSync(path);
          if (!tgt.startsWith("/")) continue;
          const st = fs.statSync(path);
          if (!st.isFile() || st.size > 5 * 1024 * 1024) continue;
          const m = fs.readFileSync(path, "utf8").match(RE);
          if (m) return m[1];
        } catch (e) {}
      }
    }
  } catch (e) {}
  return "";
}

function argoFromFiles() {
  const cands = ["/tmp/app.log"];
  for (const d of ["/app/.npm", "/app", "/tmp"]) {
    try {
      for (const n of fs.readdirSync(d)) {
        const f = d + "/" + n;
        try {
          const st = fs.statSync(f);
          if (!st.isFile() || st.size > 2 * 1024 * 1024) continue;
          cands.push(f);
        } catch (e) {}
      }
    } catch (e) {}
  }
  for (const f of cands) {
    try {
      const m = fs.readFileSync(f, "utf8").match(RE);
      if (m) return m[1];
    } catch (e) {}
  }
  return "";
}

try {
  const raw = fs.readFileSync(p, "utf8").trim();
  if (raw) {
    const outer = Buffer.from(raw, "base64").toString("utf8");
    const m = outer.match(/^vmess:\/\/([A-Za-z0-9+\/=]+)\s*$/);
    if (m) {
      let json = Buffer.from(m[1], "base64").toString("utf8");
      let changed = false;
      if (json.indexOf("?ed=") >= 0) { json = json.replace(/\?ed=\d+/g, ""); changed = true; }
      const argo = argoFromProcesses() || argoFromFiles();
      const obj = JSON.parse(json);
      if (obj.scy === "none") { obj.scy = "auto"; changed = true; }
      if (argo && obj.host !== argo) { obj.host = argo; obj.sni = argo; changed = true; }
      if (changed) {
        const fixed = "vmess://" + Buffer.from(JSON.stringify(obj), "utf8").toString("base64");
        fs.writeFileSync(p, Buffer.from(fixed, "utf8").toString("base64"));
        console.log("[fix_sub] updated argo=" + argo);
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