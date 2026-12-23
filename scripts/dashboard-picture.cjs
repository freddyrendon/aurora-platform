// Used by platform.yml: logs in to Grafana, checks the panels have data, takes a picture.
const { chromium } = require(require('path').join(process.cwd(), 'node_modules/playwright'));

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1440, height: 1000 } });
  await page.goto('http://localhost:8082/login');
  await page.locator('input[name=user]').fill('admin');
  await page.locator('input[name=password]').fill(process.env.PASSWORD);
  await page.locator('button[type=submit]').click();
  await page.waitForURL((url) => !url.pathname.startsWith('/login'));
  await page.goto('http://localhost:8082/d/aurora?from=now-15m&to=now&kiosk');
  await page.getByText('Response time').waitFor();
  await page.waitForTimeout(8000);
  const empty = await page.getByText('No data').count();
  await page.screenshot({ path: 'dashboard.png' });
  await browser.close();
  if (empty) throw new Error(`${empty} panels have no data`);
})();
