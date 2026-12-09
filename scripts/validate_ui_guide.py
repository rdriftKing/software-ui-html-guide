"""
Validate a generated two-layer Software UI HTML Operation Guide and optionally render a headless Edge/Chrome preview screenshot.

Checks:
  1. Optional: all SymbolConfiguration variables in --xvp appear in --html (100% coverage)
  2. Optional: all PDF #page=NNN links point to valid pages in --pdf (if pymupdf installed)
  3. Visual callout hard rules: hollow red boxes (no translucent red fill) and no dark dimming <mask>
  4. Balanced HTML structural tags and valid JS onclick / jumpToItem targets
  5. Optional: headless Edge/Chrome screenshot for direct visual inspection
"""
import argparse
import os
import re
import subprocess
import sys


def main():
    ap = argparse.ArgumentParser(description="Validate a generated two-layer Software UI HTML Operation Guide")
    ap.add_argument("--html", required=True, help="Path to generated HTML guide")
    ap.add_argument("--xvp", default="", help="Optional path to source .xvp Panel for 100%% symbol coverage check")
    ap.add_argument("--pdf", default="", help="Optional path to referenced PDF for #page= range validation")
    ap.add_argument("--screenshot", default="", help="Optional output PNG path for headless Edge visual preview")
    ap.add_argument("--width", type=int, default=1440, help="Preview viewport width (default 1440)")
    ap.add_argument("--height", type=int, default=1400, help="Preview viewport height (default 1400)")
    args = ap.parse_args()

    html = open(args.html, encoding="utf-8").read()
    errors = []

    # 1. XVP symbol coverage
    if args.xvp:
        xvp = open(args.xvp, encoding="utf-8").read()
        syms = set()
        for m in re.finditer(r"<Property Name=\"SymbolConfiguration\">([^<]+)</Property>", xvp):
            parts = m.group(1).split(";")
            if len(parts) >= 6 and parts[5].strip():
                syms.add(parts[5].strip())
        missing = sorted(s for s in syms if s not in html)
        if missing:
            errors.append(f"Missing XVP symbols in HTML: {missing}")
        else:
            print(f"[PASS] XVP symbol coverage: {len(syms)}/{len(syms)} symbols documented")

    # 2. PDF #page= range validation
    if args.pdf:
        pdf_name = re.escape(os.path.basename(args.pdf))
        pages = [int(p) for p in re.findall(rf"{pdf_name}#page=(\d+)", html)]
        try:
            import pymupdf
            doc = pymupdf.open(args.pdf)
            bad = [p for p in pages if not (1 <= p <= len(doc))]
            if bad:
                errors.append(f"Out-of-range PDF page links (1..{len(doc)}): {bad}")
            else:
                print(f"[PASS] PDF links verified: {len(pages)} links across {len(set(pages))} unique pages (1..{len(doc)})")
        except ImportError:
            print(f"[WARN] pymupdf not installed; found {len(pages)} PDF page links (skipped page-range check)")

    # 3. Callout visual rules: no red translucent fill, no dark dimming mask
    if re.search(r"<mask\b", html) or re.search(r'\bmask="url\(', html):
        errors.append("Visual rule violation: found <mask> dimming overlay (background outside red boxes must NOT be dimmed)")
    if re.search(r'<rect[^>]*stroke="#(?:dc2626|e11d48|ef4444)"[^>]*fill="rgba\(', html):
        errors.append("Visual rule violation: red callout <rect> must use fill=\"none\" (no translucent red fill)")
    if re.search(r'fill="rgba\([^)]+\)"[^>]*stroke="#(?:dc2626|e11d48|ef4444)"', html):
        errors.append("Visual rule violation: red callout <rect> must use fill=\"none\" (no translucent red fill)")
    if not errors:
        print("[PASS] Visual rules: hollow red boxes (fill=\"none\"), no background dimming mask")

    # 3b. Guard against flex-column modal body squishing screenshot container
    if re.search(r"\.modal-body\s*\{[^}]*display\s*:\s*flex", html, flags=re.S):
        if "flex-shrink: 0" not in html and "flex-shrink:0" not in html:
            errors.append("CSS modal layout bug: .modal-body uses flex-column without flex-shrink: 0 (tall modals will squish/clip the top screenshot!)")
        else:
            print("[PASS] Modal layout guard: flex-shrink: 0 present (prevents screenshot squishing)")

    # 4. HTML tag balance & JS handler integrity
    body_only = re.sub(r"<script\b[^>]*>.*?</script>", "", html, flags=re.S)
    body_only = re.sub(r"<style\b[^>]*>.*?</style>", "", body_only, flags=re.S)
    for tag in ("html", "head", "body", "header", "main", "article", "div", "svg"):
        o = len(re.findall(rf"<{tag}\b", body_only))
        c = len(re.findall(rf"</{tag}>", body_only))
        if o != c:
            errors.append(f"Unbalanced <{tag}> tags: open={o}, close={c}")

    js_blocks = re.findall(r"<script\b[^>]*>(.*?)</script>", html, flags=re.S)
    js_all = "\n".join(js_blocks)
    fns = set(re.findall(r"function\s+([A-Za-z0-9_]+)\s*\(", js_all))
    calls = set(re.findall(r'onclick="(?:if\([^)]+\)\s*)?([A-Za-z0-9_]+)\(', html))
    missing_fns = sorted(calls - fns)
    if missing_fns:
        errors.append(f"Undefined JS onclick handlers: {missing_fns}")

    ids = set(re.findall(r'id="([^"]+)"', html))
    jumps = re.findall(r"jumpToItem\('([^']+)'\)", html)
    missing_jumps = sorted(j for j in set(jumps) if f"item-{j}" not in ids)
    if missing_jumps:
        errors.append(f"Broken jumpToItem targets: {missing_jumps}")

    if not errors:
        print(f"[PASS] Structure & JS bindings: tags balanced, {len(calls)} onclick handlers, {len(jumps)} jump targets OK")

    # 5. Optional headless Edge preview render
    if args.screenshot:
        candidates = [
            r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
            r"C:\Program Files\Microsoft\Edge\Application\msedge.exe",
            r"C:\Program Files\Google\Chrome\Application\chrome.exe",
        ]
        browser = next((p for p in candidates if os.path.exists(p)), None)
        if not browser:
            print("[WARN] Neither Edge nor Chrome found; skipped preview screenshot")
        else:
            out_dir = os.path.dirname(os.path.abspath(args.screenshot))
            if out_dir:
                os.makedirs(out_dir, exist_ok=True)
            url = "file:///" + os.path.abspath(args.html).replace("\\", "/")
            subprocess.run(
                [browser, "--headless", "--disable-gpu", f"--window-size={args.width},{args.height}", f"--screenshot={os.path.abspath(args.screenshot)}", url],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                check=False,
            )
            if os.path.exists(args.screenshot):
                print(f"[PASS] Preview screenshot saved: {args.screenshot} ({os.path.getsize(args.screenshot)} bytes)")
            else:
                errors.append(f"Failed to generate preview screenshot at {args.screenshot}")

    if errors:
        print("\nFAILED:")
        for e in errors:
            print("  -", e)
        sys.exit(1)
    print("ALL CHECKS PASSED!")


if __name__ == "__main__":
    main()
