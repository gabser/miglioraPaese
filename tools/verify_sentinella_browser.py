"""Run from repo root after building with --no-web-resources-cdn, using Playwright and Chromium."""
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import re
from os import environ
from tempfile import TemporaryDirectory
from threading import Thread

from playwright.sync_api import expect, sync_playwright


def prepare(page, base):
    page.set_default_timeout(15000)
    errors = []
    page.on("pageerror", lambda error: errors.append(str(error)))

    def local_only(route):
        url = route.request.url
        if url.startswith(base):
            return route.continue_()
        if url.startswith("https://www.gstatic.com/flutter-canvaskit/"):
            asset = url.split("/", 5)[5]
            if not re.fullmatch(r"(?:chromium/)?[\w.-]+\.(?:js|wasm)", asset):
                return route.abort()
            return route.fulfill(path=Path("build/web/canvaskit") / asset,
                                 headers={"Access-Control-Allow-Origin": "*"})
        route.abort()

    page.route("**/*", local_only)

    return errors


def exercise(browser, base, width):
    page = browser.new_page(service_workers="block", viewport={"width": width, "height": 900})
    errors = prepare(page, base)

    def enable():
        page.locator("flt-semantics-placeholder").evaluate("el => el.click()")

    def press(label):
        print(width, label, flush=True)
        page.get_by_role("button", name=re.compile(label)).first.click()

    try:
        page.goto(base)
        enable()
        press("Gioca un turno")
        press("Centro.*Buche in strada")
        press("^Segui, Buche in strada, Centro$")
        page.get_by_text("senza transenne", exact=False).first.wait_for()
        press("Ancora presente")
        page.get_by_text("Non verificata.", exact=False).first.wait_for()
        press("^Simula un riscontro, Buche in strada, Centro$")
        page.get_by_text("La buca è stata delimitata", exact=False).first.wait_for()
        page.reload()
        enable()
        page.get_by_text("Sentinella di zona").first.wait_for()
        press("Centro.*Buche in strada")
        page.get_by_text("Prima · Demo", exact=False).first.wait_for()
        page.get_by_text("Dopo · Verifica simulata", exact=False).first.wait_for()
        press("Segna come letto")
        press("Non seguire più")
        press("Gioca il turno")
        page.wait_for_url("**/#/play")
        assert not errors, errors
        print(width, "OK")
    except Exception:
        print(page.locator("body").aria_snapshot()[:1800], errors)
        raise
    finally:
        page.close()


