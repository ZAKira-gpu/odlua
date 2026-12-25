/**
 * Seller QR: renders the odlua template (qr/template.html) in headless
 * Chrome and returns the 4 formats + previews. Every QR is decoded before
 * the files are returned; a mismatch throws.
 *
 * Formats (DEV-NOTES-QR.md):
 *   post   1080×1350 PNG   s=p
 *   story  1080×1920 PNG   s=s
 *   table  A6 PDF          s=t
 *   poster A3 PDF          s=w
 */
/* eslint-env browser */
"use strict";

const path = require("path");
const { pathToFileURL } = require("url");

const LINK_HOST = "go.odlua.com";
const LANGS = ["de", "en", "fr", "ar"];
const CATEGORIES = ["taste", "discover", "share"];

const FORMATS = {
  post: { w: 1080, h: 1350, s: "p", kind: "png" },
  story: { w: 1080, h: 1920, s: "s", kind: "png" },
  table: { w: 397, h: 559, s: "t", kind: "pdf", page: { width: "105mm", height: "148mm" } },
  poster: { w: 1123, h: 1587, s: "w", kind: "pdf", page: { width: "297mm", height: "420mm" } },
};

const linkFor = (slug, s) => `https://${LINK_HOST}/${slug}?s=${s}`;

// Decodes the QR inside the rendered card and returns its text.
async function decodeQr(page) {
  const jsQR = require("jsqr");
  const { PNG } = require("pngjs");
  const card = await page.$("svg[aria-label=\"QR-Code\"]");
  if (!card) throw new Error("QR element not found");
  const box = await card.boundingBox();
  // Include part of the white card around the code as quiet zone.
  const pad = Math.max(8, box.width * 0.08);
  const buf = await page.screenshot({
    type: "png",
    clip: { x: box.x - pad, y: box.y - pad, width: box.width + 2 * pad, height: box.height + 2 * pad },
  });
  const png = PNG.sync.read(Buffer.from(buf));
  const res = jsQR(new Uint8ClampedArray(png.data), png.width, png.height, { inversionAttempts: "dontInvert" });
  return res ? res.data : null;
}

/**
 * @param {object} seller {name, district, slug, lang, category}
 * @param {object} launchOpts puppeteer-core launch options
 * @return {Promise<object>} {post, story, table, poster, post_preview...}: Buffers
 */
async function renderSellerQr(seller, launchOpts) {
  const puppeteer = require("puppeteer-core");
  const lang = LANGS.includes(seller.lang) ? seller.lang : "de";
  const category = CATEGORIES.includes(seller.category) ? seller.category : "taste";
  const slug = String(seller.slug || "").toLowerCase();
  if (!/^[a-z0-9-]{2,40}$/.test(slug)) throw new Error("Invalid slug");

  const template = pathToFileURL(path.join(__dirname, "template.html")).href;
  const browser = await puppeteer.launch(launchOpts);
  const out = {};
  try {
    for (const [format, f] of Object.entries(FORMATS)) {
      const page = await browser.newPage();
      const scale = f.kind === "pdf" ? 2 : 1;
      await page.setViewport({ width: f.w, height: f.h, deviceScaleFactor: scale });
      const q = new URLSearchParams({
        name: seller.name || "",
        district: seller.district || "",
        slug, lang, category, format,
      });
      await page.goto(`${template}?${q}`, { waitUntil: "networkidle0", timeout: 60000 });
      await page.evaluate(async () => {
        await document.fonts.ready;
        await Promise.all([...document.images].map((i) => i.complete ? null :
          new Promise((r) => {
            i.onload = r;
            i.onerror = r;
          })));
      });

      const expected = linkFor(slug, f.s);
      const decoded = await decodeQr(page);
      if (decoded !== expected) {
        throw new Error(`QR check failed for ${format}: got "${decoded}", expected "${expected}"`);
      }

      if (f.kind === "png") {
        out[format] = Buffer.from(await page.screenshot({
          type: "png", clip: { x: 0, y: 0, width: f.w, height: f.h },
        }));
      } else {
        out[format] = Buffer.from(await page.pdf({
          ...f.page, printBackground: true, pageRanges: "1",
          margin: { top: 0, right: 0, bottom: 0, left: 0 },
        }));
        // Small image of the PDF for the preview in the app.
        await page.setViewport({ width: f.w, height: f.h, deviceScaleFactor: 1 });
        out[`${format}_preview`] = Buffer.from(await page.screenshot({
          type: "png", clip: { x: 0, y: 0, width: f.w, height: f.h },
        }));
      }
      await page.close();
    }
  } finally {
    await browser.close();
  }
  return out;
}

// Lowercase ASCII slug from a business name ("Café Zaytoun" → "cafe-zaytoun").
function slugBase(name) {
  const s = String(name || "")
      .normalize("NFKD").replace(/[\u0300-\u036f]/g, "")
      .replace(/ß/g, "ss").replace(/æ/g, "ae").replace(/ø/g, "o").replace(/œ/g, "oe")
      .toLowerCase()
      .replace(/&/g, " and ")
      .replace(/[^a-z0-9]+/g, "-")
      .replace(/^-+|-+$/g, "")
      .slice(0, 30)
      .replace(/-+$/g, "");
  return s.length >= 2 ? s : "";
}

const RESERVED_SLUGS = new Set([
  "well-known", "api", "admin", "app", "apps", "store", "go", "www", "index", "odlua", "privacy",
  "terms", "help", "support", "login", "signup", "seller", "sellers", "download", "assets", "static",
]);

module.exports = { renderSellerQr, slugBase, RESERVED_SLUGS, FORMATS, LANGS, linkFor, LINK_HOST };
