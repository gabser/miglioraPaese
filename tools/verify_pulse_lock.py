"""Offline HTTP cache, stale clients, two writers and privacy reset."""
import gzip
import hashlib
import os
import re
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Thread

from playwright.sync_api import sync_playwright, expect
from offline_browser import ARGS

root = Path("build/web").resolve()
old = Path(os.environ["PULSE_OLD_JS"]).read_bytes()
assert hashlib.sha256(old).hexdigest() in {
    "f3f3406709bd5c2afdb7b62cd8546ab7d4909f467e1ce69c1aca4c298b231217",
    "01b338deeeea6d7f935f785dc45eb9d224883230927d291d3a8b490803d3bd89",
}
current = (root / "main.dart.js").read_bytes()
key = "pulse.lights.2026-04.v1"


class Local(SimpleHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    script = current
    hits = 0

    def do_GET(self):
        name = self.path.split("?")[0].removeprefix("/miglioraPaese/") or "index.html"
        path = (root / name).resolve()
        if root not in path.parents or not path.is_file():
            return self.send_error(404)
        content = self.script if name == "main.dart.js" else path.read_bytes()
        if name == "flutter_bootstrap.js":
            content = content.replace(b"_flutter.loader.load({\n", b"_flutter.loader.load({\nconfig:{canvasKitBaseUrl:'/miglioraPaese/canvaskit/'},\n")
        tag = '"' + hashlib.sha256(content).hexdigest() + '"'
        cached = self.headers.get("If-None-Match") == tag
        if name == "main.dart.js":
            Local.hits += int(cached)
            print("JS", tag, "304" if cached else "200")
        self.send_response(304 if cached else 200)
        self.send_header("Cache-Control", "public, max-age=0, must-revalidate")
        self.send_header("ETag", tag)
        self.send_header("Content-Security-Policy", "default-src 'self' data: blob:; script-src 'self' 'unsafe-inline' 'unsafe-eval' blob:; style-src 'self' 'unsafe-inline'; connect-src 'self'")
        self.send_header("Content-Type", self.guess_type(str(path)))
        if name == "main.dart.js":
            content = gzip.compress(content, compresslevel=2, mtime=0)
            self.send_header("Content-Encoding", "gzip")
        self.send_header("Content-Length", str(len(content)))
        self.end_headers()
        if not cached:
            self.wfile.write(content)


def button(page, name):
    return page.get_by_role("button", name=re.compile(name)).first


def read(page):
    return page.evaluate("""key=>{
        const name=Object.keys(localStorage).find(k=>k.includes('proposal_local_data_v3'));
        const raw=JSON.parse(localStorage.getItem(name));
        const doc=typeof raw==="string"?JSON.parse(raw):raw;
        return [doc.entries[key]??null,doc.versions?.[key]??0];
    }""", key)


def exercise(width):
    ctx = browser.new_context(service_workers="block", viewport={"width": width, "height": 844})
    errors = []
    ctx.on("request", lambda r: errors.append(r.url) if r.url.startswith(("http:", "https:")) and not r.url.startswith(base) else None)

    def open_page(path=""):
        p = ctx.new_page()
        p.on("pageerror", lambda e: errors.append(str(e)))
        p.goto(base + path)
        enable(p)
        return p

    def enable(p):
        p.locator("flt-semantics-placeholder").evaluate("el=>el.click()")

    def enter(p):
        if "#/home" not in p.url:
            button(p, "Sentinella di zona").click()
        button(p, "Il polso del paese").click()
        expect(p.get_by_role("heading", name="Febbraio", exact=True)).to_be_visible()

    def check(p, text):
        expect(p.get_by_text(text, exact=False).first).to_be_visible()

    try:
        Local.script = current
        a = open_page()
        enter(a)
        b = open_page()
        enter(b)
        for p in [a,b]:
            expect(button(p,"Confermo no")).to_be_visible()
        a.bring_to_front()
        a.evaluate("""()=>new Promise(ok=>{navigator.locks.request('migliorapaese-local-data',
          ()=>new Promise(done=>{window.releaseLock=done;ok()}))})""")
        button(a,"Confermo no").click()
        button(b,"Confermo sì").click()
        a.wait_for_function("async()=> (await navigator.locks.query()).pending.filter(l=>l.name==='migliorapaese-local-data').length>=2")
        a.evaluate("releaseLock()")
        for p in [a,b]:
            check(p,"Scelta bloccata")
        saved, version = read(a)
        assert version == 1 and set(saved)=={"yes","revealed"} and not saved["revealed"]
        label = "Scelta bloccata · " + ("Sì" if saved["yes"] else "No")
        for p in [a,b]:
            check(p,label)
        button(b,"Simula il 1 maggio").click()
        for p in [a,b]:
            check(p,"Verifica simulata del 28 aprile")
            expect(button(p,"Confermo")).to_have_count(0)
        locked = read(b)
        assert locked == [{"yes":saved["yes"],"revealed":True},2]
        print(width, "opposed concurrent choices", locked)
        hits = Local.hits
        a.reload()
        enable(a)
        enter(a)
        check(a,label)
        check(a,"Verifica simulata del 28 aprile")
        assert Local.hits>hits
        button(a,"Indietro").click()
        expect(a.get_by_role("heading",name="Febbraio",exact=True)).to_have_count(0)
        button(a,"Il polso del paese").click()
        check(a,label)
        expect(button(a,"Confermo")).to_have_count(0)
        print(width, "reload, cache and reentry OK")
        Local.script = old
        legacy = open_page()
        button(legacy,"Sentinella di zona").click()
        button(legacy,"Centro.*Buche").click()
        button(legacy,"Ancora presente").click()
        check(legacy,"Non verificata.")
        assert read(a)==locked
        print(width, "mixed old JS watch preserved decision")
        Local.script = current
        legacy.reload()
        enable(legacy)
        enter(legacy)
        check(legacy,label)
        reset = open_page("#/privacy")
        # Corrupt only the temporary synthetic profile. Keep the version
        # and compare every unrelated entry around the scoped reset.
        def other_entries():
            return reset.evaluate("""key=>{
                const name=Object.keys(localStorage).find(k=>k.includes('proposal_local_data_v3'));
                const raw=JSON.parse(localStorage[name]);
                const doc=typeof raw==='string'?JSON.parse(raw):raw;
                delete doc.entries[key];delete doc.versions[key];return doc;
            }""",key)
        before=other_entries()
        reset.evaluate("""key=>{
            const name=Object.keys(localStorage).find(k=>k.includes('proposal_local_data_v3'));
            const raw=JSON.parse(localStorage[name]);
            const doc=typeof raw==='string'?JSON.parse(raw):raw;
            doc.entries[key]=null;
            localStorage[name]=JSON.stringify(typeof raw==='string'?JSON.stringify(doc):doc);
        }""",key)
        assert read(a)==[None,2]
        for p in [a,b,legacy]:
            check(p,"La scelta salvata è illeggibile")
            expect(button(p,"Confermo")).to_have_count(0)
        a.reload()
        enable(a)
        enter(a)
        repair=button(a,"Azzera solo questa previsione")
        expect(repair).to_be_visible()
        expect(button(a,"Confermo")).to_have_count(0)
        a.bring_to_front()
        a.mouse.move(width//2,500)
        a.mouse.wheel(0,4000)
        expect(repair).to_be_in_viewport(ratio=.95)
        a.screenshot(path=Path(os.environ.get("PROOF_DIR",".."))/f"null-{width}.png")
        repair.click()
        for p in [a,b,legacy]:
            expect(button(p,"Confermo sì")).to_be_visible()
        assert read(a)==[{"reset":True},3]
        assert other_entries()==before
        button(b,"Confermo sì").click()
        button(b,"Simula il 1 maggio").click()
        check(a,"Previsione corretta")
        assert read(a)==[{"yes":True,"revealed":True},5]
        assert other_entries()==before
        print(width,"null v2 blocked, reload, scoped reset v3, new result v5, unrelated data intact")
        button(reset,"Elimina dati e riparti").click()
        reset.wait_for_url(lambda u:"/privacy" not in u)
        for p in [a,b,legacy]:
            p.bring_to_front()
            check(p,"Archivio non disponibile o azzerato")
            expect(p.get_by_text("Scelta bloccata",exact=False)).to_have_count(0)
            expect(button(p,"Confermo")).to_have_count(0)
        assert read(a)==[None,0]
        fresh = open_page()
        enter(fresh)
        expect(button(fresh,"Confermo sì")).to_be_visible()
        assert not errors,errors
        print(width,"reset, new archive, no external traffic OK")
    except Exception:
        for p in ctx.pages:
            print(p.url,p.locator("body").inner_text()[-540:])
        print(errors)
        raise
    finally:
        ctx.close()


with ThreadingHTTPServer(("127.0.0.1",0),Local) as server, sync_playwright() as api:
    Thread(target=server.serve_forever,daemon=True).start()
    base=f"http://127.0.0.1:{server.server_port}/miglioraPaese/"
    browser=api.chromium.launch(executable_path=os.environ["CHROMIUM_BIN"],args=ARGS)
    try:
        for size in [390,1440]:
            exercise(size)
    finally:
        browser.close()
        server.shutdown()
