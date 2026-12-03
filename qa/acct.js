const { chromium } = require('playwright');
const H = 'http://localhost:8765';
(async () => {
  const b = await chromium.launch(); const p = await b.newPage({ viewport: { width: 1280, height: 860 } });
  const errs = []; p.on('pageerror', (e) => errs.push('PE ' + e.message));
  const email = `qa.salemela.web.${Date.now()}@example.com`, pw = `Qa${Math.floor(Math.random() * 1e8)}x`;
  const R = { email };
  const step = async (n) => { await p.screenshot({ path: `shots/${n}.png` }); };
  await p.goto(H + '/', { waitUntil: 'networkidle' });
  // sign up
  await p.click('.acct-btn'); await p.click('[data-mode="login"]'); await p.click('[data-mode="signup"]');
  await p.fill('input[name=name]', 'Web QA'); await p.fill('input[name=email]', email); await p.fill('input[name=pw]', pw);
  await p.click('.email-form button[type=submit]'); await p.waitForTimeout(8000); await step('1-signed-up');
  R.signedUp = await p.textContent('.acct-body .me').catch(() => 'NO');
  R.headerLabel = await p.textContent('.acct-label');
  await p.keyboard.press('Escape');
  // save an item and follow a brand while signed in
  await p.click('.rail .card .heart'); await p.waitForTimeout(500);
  await p.goto(H + '/brand/gulahmed/', { waitUntil: 'networkidle' }); await p.waitForTimeout(1500);
  await p.click('.head .follow'); await p.waitForTimeout(3500);
  // a second browser signs in and must see the same saved item and brand (it's in the account)
  const p2 = await (await b.newContext({ viewport: { width: 1280, height: 860 } })).newPage();
  await p2.goto(H + '/', { waitUntil: 'networkidle' });
  await p2.click('.acct-btn'); await p2.click('[data-mode="login"]');
  await p2.fill('input[name=email]', email); await p2.fill('input[name=pw]', pw + 'no'); await p2.click('.email-form button[type=submit]'); await p2.waitForTimeout(5000);
  R.wrongPw = await p2.textContent('.form-err');
  await p2.fill('input[name=pw]', pw); await p2.click('.email-form button[type=submit]'); await p2.waitForTimeout(8000);
  R.p2Saved = await p2.textContent('.saved-btn .sbadge'); R.p2Follows = await p2.textContent('.fol').catch(() => 'none');
  await p2.screenshot({ path: 'shots/2-second-browser.png' });
  // sign out on the second browser: its saved items leave that browser
  await p2.click('.signout'); await p2.waitForTimeout(2500);
  R.p2AfterSignout = await p2.isHidden('.saved-btn .sbadge');
  // delete the account from the first browser (asks for the password)
  await p.goto(H + '/', { waitUntil: 'networkidle' }); await p.waitForTimeout(4000);
  await p.click('.acct-btn'); await p.waitForTimeout(800);
  p.once('dialog', (d) => d.accept(pw));
  await p.click('.del-acct'); await p.waitForTimeout(400); await step('3-delete-confirm');
  await p.click('.do-del'); await p.waitForTimeout(8000); await step('4-deleted');
  R.afterDelete = await p.textContent('.acct-body').then((t) => t.slice(0, 60));
  // logging in again must fail
  await p.click('[data-mode="login"]'); await p.fill('input[name=email]', email); await p.fill('input[name=pw]', pw);
  await p.click('.email-form button[type=submit]'); await p.waitForTimeout(5000); R.loginAfterDelete = await p.textContent('.form-err');
  console.log('RESULT ' + JSON.stringify(R)); console.log('ERRORS ' + JSON.stringify(errs.slice(0, 6)));
  await b.close();
})();
