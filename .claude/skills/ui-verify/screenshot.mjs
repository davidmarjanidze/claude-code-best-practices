// Captures pages at mobile and desktop widths for a before/after comparison.
// Usage: node screenshot.mjs <before|after> <base-url> [/path ...]
// Needs Playwright in the project: npm i -D playwright && npx playwright install chromium
import { mkdir } from 'node:fs/promises'
import { join } from 'node:path'

const [label, baseUrl, ...paths] = process.argv.slice(2)
if (!['before', 'after'].includes(label) || !baseUrl) {
  console.error(
    'Usage: node screenshot.mjs <before|after> <base-url> [/path ...]'
  )
  process.exit(2)
}

let chromium
try {
  ;({ chromium } = await import('playwright'))
} catch {
  console.error(
    'Playwright is not installed. Ask the user before adding it: npm i -D playwright && npx playwright install chromium'
  )
  process.exit(2)
}

const sizes = {
  mobile: { width: 390, height: 844 },
  desktop: { width: 1440, height: 900 }
}
const outDir = join('.claude', 'ui-verify', label)
await mkdir(outDir, { recursive: true })

const browser = await chromium.launch()
let failed = false
try {
  for (const path of paths.length ? paths : ['/']) {
    const name = path.replace(/[^A-Za-z0-9]+/g, '-').replace(/^-|-$/g, '')
    for (const [size, viewport] of Object.entries(sizes)) {
      const page = await browser.newPage({ viewport, reducedMotion: 'reduce' })
      page.on('pageerror', (e) =>
        console.warn(`page error on ${path}: ${e.message}`)
      )
      const response = await page.goto(new URL(path, baseUrl).href, {
        waitUntil: 'load'
      })
      await page.evaluate(() => document.fonts.ready)
      const file = join(outDir, `${name || 'home'}-${size}.png`)
      await page.screenshot({ path: file, animations: 'disabled' })
      const overflow = await page.evaluate(
        () =>
          document.documentElement.scrollWidth >
          document.documentElement.clientWidth
      )
      const notes = []
      if (overflow) notes.push('horizontal overflow')
      if (response && !response.ok()) {
        notes.push(`HTTP ${response.status()}`)
        failed = true
      }
      console.log(file + (notes.length ? `  (${notes.join(', ')})` : ''))
      await page.close()
    }
  }
} finally {
  await browser.close()
}
process.exit(failed ? 1 : 0)
