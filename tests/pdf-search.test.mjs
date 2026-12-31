import test from 'node:test'
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { readFile } from 'node:fs/promises'
import { fileURLToPath } from 'node:url'
import { createPDF } from '../web/photo-pdf.mjs'
import { photoCopy } from '../web/photos-copy.mjs'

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
  const sample = photoCopy('en').samples[1][2].join(' ')
  assert.match(converter, /href="\/searchable-pdf-ocr-iphone#check"/)
  const check = guide.match(/<section id="check"[^>]*>([\s\S]*?)<\/section>/)[1]
  for (const path of [original, imageOnly, searchable]) assert.ok(check.includes('href="/' + path + '"'))
  for (const source of [sample, converter, check]) assert.match(source, /48 speckled mugs/)
  assert.match(check, /0 matches/)
  assert.match(check, /1 match/)
})

test('the app guide distinguishes a photo batch, an extra page and a paid PDF merge', async () => {
  const guide = await readFile(file('searchable-pdf-ocr-iphone.html'), 'utf8')
  const steps = guide.match(/<section id="paperlane"[^>]*>([\s\S]*?)<\/section>/)[1]
  assert.match(steps, /Photos to PDF[\s\S]*up to 12 photos/i)
  assert.match(steps, /Crop[\s\S]*Move page earlier[\s\S]*Move page later[\s\S]*Remove page[\s\S]*Save/)
  assert.match(steps, /Manage pages[\s\S]*Add page[\s\S]*recogniz/)
  assert.match(steps, /Combine PDFs[\s\S]*Pro/)
  assert.doesNotMatch(guide, /save each photo separately|without recognizing its text/)
  const converter = await readFile(file('photos-to-pdf.html'), 'utf8')
  assert.match(converter, /image-only PDF/)
  assert.match(converter, /href="\/searchable-pdf-ocr-iphone#paperlane"/)
})

test('visible questions match the structured FAQ, including the free photo workflow', async () => {
  const home = await readFile(file('index.html'), 'utf8')
  const faq = [...home.matchAll(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/g)]
    .map(([, json]) => JSON.parse(json)).find(data => data['@type'] === 'FAQPage')
  const visible = [...home.matchAll(/<details><summary>(.*?)<\/summary><p>(.*?)<\/p><\/details>/g)]
    .map(([, question, answer]) => [question, answer])
  assert.deepEqual(visible, faq.mainEntity.map(q => [q.name, q.acceptedAnswer.text]))
  assert.ok(visible.some(([, a]) => /Photos to PDF/.test(a) && /12 photos/.test(a) && /free/i.test(a)))
})

test('product terms and pricing include searchable PDFs in the free app', async () => {
  const terms = await readFile(file('terms/index.html'), 'utf8')
  const pricing = await readFile(file('pricing.md'), 'utf8')
  assert.match(terms, /searchable PDF[^.]*free/i)
  assert.match(pricing.split('## Paperlane Pro')[0], /12 photos/)
})
