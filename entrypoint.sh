#!/bin/sh
# eooce/sing-box 的 nodejs 版只 spawn 一次 sbsh；sbsh 生成的 vmess 订阅 path 带 ?ed=2560。
# 订阅是 base64("vmess://" + base64(JSON)) 双层编码，这里解到 JSON 层去掉 early-data 查询串再写回。
# sing-box 内核客户端（实测 1.14.9）对带 query 的 ws path 会 404；去掉后可用，对功能无损。

fix_sub() {
  while true; do
    node -e '
const fs = require("fs");
const p = (process.env.FILE_PATH || "/app/.npm") + "/sub.txt";
try {
  const raw = fs.readFileSync(p, "utf8").trim();
  if (!raw) process.exit(0);
  const outer = Buffer.from(raw, "base64").toString("utf8");
  const m = outer.match(/^vmess:\/\/([A-Za-z0-9+\/=]+)\s*$/);
  if (!m) process.exit(0);
  const json = Buffer.from(m[1], "base64").toString("utf8");
  if (json.indexOf("?ed=") < 0) process.exit(0);
  const fixed = "vmess://" + Buffer.from(json.replace(/\?ed=\d+/g, ""), "utf8").toString("base64");
  fs.writeFileSync(p, Buffer.from(fixed, "utf8").toString("base64"));
  console.log("[fix_sub] stripped early-data from vmess subscription");
} catch (e) {}
' 2>/dev/null
    sleep 10
  done
}

fix_sub &

while true; do
  node /app/index.js
  echo "[supervisor] restarting in 10s"
  sleep 10
done