import test from 'node:test'
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { readFile } from 'node:fs/promises'
import { fileURLToPath } from 'node:url'
import { createPDF } from '../web/photo-pdf.mjs'

const file = path => fileURLToPath(new URL('../web/' + path, import.meta.url))
const original = 'samples/inventory.jpg'
const imageOnly = 'samples/inventory-image.pdf'
const searchable = 'samples/inventory-searchable.pdf'

test('both PDFs embed the original inventory photo and the PDF writer reproduces the image-only file', async () => {
  const jpeg = await readFile(file(original))
  const pdf = createPDF([{ width: 1408, height: 1848, jpeg }], 'photo')
  assert.ok((await readFile(file(imageOnly))).equals(Buffer.from(await pdf.arrayBuffer())))
  assert.ok((await readFile(file(searchable))).includes(jpeg))
})

test('the exported PDFs give the published search results', t => {
  const extract = path => execFileSync('pdftotext', [file(path), '-'], { encoding: 'utf8' }).trim()
  try {
    assert.equal(extract(imageOnly), '')
    const text = extract(searchable)
    assert.equal(text.match(/\bspeckled\b/gi)?.length, 1)
    assert.match(text, /48\s+speckled\s+mugs/)
    assert.match(text, /espresso\s+Cups/)
  } catch (error) {
    if (error.code === 'ENOENT') return t.skip('Poppler is unavailable')
    throw error
  }
})

test('the converter links to a static search test with both PDFs and the source photo', async () => {
  const converter = await readFile(file('photos-to-pdf.html'), 'utf8')
  const guide = await readFile(file('searchable-pdf-ocr-iphone.html'), 'utf8')
  const sample = await readFile(file('photos.mjs'), 'utf8')
  assert.match(converter, /href="\/searchable-pdf-ocr-iphone#check"/)
  const check = guide.match(/<section id="check"[^>]*>([\s\S]*?)<\/section>/)[1]
  for (const path of [original, imageOnly, searchable]) assert.ok(check.includes('href="/' + path + '"'))
  for (const source of [sample, converter, check]) assert.match(source, /48 speckled mugs/)
  assert.match(check, /0 matches/)
  assert.match(check, /1 match/)
})
