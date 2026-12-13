#!/bin/sh
# eooce/sing-box 的 nodejs 版只 spawn 一次 sbsh；sbsh 生成的 vmess 订阅 path 带 ?ed=2560。
# sing-box 内核客户端（实测 1.14.9）会把该 query 解析成 404，这里在订阅层去掉 early-data（对功能无损）。

fix_sub() {
  while true; do
    node -e '
const fs = require("fs");
const p = (process.env.FILE_PATH || "/app/.npm") + "/sub.txt";
try {
  const raw = fs.readFileSync(p, "utf8").trim();
  if (!raw) process.exit(0);
  const dec = Buffer.from(raw, "base64").toString("utf8");
  if (dec.indexOf("?ed=") >= 0) {
    fs.writeFileSync(p, Buffer.from(dec.replace(/\?ed=\d+/g, ""), "utf8").toString("base64"));
    console.log("[fix_sub] stripped early-data from subscription");
  }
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