def exercise_tabs(browser, base, width):
    profile = browser.new_context(service_workers="block", viewport={"width": width, "height": 900})
    errors = []

    def enable(page):
        page.locator("flt-semantics-placeholder").evaluate("el => el.click()")

    def open_tab(path=""):
        page = profile.new_page()
        errors.append(prepare(page, base))
        page.goto(base + path)
        enable(page)
        return page

    def click(page, label):
        print(width, label, flush=True)
        page.get_by_role("button", name=re.compile(label)).first.click()

    def check(page, label):
        page.get_by_text(label, exact=False).first.wait_for()

    def reload(page):
        page.reload()
        enable(page)

    try:
        a = open_tab()
        if width == 1440:
            a.get_by_role("button", name=re.compile("Sentinella di zona")).wait_for()
            a.keyboard.press("Tab")
            a.keyboard.press("Tab")
            expect(a.locator(":focus")).to_have_accessible_name(re.compile("Sentinella di zona"))
            a.keyboard.press("Enter")
        else:
            click(a, "Sentinella di zona")
        a.wait_for_url("**/#/home?focus=sentinella")
        if width == 1440:
            a.get_by_role("button", name=re.compile("Centro.*Buche in strada")).wait_for()
            a.keyboard.press("Tab")
            expect(a.locator(":focus")).to_have_accessible_name(re.compile("Buche in strada"))
            a.keyboard.press("Enter")
        else:
            click(a, "Centro.*Buche in strada")
        click(a, "^Segui, Buche in strada, Centro$")
        check(a, "Seguiti: 1")
        b = open_tab("#/home?focus=sentinella")
        click(b, "Centro.*Buche in strada")
        click(b, "Quartiere Nord.*Illuminazione scarsa")
        draft = open_tab("#/suggest-problem?municipality=tuglie")
        # Hold a test barrier until two distinct pages are demonstrably
        # waiting to save. This prevents sequential clicks masking a race.
        draft.get_by_role("checkbox", name="Buche", exact=True).wait_for()
        lock = "migliorapaese-local-data"
        b.evaluate("""name => new Promise(ready => {
            navigator.locks.request(name, () => new Promise(release => {
                window.releaseTestLock = release;
                ready(true);
            }));
        })""", lock)
        try:
            draft.get_by_role("checkbox", name="Buche", exact=True).click()
            click(a, "Ancora presente, Buche in strada")
            b.wait_for_function("""async name => {
                const {pending} = await navigator.locks.query();
                return new Set(pending.filter(x => x.name === name)
                    .map(x => x.clientId)).size >= 2;
            }""", arg=lock)
            print(width, "concurrent draft and observation queued", flush=True)
        finally:
            b.evaluate("() => window.releaseTestLock()")
        check(draft, "Bozza salvata")
        check(a, "Non verificata.")
        click(a, "Riconferma adesso, Buche in strada")
        click(a, "Simula un riscontro, Buche in strada")
        check(a, "La buca è stata delimitata")
        click(b, "^Segui, Illuminazione scarsa")
        check(b, "Seguiti: 2")
        click(b, "Situazione cambiata, Buche in strada")
        check(b, "Questo caso è cambiato")
        reload(a)
        check(a, "Seguiti: 2 · Novità da leggere: 1")
        click(a, "Centro.*Buche in strada")
        check(a, "La buca è stata delimitata")
        check(a, "Ancora presente. Non verificata.")
        reload(draft)
        check(draft, "Bozza recuperata")
        print(width, "cases, conflict, draft restored", flush=True)
        reset = open_tab("#/privacy")
        click(reset, "Elimina dati e riparti")
        reset.wait_for_url(lambda url: "/privacy" not in url)
        click(a, "Segna come letto, Buche in strada")
        check(a, "Dati locali azzerati")
        reload(a)
        click(a, "Centro.*Buche in strada")
        a.get_by_role("button", name="Segui, Buche in strada, Centro", exact=True).wait_for()
        reload(draft)
        check(draft, "La bozza viene salvata")
        assert not any(errors), errors
        print(width, "two tabs and reset OK", flush=True)
    except Exception:
        for page in profile.pages:
            print(page.url, page.locator("body").aria_snapshot()[:1550], errors)
        raise
    finally:
        profile.close()


def keyboard_probe(browser, base, snapshot):
    """Record focus separately so sampling cannot slow down the consecutive keys."""
    page = browser.new_page(service_workers="block", viewport={"width": 1440, "height": 900})
    errors = prepare(page, base)

    # Record DOM targets without inserting reads between rapid keys.
    page.add_init_script("""window.focusTrace = [];
        for (const type of ['keydown', 'focusin']) {
            addEventListener(type, e => window.focusTrace.push([
                Math.round(performance.now()), e.key || type,
                (e.target.innerText || e.target.tagName).slice(0, 90)
            ]), true);
        }""")

    def ready(label):
        page.get_by_role("button", name=re.compile(label)).first.wait_for()

    def tab():
        page.keyboard.press("Tab")
        if snapshot:
            # One synchronous read. Never wait for a specific focus target.
            print("Immediate focus", page.evaluate("""() => {
                const e = document.activeElement;
                return [e.tagName, e.getAttribute('aria-label'), e.innerText.slice(0, 90)];
            }"""), flush=True)

    try:
        page.goto(base)
        page.locator("flt-semantics-placeholder").evaluate("el => el.click()")
        ready("Sentinella di zona")
        tab()
        tab()
        page.keyboard.press("Enter")
        ready("Centro.*Buche in strada")
        tab()
        page.keyboard.press("Enter")
        ready("^Segui, Buche in strada, Centro$")
        assert not errors, errors
        trace = page.evaluate("window.focusTrace")
        print("Focus trace (ms)", trace, flush=True)
        targets = [label for _, key, label in trace if key == "Enter"]
        assert len(targets) == 2, targets
        for target, expected in zip(targets, ("Sentinella di zona", "Buche in strada")):
            if expected not in target:
                print("Focus lag at Enter", expected, target, flush=True)
        print("Keyboard action OK", "snapshot" if snapshot else "consecutive", flush=True)
    finally:
        page.close()


