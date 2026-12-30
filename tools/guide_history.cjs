// Run against the local release build at port 7375. Uses external Playwright.
const { chromium, webkit } = require('playwright');
const assert = require('node:assert/strict');
(async () => {
  const [engine, ...sizes] = process.argv.slice(2);
  const browser =
    engine === 'chrome'
      ? await chromium.launch({ channel: 'chrome' })
      : await webkit.launch({ executablePath: process.env.WEBKIT });
  try {
    for (const size of sizes) {
      const p = await browser.newPage({
        viewport: {
          width: +size,
          height: +size === 320 ? 568 : +size === 375 ? 667 : 844,
        },
      });
      p.setDefaultTimeout(30000);
      const writes = [];
      p.on('request', (r) => {
        if (!['GET', 'HEAD'].includes(r.method())) writes.push(r.method());
      });
      const access = async () =>
        p.locator('flt-semantics-placeholder').evaluate((e) => e.click());
      const click = async (name) => {
        await p
          .getByRole('button', { name: new RegExp(name) })
          .first()
          .focus();
        await p.keyboard.press('Enter');
        await p.waitForTimeout(550);
      };
      const check = async (label) => {
        await p.waitForFunction(
          (t) => document.body.innerText.includes(t),
          label,
        );
        await p.waitForTimeout(450);
        const body = await p.locator('body').innerText();
        console.log(size, p.url(), body.slice(0, 82));
        assert.ok(body.includes(label), label);
      };
      await p.goto('http://127.0.0.1:7375/');
      await access();
      await click('Vai a Inizio');
      await click('Ho visto un problema');
      await click('Buca in strada');
      await click('Controlla i casi');
      await check('Passo 2 di 3');
      await p.goBack();
      await check('Passo 1 di 3');
      await p.goForward();
      await check('Passo 2 di 3');
      await p.reload();
      await access();
      await check('Passo 2 di 3');
      await p.goBack();
      await check('Passo 1 di 3');
      await p.goBack();
      await check('Quale problema');
      await p.goBack();
      await check('Ho visto un problema');
      await click('Ho visto un problema');
      await click('Lampione spento');
      await click('Controlla i casi');
      await click('Simula la risposta');
      await click('Il problema resta');
      await check('Fine esercitazione');
      await p.goBack();
      await check('Verifica la risposta');
      await p.goForward();
      await check('Fine esercitazione');
      await click('Prova un altro');
      await check('Quale problema');
      await click('Lampione spento');
      await click('Esci');
      await check('Ho visto un problema');
      await p.goBack();
      await check('Vai a Inizio');
      await p.goForward();
      await check('Ho visto un problema');
      await click('Ho visto un problema');
      await click('Lampione spento');
      await click('Controlla i casi');
      await check('Passo 2 di 3');
      await p.mouse.click(26, 26);
      await check('Passo 1 di 3');
      await p.mouse.click(26, 26);
      await check('Quale problema');
      await p.mouse.click(26, 26);
      await check('Ho visto un problema');
      assert.ok(p.url().endsWith('#/home'));
      assert.deepEqual(writes, []);
      console.log('PASS', engine, size);
      await p.close();
    }
  } finally {
    await browser.close();
  }
})();
