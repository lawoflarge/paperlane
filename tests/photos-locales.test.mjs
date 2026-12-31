import test from 'node:test'
import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFile } from 'node:fs/promises'
import { checkFiles, createPDF, limit, maxBytes } from '../web/photo-pdf.mjs'
import { photoCopy } from '../web/photos-copy.mjs'

const origin = 'https://getpaperlane.vercel.app'
const paths = { en: '/photos-to-pdf', 'zh-Hans': '/zh-hans/photos-to-pdf' }
const web = path => new URL('../web' + path, import.meta.url)
const read = path => readFile(web(path), 'utf8')
const zh = photoCopy('zh-Hans')

test('Chinese page order, file progress and download labels are complete', () => {
  const en = photoCopy('en')
  assert.deepEqual(Object.keys(zh), Object.keys(en))
  assert.equal(en.count(1), '1 page')
  assert.equal(en.count(2), '2 pages')
  assert.equal(zh.count(1), '共 1 页')
  assert.equal(zh.page(12), '第 12 页')
  assert.equal(zh.earlier(2), '将第 2 页前移')
  assert.equal(zh.later(1), '将第 1 页后移')
  assert.equal(zh.remove(2), '移除第 2 页')
  assert.equal(zh.moved(2, 1), '已将第 2 页移至第 1 页。')
  assert.equal(zh.removed(1), '已移除第 1 页。')
  assert.match(zh.preparing(3, 5), /第 3 张照片，共 5 张/)
  assert.doesNotMatch(zh.ready(1), /箭头/)
  assert.match(zh.ready(2), /箭头/)
  assert.equal(zh.download('82 KB'), '下载 PDF · 82 KB')
  for (const [key, value] of Object.entries(zh)) {
    if (typeof value === 'string') assert.match(value, /\p{Script=Han}/u, key)
  }
})

test('the Chinese converter explains rejected selections without leaking filenames', () => {
  const photo = { name: 'private.jpg', type: 'image/jpeg', size: maxBytes }
  checkFiles([photo], limit - 1, zh)
  assert.throws(() => checkFiles([photo], limit, zh), /最多可放 12 张照片/)
  assert.throws(() => checkFiles([photo, { ...photo, type: 'image/svg+xml' }], 0, zh), /请选择 JPG、PNG、WebP/)
  for (const size of [0, maxBytes + 1]) {
    assert.throws(() => checkFiles([{ ...photo, size }], 0, zh), /每张不超过 25 MB/)
  }
  assert.match(zh.failed(2, zh.dimensions), /第 2 张照片无法打开，本次未添加任何页面。.*8000 万像素/)
  assert.match(zh.failed(1, zh.unreadable), /请换用 JPG 或 PNG/)
  assert.match(zh.sampleError, /示例/)
  assert.match(zh.pdfError, /无法生成 PDF/)
})

test('the two example pages reflect the Chinese guide and produce an image-only PDF in either order', async () => {
  const page = await read(paths['zh-Hans'] + '.html')
  const script = await read('/photos.mjs')
  assert.ok(page.includes('>' + zh.choose + '<'))
  assert.match(page, /id="sample">用两张示例图片试试/)
  assert.match(page, /第 1 页是市集日程，第 2 页是库存清单/)
  assert.match(script, /copy\.samples[\s\S]*samplePhoto\(\.\.\.page\)[\s\S]*addPhotos\(examples\)/)
  assert.deepEqual(zh.samples.map(([name]) => name), ['市集日程.jpg', '库存清单.jpg'])
  assert.ok(!zh.samples[0].flat().join('').includes('咖啡杯'))
  assert.match(zh.samples[1][1], /咖啡杯/)
  assert.match(zh.samples[1][2][0], /48\s+白釉马克杯/)
  // Use the guide's real JPEG originals to check the shared writer without a DOM.
  const pages = await Promise.all(zh.samples.map(async ([name], i) => ({
    name, width: 1250, height: 1610, jpeg: await readFile(web('/samples/catalog-' + (i + 2) + '.jpg'))
  })))
  for (const order of [pages, [...pages].reverse()]) {
    const pdf = Buffer.from(await createPDF(order, 'a4').arrayBuffer())
    assert.ok(pdf.includes('/Count 2'))
    assert.ok(pdf.includes('/MediaBox [0 0 595.2800 841.8900]'))
    assert.ok(pdf.indexOf(order[0].jpeg) > 0 && pdf.indexOf(order[0].jpeg) < pdf.indexOf(order[1].jpeg))
    for (const { name } of order) assert.ok(!pdf.includes(name))
    assert.ok(!pdf.includes('/Font'))
  }
})

