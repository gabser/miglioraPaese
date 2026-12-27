"""Check actual keyboard focus and screenshot contrast with Playwright and Pillow."""
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from io import BytesIO
from os import environ
from pathlib import Path
from tempfile import TemporaryDirectory
from threading import Thread
import re
from PIL import Image
from playwright.sync_api import sync_playwright, expect
from offline_browser import ARGS


def lum(color):
    values=[x/255 for x in color[:3]]
    return .05+sum(k*(x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4)
                   for k,x in zip([.2126,.7152,.0722],values))


def run(width):
    p=browser.new_page(service_workers="block",viewport={"width":width,"height":844})
    def local(route):
        url=route.request.url
        if url.startswith(base):
            return route.continue_()
        match=re.fullmatch(r"https://www.gstatic.com/flutter-canvaskit/[^/]+/((?:chromium/)?[\w.-]+\.(?:js|wasm))",url)
        if match:
            return route.fulfill(path=Path("build/web/canvaskit")/match[1],headers={"Access-Control-Allow-Origin":"*"})
        route.abort()
    p.route("**/*",local)
    def button(name):
        return p.get_by_role("button",name=re.compile(name)).first
    p.goto(base)
    p.locator("flt-semantics-placeholder").evaluate("el=>el.click()")
    button("Sentinella di zona").click()
    button("Il polso del paese").focus()
    p.keyboard.press("Enter")
    expect(p.get_by_role("heading",name="Febbraio",exact=True)).to_be_visible()
    for name in ["Indietro","Periodo","Zona","Categoria","Apri missione · Buche"]:
        p.keyboard.press("Tab")
        expect(button(name)).to_be_focused()
        print(width,"Tab",name)
    target=button("Apri missione · Buche")
    expect(target).to_be_in_viewport(ratio=.99)
    path=Path(environ.get("PROOF_DIR",".."))/f"focus-{width}.png"
    im=Image.open(BytesIO(p.screenshot(path=path)))
    box=target.bounding_box()
    print(width,box)
    x=int(box["x"]+box["width"]/3)
    y=int(box["y"])
    border=min([im.getpixel((x,y+d)) for d in range(4)],key=lum)
    bg=im.getpixel((x,y-4))
    ratio=lum(bg)/lum(border)
    print(width,"focus ring",border,"adjacent",bg,"contrast",round(ratio,2))
    assert ratio>=3
    p.keyboard.press("Enter")
    expect(p.get_by_text("senza transenne",exact=False).first).to_be_visible()
    print(width,"mission via Enter OK")
    p.close()


with TemporaryDirectory() as root,sync_playwright() as api:
    Path(root,"miglioraPaese").symlink_to(Path("build/web").resolve())
    with ThreadingHTTPServer(("127.0.0.1",0),partial(SimpleHTTPRequestHandler,directory=root)) as server:
        Thread(target=server.serve_forever,daemon=True).start()
        base=f"http://127.0.0.1:{server.server_port}/miglioraPaese/"
        browser=api.chromium.launch(executable_path=environ["CHROMIUM_BIN"],args=ARGS)
        try:
            for width in [390,1440]:
                run(width)
        finally:
            browser.close()
            server.shutdown()
