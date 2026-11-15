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

// A category page (Mobiles & Electronics: 2nd tile in the first row, RTL).
await page.mouse.click(247, 189);
await wait(7000);
await shot('02-category');
await page.mouse.click(372, 28); // back
await wait(2000);

// Listing details: scroll to the latest listings and open the first one.
await page.mouse.wheel(0, 500);
await wait(1500);
await page.mouse.click(295, 420);
await wait(5000);
await shot('03-listing');
await page.mouse.click(372, 28);
await wait(2000);

// Search with online-store results (saved results show without using the quota).
await page.mouse.click(280, 765); // search tab
await wait(1500);
await page.mouse.click(230, 40);
await wait(500);
await page.keyboard.type('iphone 16');
await page.keyboard.press('Enter');
await wait(8000);
await shot('04-search');

// Filters sheet
await page.mouse.click(40, 40);
await shot('05-filters');

await browser.close();
