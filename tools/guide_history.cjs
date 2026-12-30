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
        await p.waitForTimeout(400);
      };
      const check = async (label) => {
        await p.waitForFunction(
          (t) => document.body.innerText.includes(t),
          label,
        );
        await p.waitForTimeout(300);
        const body = await p.locator('body').innerText();
        console.log(size, p.url(), body.slice(0, 82));
        assert.ok(body.includes(label), label);
      };
      const guide = '#/home/guide';
      const address = (id, step) =>
        step ? guide + '?case=' + id + '&step=' + step : guide;
      const labels = [
        'Quale problema',
        'Passo 1 di 3',
        'Passo 2 di 3',
        'Passo 3 di 3',
        'Fine esercitazione',
      ];
      const at = async (id, step) => {
        await check(labels[step]);
        assert.equal(new URL(p.url()).hash, address(id, step));
      };
      const reload = async () => {
        await p.reload();
        await access();
      };
      const choices = [
        ['Non posso verificare', 'in attesa di verifica'],
        ['Il problema resta', 'Chiederesti di riaprire'],
        ['Soluzione verificata', 'Chiuderesti il caso'],
      ];
      const decide = async (id, [name, result]) => {
        await click(name);
        await at(id, 4);
        await check(result);
      };
      const direct = async (suffix) => {
        await p.goto('about:blank');
        await p.goto('http://127.0.0.1:7375/' + guide + suffix);
        await access();
      };
      await p.goto('http://127.0.0.1:7375/');
      await access();
      await click('Vai a Inizio');
      await click('Ho visto un problema');
      await at('lamp', 0);
      await reload();
      await at('lamp', 0);
      for (const [idx, action] of [
        'Lampione spento',
        'Controlla i casi',
        'Simula la risposta',
      ].entries()) {
        await click(action);
        await at('lamp', idx + 1);
        await reload();
        await at('lamp', idx + 1);
      }
      await decide('lamp', choices[0]);
      for (const choice of [choices[1], choices[2], choices[0]]) {
        await reload();
        await at('lamp', 3);
        await decide('lamp', choice);
      }
      await click('Esci');
      await check('Ho visto un problema');
      await p.goBack();
      await at('lamp', 3);
      await p.goForward();
      await check('Ho visto un problema');
      for (const choice of choices) {
        await direct('?case=bus&step=4');
        await at('bus', 3);
        await decide('bus', choice);
        await p.goBack();
        await at('bus', 3);
        await p.goForward();
        await at('bus', 4);
        await check(choice[1]);
        await p.goBack();
        await at('bus', 3);
        await decide('bus', choices[(choices.indexOf(choice) + 1) % 3]);
      }
      for (const [suffix, step] of [
        ['', 0],
        ['?case=missing&step=4', 0],
        ['?step=2', 0],
        ['?case=bus', 1],
        ['?case=bus&step=no', 1],
        ['?case=bus&step=2', 2],
        ['?case=bus&step=3', 3],
      ]) {
        await direct(suffix);
        await at('bus', step);
      }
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
