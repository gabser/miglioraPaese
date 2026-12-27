"""Run from repo root with Playwright, CHROMIUM_BIN and Pages build."""
from functools import partial
from offline_browser import ARGS
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import re
from os import environ
from tempfile import TemporaryDirectory
from threading import Thread
from time import monotonic
from playwright.sync_api import sync_playwright, expect


def exercise(browser, base, width):
    page = browser.new_page(service_workers="block", viewport={"width": width,"height":844})
    errors = []
    page.on("pageerror", lambda error: errors.append(str(error)))
    def local(route):
        url = route.request.url
        if url.startswith(base):
            return route.continue_()
        if url.startswith("https://www.gstatic.com/flutter-canvaskit/"):
            asset = url.split("/",5)[5]
            if re.fullmatch(r"(?:chromium/)?[\w.-]+\.(?:js|wasm)",asset):
                return route.fulfill(path=Path("build/web/canvaskit") / asset,
                                     headers={"Access-Control-Allow-Origin":"*"})
        route.abort()
    page.route("**/*",local)
    def button(name):
        return page.get_by_role("button", name=re.compile(name)).first
    def shot(name):
        page.wait_for_timeout(450)
        page.screenshot(path=f"../pulse-{width}-{name}.png")
    try:
        start = monotonic()
        page.goto(base)
        page.locator("flt-semantics-placeholder").evaluate("el => el.click()")
        button("Sentinella di zona").click()
        entry = button("Il polso del paese")
        entry.wait_for()
        print(width, "entry seconds", round(monotonic()-start,2), flush=True)
        start = monotonic()
        if width > 400:
            entry.focus()
            page.keyboard.press("Enter")
        else:
            entry.click()
        page.get_by_text("DEMO · Archivio",exact=False).first.wait_for()
        print(width, "panel ms", round(1000*(monotonic()-start)), flush=True)
        shot("overview")
        page.mouse.move(width//2,500)
        for _ in range(5):
            page.mouse.wheel(0,500)
            page.wait_for_timeout(220)
        button("Confermo sì").click()
        button("Simula il 1 maggio").click()
        page.get_by_text("Previsione corretta",exact=False).first.wait_for()
        page.mouse.wheel(0,500)
        shot("result")
        assert Path(f"../pulse-{width}-result.png").read_bytes()!=Path(f"../pulse-{width}-overview.png").read_bytes()
        button("Apri missione · Buche").click()
        page.get_by_text("senza transenne",exact=False).first.wait_for()
        shot("mission")
        assert not errors, errors
        print(width, "PASS", flush=True)
    except Exception:
        shot("failure")
        print(page.locator("body").inner_text()[-1400:],errors)
        raise
    finally:
        page.close()


with TemporaryDirectory() as root, sync_playwright() as api:
    Path(root, "miglioraPaese").symlink_to(Path("build/web").resolve())
    with ThreadingHTTPServer(("127.0.0.1", 0), partial(SimpleHTTPRequestHandler, directory=root)) as server:
        Thread(target=server.serve_forever, daemon=True).start()
        browser = api.chromium.launch(
            executable_path=environ.get("CHROMIUM_BIN"),
            args=ARGS,
        )
        try:
            for width in (390, 1440):
                base = f"http://127.0.0.1:{server.server_port}/miglioraPaese/"
                exercise(browser, base, width)
        finally:
            browser.close()
            server.shutdown()
