import test from 'node:test'
import assert from 'node:assert/strict'
import { readdir, readFile } from 'node:fs/promises'

const origin = 'https://getpaperlane.vercel.app'
const file = path => new URL('../web' + path, import.meta.url)
const text = path => readFile(file(path), 'utf8')
const paths = { en: '/find-text-photo-pdf-iphone', 'zh-Hans': '/zh-hans/find-text-photo-pdf-iphone' }
const staleRelease = /2\.2\.[01]\b|2\.2\.2\s+(?:Simplified Chinese\s+)?preview\b|\bpreviews?\s+(?:of\s+)?(?:Simplified Chinese|Paperlane 2\.2\.2)|2\.2\.2\s*(?:简体中文(?:界面)?)?预览|仅提供英文|English[- ]only/i

test('both guides are discoverable, self-canonical and reciprocal', async () => {
  const [home, ocr, links, sitemap] = await Promise.all([
    '/index.html', '/searchable-pdf-ocr-iphone.html', '/llms.txt', '/sitemap.xml'
  ].map(text))
  for (const [lang, path] of Object.entries(paths)) {
    const guide = await text(path + '.html')
    for (const page of [home, ocr]) assert.ok(page.includes(`href="${path}"`))
    assert.ok(links.includes(origin + path))
    assert.equal(sitemap.split(`<loc>${origin + path}</loc>`).length - 1, 1)
    assert.ok(guide.includes(`<html lang="${lang}">`))
    assert.ok(guide.includes(`rel="canonical" href="${origin + path}"`))
    assert.ok(guide.includes(`property="og:url" content="${origin + path}"`))
    assert.match(guide, /name="robots" content="index, follow/)
    for (const [locale, url] of Object.entries({ ...paths, 'x-default': paths.en })) {
      assert.ok(guide.includes(`rel="alternate" hreflang="${locale}" href="${origin + url}"`))
      if (url !== path) assert.ok(guide.includes(`href="${url}"`))
    }
  }
})

test('public copy and app metadata reflect the released English and Simplified Chinese interfaces', async () => {
  const [home, ocr, pricing, links] = await Promise.all([
    '/index.html', '/searchable-pdf-ocr-iphone.html', '/pricing.md', '/llms.txt'
  ].map(text))
  const app = [...home.matchAll(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/g)]
    .map(([, json]) => JSON.parse(json)).find(data => data['@type'] === 'SoftwareApplication')
  const resources = await readdir(new URL('../ios/Paperlane/Resources/', import.meta.url))
  // The source tree can include languages that are still awaiting App Review.
  assert.deepEqual(app.inLanguage, ['en', 'zh-Hans'])
  for (const locale of app.inLanguage) assert.ok(resources.includes(locale + '.lproj'))
  assert.equal(app.softwareVersion, '2.2.2')
  assert.equal(app.applicationCategory, 'UtilitiesApplication')
  assert.equal(app.applicationSubCategory, 'Productivity')
  assert.match(links, /Productivity and Utilities/)
  for (const page of [home, ocr, pricing, links]) {
    assert.ok(page.includes('Paperlane ' + app.softwareVersion))
    assert.match(page, /English and Simplified Chinese/)
    assert.doesNotMatch(page, staleRelease)
  }
})

test('the guides separate library matches, page lookup and first-page image export', async () => {
  const en = await text(paths.en + '.html')
  const zh = await text(paths['zh-Hans'] + '.html')
  for (const page of [en, zh]) {
    assert.doesNotMatch(page, staleRelease)
    for (const word of ['2.2.2', 'Apple Vision', '春日陶器系列', '咖啡杯系列', 'OCR']) {
      assert.ok(page.includes(word), word)
    }
  }
  assert.match(en, /English and Simplified Chinese/)
  assert.match(en, /no upload/i)
  assert.match(en, /up to 12 photos at a time for free/)
  assert.match(en, /library search doesn’t jump to a page/)
  assert.match(en, /Pro’s JPG and PNG exports save <strong>only the first page/)
  assert.match(zh, /简体中文和英文界面/)
  assert.match(zh, /无需上传/)
  assert.match(zh, /免费版每次最多可选 12 张/)
  assert.match(zh, /文档库搜索不会直接跳到这一页/)
  assert.match(zh, /Pro 的 JPG 和 PNG 导出功能<strong>只导出第 1 页/)
})

test('each guide has one fixed App Store destination and no user input', async () => {
  for (const [lang, path] of Object.entries(paths)) {
    const page = await text(path + '.html')
    assert.deepEqual(page.match(/<meta name="apple-itunes-app"[^>]*>/g), [
      '<meta name="apple-itunes-app" content="app-id=6780053638, affiliate-data=pt=128877661&amp;ct=paperlane_banner&amp;mt=8">'
    ])
    const links = [...page.matchAll(/<a [^>]*href="(https:[^"]+)"/g)]
    assert.equal(links.length, 2)
    assert.equal(links[0][1], links[1][1])
    const url = new URL(links[0][1].replaceAll('&amp;', '&'))
    const campaign = lang === 'en' ? 'pl_find_en' : 'pl_find_zh'
    assert.equal(url.href, `https://apps.apple.com/app/id6780053638?ct=${campaign}&mt=8&pt=128877661&ppid=248ff5bf-e6f0-4bf5-8a62-4f3e9204f429`)
    assert.ok(page.includes(`data-aso-cta="${campaign}"`))
    assert.ok(page.includes(`data-aso-cta="${campaign}_hero"`))
    assert.doesNotMatch(page, /<(form|input|textarea)\b|contenteditable/i)
    assert.deepEqual(page.match(/<script[^>]*>/g), ['<script defer src="/analytics.js">'])
  }
})

test('the OCR guide sends only its two feature links to the searchable PDF preview', async () => {
  const page = await text('/searchable-pdf-ocr-iphone.html')
  const links = [...page.matchAll(/<a [^>]*href="(https:[^"]+)"[^>]*data-aso-cta="([^"]+)"/g)]
  assert.deepEqual(links.map(([, , tag]) => tag), ['nav', 'ocr-hero', 'ocr-mid', 'footer'])
  for (const [, href, tag] of links) {
    const url = new URL(href.replaceAll('&amp;', '&'))
    assert.equal(url.origin + url.pathname, 'https://apps.apple.com/app/id6780053638')
    const expected = { ct: tag, mt: '8', pt: '128877661' }
    if (tag.startsWith('ocr-')) expected.ppid = '248ff5bf-e6f0-4bf5-8a62-4f3e9204f429'
    assert.deepEqual([...url.searchParams].sort(), Object.entries(expected).sort())
  }
})

test('sample pages stay in order and the full-size screenshot is opt-in', async () => {
  const samples = [1, 2, 3].map(n => '/samples/catalog-' + n)
  for (const path of Object.values(paths)) {
    const page = await text(path + '.html')
    assert.deepEqual([...page.matchAll(/href="(\/samples\/catalog-\d)\.jpg"/g)].map(m => m[1]), samples)
    assert.deepEqual([...page.matchAll(/src="(\/samples\/catalog-\d)\.webp"/g)].map(m => m[1]), samples)
    assert.match(page, /href="\/shots\/find-zh\.webp"/)
    assert.match(page, /srcset="\/shots\/find-zh-560.webp 560w, \/shots\/find-zh-840.webp 840w"/)
    assert.doesNotMatch(page, /src="\/shots\/find-zh\.webp"/)
  }
  for (const name of [...samples.flatMap(s => [s + '.jpg', s + '.webp']),
    '/shots/find-zh-560.webp', '/shots/find-zh-840.webp', '/shots/find-zh.webp']) {
    const image = await readFile(file(name))
    for (const tag of ['Exif\0\0', 'EXIF', 'XMP ', 'Photoshop 3.0', 'http://ns.adobe.com/']) {
      assert.ok(!image.includes(tag), name + ' contains ' + tag)
    }
  }
})
