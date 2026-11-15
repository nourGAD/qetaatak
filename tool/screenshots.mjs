// Captures raw app screenshots for the Play Store (1080x2160, 1:2 ratio).
// Run by .github/workflows/screenshots.yml against the Flutter web build.
import { chromium } from 'playwright';
import { mkdirSync } from 'fs';

const OUT = 'store/screenshots/raw';
mkdirSync(OUT, { recursive: true });

const browser = await chromium.launch();
const page = await browser.newPage({
  viewport: { width: 400, height: 800 },
  deviceScaleFactor: 2.7,
  isMobile: true,
  hasTouch: true,
  locale: 'ar-EG',
});
page.on('console', (m) => console.log('[app]', m.text()));

const wait = (ms) => page.waitForTimeout(ms);
const shot = async (name) => {
  await wait(2500);
  await page.screenshot({ path: `${OUT}/${name}.png` });
  console.log('saved', name);
};

// Flutter web only exposes text to the DOM after semantics is switched on.
async function enableSemantics() {
  try {
    // The placeholder sits off-screen, so click it from JS instead of with the mouse.
    await page.locator('flt-semantics-placeholder').evaluate((el) => el.click(), null, { timeout: 5000 });
    await wait(800);
  } catch (e) {
    console.log('semantics placeholder not found', e.message);
  }
}

// Falls back to fixed coordinates (400x800 viewport, Arabic RTL layout) when text lookup fails.
async function tap(textOrRegex, label, xy) {
  try {
    await page.getByText(textOrRegex).first().click({ timeout: 6000 });
    return true;
  } catch {
    try {
      await page.getByRole('button', { name: textOrRegex }).first().click({ timeout: 4000 });
      return true;
    } catch (e) {
      if (xy) {
        await page.mouse.click(xy[0], xy[1]);
        console.log('tapped by position', label);
        return true;
      }
      console.log('could not tap', label ?? String(textOrRegex));
      return false;
    }
  }
}

await page.goto('http://localhost:8080/', { waitUntil: 'networkidle' });
await wait(9000); // app boot + fonts + first data load
await enableSemantics();
await shot('01-home');

// Listing details: tap the first price on the home grid.
if (await tap(/ج\.م/, 'first listing', [295, 400])) {
  await wait(3000);
  await shot('02-listing');
  // Back arrow (top-right in Arabic) of the listing screen.
  await page.mouse.click(372, 28);
  await wait(1500);
}

// Search tab + filters sheet.
if (await tap('بحث', 'search tab', [280, 765])) {
  await wait(3000);
  await shot('03-search');
  if (await tap('الفلاتر', 'filters', [40, 40])) {
    await shot('04-filters');
    await page.keyboard.press('Escape').catch(() => {});
    await page.mouse.click(200, 60);
    await wait(1000);
  }
}

// Account tab → login screen.
if (await tap('حسابي', 'account tab', [40, 765])) {
  await wait(1500);
  if (await tap('تسجيل الدخول', 'login button')) await shot('05-login');
  else await shot('05-account');
}

// Store search: close the login screen, search tab → type → press the "search online stores" button.
await page.mouse.click(372, 27);
await wait(1500);
if (await tap('بحث', 'search tab', [280, 765])) {
  await wait(1500);
  await page.mouse.click(230, 40); // search field
  await wait(500);
  await page.keyboard.type('iphone 16');
  await page.keyboard.press('Enter');
  await wait(5000);
  await shot('06-store-before');
  if (await tap('دوّر في المتاجر الأونلاين', 'store button', [200, 150])) {
    await wait(15000);
    await shot('07-store-results');
  }
}

await browser.close();
