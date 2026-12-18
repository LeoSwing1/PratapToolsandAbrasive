"""Browser checks for the storefront. Run against a local test build with motion and splash enabled."""
import os
from urllib.parse import urlsplit
from playwright.sync_api import sync_playwright

origin = os.environ.get("HARNESS_BASE", "http://127.0.0.1:3000").rstrip("/") + "/"
if urlsplit(origin).hostname not in {"localhost", "127.0.0.1", "::1"}:
    raise SystemExit("Use a local test build.")

with sync_playwright() as pw:
    browser = pw.chromium.launch(executable_path=os.environ.get("CHROME_PATH") or None)
    page = browser.new_page(viewport={"width": 400, "height": 608}, is_mobile=True, has_touch=True)
    page.set_default_timeout(8000)
    page.add_init_script("""window.intros=0;window.extraLogo=false;
      const seen=new WeakSet();
      new MutationObserver(()=>{
        const el=document.querySelector('.pt-intro-screen');
        if(el&&!seen.has(el)){seen.add(el);window.intros++}
        if(location.pathname==='/' && document.querySelector('.pt-brandload'))window.extraLogo=true;
      }).observe(document,{childList:true,subtree:true});""")
    for navigate in (lambda:page.goto(origin), page.reload):
        navigate()
        page.locator(".mk-hero").wait_for()
        page.locator(".pt-intro-screen").wait_for(state="hidden")
        assert page.evaluate("window.intros===1 && !window.extraLogo"), "Expected a single Home reveal"
    for width in (320, 360, 375, 390, 400, 414, 600, 700, 720, 768, 820, 1024, 1366):
        page.set_viewport_size({"width": width, "height": 608})
        page.evaluate("window.scrollTo({top:0,behavior:'instant'})")
        page.wait_for_timeout(110)
        issues = page.evaluate("""()=>{
          const errors=[], box=n=>n.getBoundingClientRect(), rect=s=>box(document.querySelector(s));
          if(document.documentElement.scrollWidth>innerWidth) errors.push('page overflow');
          const hero=rect('.mk-hero'),header=rect('.mk-header');
          for(const child of document.querySelectorAll('.mk-hero-copy>*')){
            const b=box(child);
            if(b.height && (b.top<Math.max(header.bottom,hero.top)-1||b.bottom>hero.bottom+1||b.right>innerWidth+1)) errors.push('hero crop');
          }
          if(innerWidth<=768){
            if(rect('.mk-nav').height) errors.push('desktop menu visible');
            const icons=[...document.querySelectorAll('.pt-menu-mobile button>svg,.pt-header-actions svg')].map(box).filter(r=>r.height);
            const y=icons.map(r=>r.top+r.height/2);
            if(y.length<4||Math.max(...y)-Math.min(...y)>1)errors.push('header alignment');
            for(const el of document.querySelectorAll('.pt-menu-mobile button,.pt-header-actions>a,.pt-cart-button')){
              if(el.offsetWidth&&(el.offsetWidth<44||el.offsetHeight<44)) errors.push('small touch target');
            }
            for(const grid of document.querySelectorAll('.mk-home .pt-reference-grid,.mk-home .mk-products,.mk-home .mk-categories')){
              const tiles=[...grid.children];
              if(tiles.some(t=>t.offsetWidth<126))errors.push('collapsed tile');
              const last=tiles[innerWidth<=560?1:2];
              if(last && Math.abs(box(last).right-box(grid).right)>2) errors.push('partial row');
              for(const selector of ['.pt-add','.pt-card-buy-now','.pt-reference-cta']){
                const line=[...grid.querySelectorAll(selector)].map(t=>box(t).bottom);
                if(Math.max(...line)-Math.min(...line)>2)errors.push(selector+' misaligned');
              }
            }
          }
          return errors;
        }""")
        assert not issues, (width, issues)
        print("PASS", width)
    browser.close()
