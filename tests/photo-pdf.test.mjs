import test from 'node:test'
import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import { checkFiles, checkHeader, createPDF, DimensionError, fit, limit, maxBytes, pageSize } from '../web/photo-pdf.mjs'

const file = { type: 'image/jpeg', size: 1000 }
const demo = {width: 800, height: 1200, jpeg: new Uint8Array([255, 216, 0, 12, 146, 255, 217])}

test('new and existing pages share one limit', () => {
  checkFiles(Array(limit).fill(file), 0)
  checkFiles([file], limit - 1)
  assert.throws(() => checkFiles([file], limit))
  assert.throws(() => checkFiles(Array(limit + 1).fill(file), 0))
})

test('an unsupported file fails the entire incoming selection', () => {
  for (const bad of [{...file, size: 0}, {...file, size: maxBytes + 1}, {type:'image/svg+xml', size: 200}]) {
    assert.throws(() => checkFiles([file, bad, file], 0))
  }
})

test('does not upscale a small source or lose the ratio of a large one', () => {
  assert.deepEqual(fit(600, 800), [600, 800])
  assert.deepEqual(fit(6600, 3300), [2200, 1100])
  assert.deepEqual(fit(1, 8000), [1, 2200])
  for (const v of [0, -1, NaN, Infinity, 0.3]) assert.throws(() => fit(v, 123), DimensionError)
  assert.throws(() => fit(11000, 9000), DimensionError)
})

test('oversized PNG, progressive JPEG and WebP are detected from headers without decoding', () => {
  const png = new DataView(new ArrayBuffer(24))
  png.setUint32(0, 0x89504e47)
  png.setUint32(12, 0x49484452)
  png.setUint32(16, 10000)
  png.setUint32(20, 10000)
  assert.throws(() => checkHeader(png.buffer), DimensionError)
  png.setUint32(20, 8000)
  checkHeader(png.buffer)
  const jpeg = new Uint8Array(30)
  jpeg.set([255,216,255,224,0,4,0,0,255,194,0,17,8,39,16,39,16])
  assert.throws(() => checkHeader(jpeg.buffer), DimensionError)
  const webp = new DataView(new ArrayBuffer(30))
  webp.setUint32(8, 0x57454250)
  webp.setUint32(12, 0x56503858)
  webp.setUint16(24, 9999, true)
  webp.setUint16(27, 9999, true)
  assert.throws(() => checkHeader(webp.buffer), DimensionError)
  webp.setUint32(12, 0x56503820)
  webp.setUint16(26, 9999, true)
  webp.setUint16(28, 9999, true)
  assert.throws(() => checkHeader(webp.buffer), DimensionError)
  webp.setUint32(12, 0x5650384c)
  webp.setUint32(21, (9999 << 14) | 9999, true)
  assert.throws(() => checkHeader(webp.buffer), DimensionError)
  for (let i = 0; i < 24; i++) checkHeader(jpeg.buffer.slice(0, i))
})

test('print sizes follow orientation and photo pages keep the original ratio', () => {
  assert.deepEqual(pageSize(200, 100, 'letter'), [792, 612])
  assert.deepEqual(pageSize(200, 300, 'a4'), [595.28, 841.89])
  assert.deepEqual(pageSize(100, 200, 'photo'), [396, 792])
  assert.throws(() => pageSize(200, 100, 'custom'))
})

test('empty, excessive, and unencoded photo batches do not produce downloads', () => {
  assert.throws(() => createPDF([], 'letter'))
  assert.throws(() => createPDF(Array(limit + 1).fill(demo), 'a4'))
  assert.throws(() => createPDF([{ ...demo, jpeg: new Uint8Array(8) }], 'photo'))
})

for (const count of [1, 2, 12]) {
  test(count + ' pages have correct cross references, stream lengths, order and no filenames', async () => {
    const pages = Array.from({length: count}, (_, i) => ({
      ...demo, name: 'private-' + i + '.jpg', width: 401 + i, jpeg: new Uint8Array([255,216,i,237,10,0,255,217])
    }))
    const blob = createPDF(pages, 'letter')
    assert.equal(blob.type, 'application/pdf')
    const data = Buffer.from(await blob.arrayBuffer()).toString('latin1')
    assert.ok(data.startsWith('%PDF-1.4'))
    assert.ok(!data.includes('private-'))
    assert.equal(data.match(/\/Type \/Page\b/g).length, count)
    const start = Number(data.match(/startxref\n([0-9]+)\n%%EOF\n$/)[1])
    const table = data.slice(start).split('\n')
    assert.equal(table[0], 'xref')
    assert.equal(table[1], '0 ' + (count * 3 + 3))
    for (let id = 1; id <= count * 3 + 2; id++) {
      const offset = Number(table[id + 2].slice(0, 10))
      assert.ok(data.startsWith(id + ' 0 obj\n', offset))
    }
    const streams = Array.from(data.matchAll(/\/Length (\d+) >>\nstream\n([\s\S]*?)\nendstream/g))
    assert.equal(streams.length, count * 2)
    streams.forEach((match, i) => {
      assert.equal(match[2].length, Number(match[1]))
      if (i % 2 === 0) assert.equal(match[2].charCodeAt(2), i / 2)
    })
  })
}

test('the converter forbids network connections and renders filenames as text', async () => {
  const load = path => readFile(new URL('../web/' + path, import.meta.url), 'utf8')
  const html = await load('photos-to-pdf.html')
  const source = (await load('photos.mjs')) + (await load('photo-pdf.mjs'))
  assert.match(html, /connect-src 'none'/)
  assert.match(html, /form-action 'none'/)
  assert.doesNotMatch(source, /innerHTML|insertAdjacentHTML|fetch\(|XMLHttpRequest|sendBeacon|localStorage|sessionStorage|indexedDB|WebSocket/)
  assert.match(source, /name\.textContent = page\.name/)
  const header = source.indexOf('checkHeader(await file.slice')
  const beginLoading = source.indexOf('image.src = url')
  const decode = source.indexOf('await image.decode()')
  assert.ok(header >= 0 && beginLoading > header && decode > beginLoading)
})