def optional_flow(browser, base, width):
    page = browser.new_page(service_workers="block", viewport={"width": width, "height": 900})
    errors = prepare(page, base)

    def press(label):
        page.get_by_role("button", name=re.compile(label)).first.click()

    def enable():
        page.locator("flt-semantics-placeholder").evaluate("el => el.click()")

    try:
        page.goto(base)
        enable()
        press("Sentinella di zona")
        press("Centro.*Buche")
        press("^Situazione cambiata, Buche")
        page.get_by_text("Non verificata.", exact=False).first.wait_for()
        page.reload()
        enable()
        page.get_by_role("button", name=re.compile(
            "Centro.*Buche.*Osservazione locale · Situazione cambiata")).wait_for()
        if environ.get("PROOF_DIR"):
            page.screenshot(path=Path(environ["PROOF_DIR"]) / f"local-{width}.png")
        press("Quartiere Nord.*Illuminazione scarsa")
        press("^Simula un riscontro, Illuminazione")
        page.get_by_text("Due lampioni", exact=False).first.wait_for()
        page.get_by_role("button", name=re.compile("^Segui, Illuminazione")).wait_for()
        assert not page.get_by_text("Seguiti:", exact=False).count()
        press("^Segui, Illuminazione")
        summary = "Seguiti: 1 · Novità da leggere: 0"
        page.get_by_text(summary, exact=False).first.wait_for()
        page.reload()
        enable()
        page.get_by_text(summary, exact=False).first.wait_for()
        press("Quartiere Nord.*Illuminazione scarsa")
        page.get_by_text("Due lampioni", exact=False).first.wait_for()
        assert not page.get_by_role("button", name=re.compile("^Segna come letto")).count()
        if environ.get("PROOF_DIR"):
            page.screenshot(path=Path(environ["PROOF_DIR"]) / f"follow-{width}.png")
        assert not errors, errors
        print(width, "unfollowed reload and optional simulation OK", flush=True)
    finally:
        page.close()


with TemporaryDirectory() as root, sync_playwright() as api:
    Path(root, "miglioraPaese").symlink_to(Path("build/web").resolve())
    with ThreadingHTTPServer(("127.0.0.1", 0), partial(SimpleHTTPRequestHandler, directory=root)) as server:
        Thread(target=server.serve_forever, daemon=True).start()
        browser = api.chromium.launch(
            executable_path=environ.get("CHROMIUM_BIN"),
            args=["--disable-background-networking", "--disable-sync",
                  "--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1"],
        )
        try:
            for width in (390, 1440):
                base = f"http://127.0.0.1:{server.server_port}/miglioraPaese/"
                if environ.get("PROBES_ONLY"):
                    optional_flow(browser, base, width)
                    if width == 1440:
                        for snapshot in (False, True):
                            keyboard_probe(browser, base, snapshot)
                    continue
                if not environ.get("TABS_ONLY"):
                    exercise(browser, base, width)
                exercise_tabs(browser, base, width)
        finally:
            browser.close()
            server.shutdown()