test('both languages use one local converter, matching page controls and fixed Store destinations', async () => {
  const source = await read('/photos.mjs')
  const all = source + await read('/photo-pdf.mjs') + await read('/photos-copy.mjs')
  assert.doesNotMatch(all, /innerHTML|insertAdjacentHTML|fetch\(|XMLHttpRequest|sendBeacon|localStorage|sessionStorage|indexedDB|WebSocket/)
  assert.match(source, /photoCopy\(document\.documentElement\.lang\)/)
  assert.match(source, /checkFiles\(input, pages\.length, copy\)/)
  for (const [lang, path] of Object.entries(paths)) {
    const html = await read(path + '.html')
    assert.match(html, /connect-src 'none'; object-src 'none'; base-uri 'none'; form-action 'none'/)
    assert.deepEqual(html.match(/<script [^>]+src="[^"]+">/g), ['<script type="module" src="/photos.mjs">'])
    const ids = [...html.matchAll(/ id="([^"]+)"/g)].map(([, id]) => id)
    assert.equal(new Set(ids).size, ids.length)
    for (const [, id] of source.matchAll(/byId\('(\w+)'\)/g)) assert.ok(ids.includes(id), id)
    assert.match(html, /id="converter" hidden/)
    assert.match(html, /id="status" role="status" aria-live="polite"/)
    assert.match(html, /<label for="size">/)
    const campaign = lang === 'en' ? 'paperlane_pdf_web' : 'paperlane_pdf_web_zh'
    const destination = 'https://apps.apple.com/app/id6780053638?pt=128877661&amp;ct=' + campaign + '&amp;mt=8&amp;ppid=248ff5bf-e6f0-4bf5-8a62-4f3e9204f429'
    assert.deepEqual([...html.matchAll(/<a [^>]*href="(https:[^"]+)"/g)].map(([, href]) => href),
      [destination, destination])
  }
  // Both QR codes decoded at 159, 318 and 477 px with the search preview and their original QR campaigns.
  for (const [prefix, digest] of [
    ['', '20a9fd6161cfe059a0373437bf41258a6dad928f3d403a058aa90a580f3ff09f'],
    ['/zh-hans', '485d790e814e28911768c68527fb2cffed6397cb0afa950112d4388c8e8fc091'],
  ]) {
    const qr = await readFile(web(prefix + '/photos-app.svg'))
    assert.equal(createHash('sha256').update(qr).digest('hex'), digest)
    const page = await read(prefix + '/photos-to-pdf.html')
    assert.ok(page.includes('src="' + prefix + '/photos-app.svg" width="159" height="159"'))
  }
})

test('both PDF downloads explain how to make a searchable copy from the original photos', async () => {
  for (const [lang, path] of Object.entries(paths)) {
    const html = await read(path + '.html')
    const controls = html.match(/<div class="controls" id="controls" hidden>([\s\S]*?)<\/div>/)?.[1]
    assert.ok(controls)
    assert.match(controls, /id="save"[^>]+aria-describedby="search-tip"/)
    const tip = controls.match(/<p id="search-tip">(.+?)<\/p>/)?.[1]
    assert.ok(tip)
    assert.match(tip, lang === 'en' ? /image-only.+original photos.+searchable/ : /只有图片.+保留原图.+可搜索/)
    assert.match(tip, /<a href="#searchable">[^<]*Paperlane[^<]*<\/a>/)
    assert.match(html, /<h2 id="searchable">/)
  }
})

test('search metadata, links and sitemap agree on both clean URLs', async () => {
  const [home, ocr, links, sitemap] = await Promise.all([
    '/index.html', '/searchable-pdf-ocr-iphone.html', '/llms.txt', '/sitemap.xml'
  ].map(read))
  for (const [lang, path] of Object.entries(paths)) {
    const page = await read(path + '.html')
    const url = origin + path
    for (const entry of [home, ocr]) assert.ok(entry.includes('href="' + path + '"'))
    assert.ok(links.includes(url))
    assert.ok(page.includes('<html lang="' + lang + '">'))
    assert.ok(page.includes('rel="canonical" href="' + url + '"'))
    assert.ok(page.includes('property="og:url" content="' + url + '"'))
    assert.match(page, /name="robots" content="index, follow/)
    for (const [locale, alternate] of Object.entries({ ...paths, 'x-default': paths.en })) {
      assert.ok(page.includes('rel="alternate" hreflang="' + locale + '" href="' + origin + alternate + '"'))
      if (alternate !== path) assert.ok(page.includes('href="' + alternate + '"'))
    }
    const data = JSON.parse(page.match(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/)[1])
    assert.equal(data['@type'], 'WebApplication')
    assert.equal(data.url, url)
    assert.equal(data.inLanguage, lang)
    assert.equal(data.offers.price, '0')
    assert.ok(page.includes('>' + data.description + '<'))
    assert.equal(page.match(/<h1>(.*?)<\/h1>/)[1].replace(/<[^>]+>/g, ''), data.name)
    assert.equal(sitemap.split('<loc>' + url + '</loc>').length - 1, 1)
    assert.ok(sitemap.includes('<loc>' + url + '</loc>\n    <lastmod>' + data.dateModified + '</lastmod>'))
  }
})

test('Chinese copy separates browser images, free Apple Vision OCR and Pro text export', async () => {
  const page = await read(paths['zh-Hans'] + '.html')
  const guide = await read('/zh-hans/find-text-photo-pdf-iphone.html')
  assert.match(guide, /href="\/zh-hans\/photos-to-pdf"/)
  assert.match(page, /href="\/zh-hans\/find-text-photo-pdf-iphone"/)
  for (const phrase of ['纯图片 PDF', '无需上传照片', '重新选取原图', 'Apple Vision 在本机识别文字',
    '每次最多导入 12 张照片', '分享可搜索的 PDF 都免费', '免费版含广告', '一次性购买 Paperlane Pro']) {
    assert.ok(page.includes(phrase), phrase)
  }
})

test('each converter offers an original photo to try in Paperlane with a word to look for', async () => {
  for (const [lang, src, digest, phrase] of [
    ['en', '/samples/inventory.jpg', '7371434546864bfede6d5773f082a3929e52f79a7bc721b61fe2910c17413c83', 'speckled'],
    ['zh-Hans', '/samples/catalog-3.jpg', '612d6c160f1aeebc09a30cef89bbfa67c65fab354a65a7e6998270e04c1766c7', '咖啡杯']
  ]) {
    const html = await read(paths[lang] + '.html')
    const panel = html.match(/<aside class="app-link"[^>]*>([\s\S]*?)<\/aside>/)?.[1]
    assert.ok(panel)
    const photo = panel.match(/<a class="example-photo" href="([^"]+)" target="_blank" rel="noopener noreferrer">([\s\S]*?)<\/a>/)
    assert.equal(photo?.[1], src)
    assert.ok(photo[2].includes('src="' + src + '"'))
    assert.match(photo[2], lang === 'en' ? /new tab/ : /新标签页/)
    assert.match(photo[2], lang === 'en' ? /Open the sample photo/ : /打开示例照片/)
    assert.ok(panel.includes('<strong>' + phrase + '</strong>'))
    assert.ok(panel.indexOf(photo[0]) < panel.indexOf('https://apps.apple.com'))
    assert.equal(createHash('sha256').update(await readFile(web(src))).digest('hex'), digest)
    assert.match(panel, lang === 'en' ? /save it to Photos.*Photos to PDF.*Save/s : /存入相册.*照片转 PDF.*保存/s)
  }
})
