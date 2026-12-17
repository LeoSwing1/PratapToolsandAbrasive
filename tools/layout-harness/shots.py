#!/usr/bin/env python3
"""Screenshot the running storefront at the required breakpoints.

Usage: python3 tools/layout-harness/shots.py <outdir> [width:path ...]
Defaults to every public page at 320/360/375/390/414/768/1440.
"""
import sys, os, json
from playwright.sync_api import sync_playwright

BASE = os.environ.get("HARNESS_BASE", "http://localhost:3000")
WIDTHS = [int(w) for w in os.environ.get("WIDTHS", "320,360,375,390,414,768,1440").split(",")]
PAGES = os.environ.get("PAGES", "/,/shop,/reference-catalogue,/combos,/track,/enquire,/cart").split(",")

out = sys.argv[1] if len(sys.argv) > 1 else "shots"
only = sys.argv[2:] if len(sys.argv) > 2 else None
os.makedirs(out, exist_ok=True)

report = []
with sync_playwright() as pw:
    browser = pw.chromium.launch(executable_path="/usr/bin/google-chrome",
                                 args=["--no-sandbox", "--disable-dev-shm-usage"])
    for width in WIDTHS:
        ctx = browser.new_context(viewport={"width": width, "height": 900},
                                  device_scale_factor=2 if width < 500 else 1,
                                  is_mobile=width < 500, has_touch=width < 500)
        page = ctx.new_page()
        page.add_init_script("try{sessionStorage.setItem('pt-intro-seen','1')}catch(e){}")
        for path in PAGES:
            if only and path not in only:
                continue
            name = (path.strip("/").replace("/", "_") or "home")
            try:
                page.goto(BASE + path, wait_until="networkidle", timeout=45000)
            except Exception as exc:
                report.append({"path": path, "width": width, "error": str(exc)[:160]})
                continue
            page.wait_for_timeout(700)
            # Horizontal overflow detection against the real layout.
            overflow = page.evaluate("""() => {
              const de = document.documentElement;
              const bad = [];
              for (const el of document.querySelectorAll('body *')) {
                const r = el.getBoundingClientRect();
                if (r.width === 0 || r.height === 0) continue;
                if (r.right > de.clientWidth + 1 || r.left < -1) {
                  bad.push({tag: el.tagName.toLowerCase(),
                            cls: (el.className && el.className.baseVal !== undefined ? el.className.baseVal : el.className || '').toString().slice(0,80),
                            left: Math.round(r.left), right: Math.round(r.right)});
                }
                if (bad.length > 14) break;
              }
              return {scrollW: de.scrollWidth, clientW: de.clientWidth, docH: de.scrollHeight, bad};
            }""")
            page.screenshot(path=os.path.join(out, f"{name}-{width}.png"), full_page=True)
            report.append({"path": path, "width": width, **overflow})
        ctx.close()
    browser.close()

with open(os.path.join(out, "report.json"), "w") as fh:
    json.dump(report, fh, indent=1)

for row in report:
    if row.get("error"):
        print(f"ERROR {row['path']} @{row['width']}: {row['error']}")
    else:
        flag = "OVERFLOW" if row["scrollW"] > row["clientW"] + 1 else "ok      "
        print(f"{flag} {row['path']:<22} @{row['width']:<5} scrollW={row['scrollW']:<5} docH={row['docH']:<6} offenders={len(row['bad'])}")
