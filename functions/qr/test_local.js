// Local test: renders the 4 formats with the installed Edge/Chrome.
// node qr/test_local.js
"use strict";
const fs = require("fs");
const path = require("path");
const { renderSellerQr } = require("./generate");

const exe = process.env.CHROME_PATH ||
  "C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe";

(async () => {
  for (const lang of ["de", "ar"]) {
    const t = Date.now();
    const files = await renderSellerQr(
        { name: "Restaurant Zaytoun", district: "Bockenheim", slug: "zaytoun", lang, category: "taste" },
        { executablePath: exe, headless: true, args: ["--no-sandbox"] });
    const dir = path.join(process.argv[2] || path.join(__dirname, "..", "..", "qr_test_out"), lang);
    fs.mkdirSync(dir, { recursive: true });
    for (const [k, buf] of Object.entries(files)) {
      fs.writeFileSync(path.join(dir, k + (k.endsWith("preview") || k === "post" || k === "story" ? ".png" : ".pdf")), buf);
    }
    console.log(lang, "ok", Object.keys(files).join(","), (Date.now() - t) + "ms");
  }
})().catch((e) => { console.error(e); process.exit(1); });
