import { checkFiles, checkHeader, createPDF, DimensionError, fit, limit } from './photo-pdf.mjs'

const byId = id => document.getElementById(id)
const converter = byId('converter')
const files = byId('files')
const drop = byId('drop')
const choose = byId('choose')
const sample = byId('sample')
const list = byId('pages')
const clear = byId('clear')
const status = byId('status')
const size = byId('size')
const save = byId('save')
const pages = []
let busy = false
let previousPDF

function message(text, problem = false) {
  status.classList.toggle('problem', problem)
  status.textContent = text
}

function draw(width, height, paint) {
  const canvas = document.createElement('canvas')
  canvas.width = width
  canvas.height = height
  const ctx = canvas.getContext('2d', {alpha: false})
  if (!ctx) throw new Error('This browser could not prepare the photo. Try a smaller image.')
  ctx.fillStyle = 'white'
  ctx.fillRect(0, 0, width, height)
  paint(ctx)
  return canvas
}

async function jpegBlob(canvas) {
  try {
    const blob = await new Promise(resolve => canvas.toBlob(resolve, 'image/jpeg', 0.9))
    if (!blob || blob.type !== 'image/jpeg') throw new Error('Your browser could not convert this photo to JPEG.')
    return blob
  } finally {
    canvas.width = canvas.height = 1
  }
}

async function toPage(file) {
  checkHeader(await file.slice(0, 262144).arrayBuffer())
  const url = URL.createObjectURL(file)
  const image = new Image()
  try {
    image.decoding = 'async'
    await new Promise((resolve, reject) => {
      image.onload = resolve
      image.onerror = reject
      image.src = url
    })
    const [width, height] = fit(image.naturalWidth, image.naturalHeight)
    await image.decode()
    const canvas = draw(width, height, ctx => ctx.drawImage(image, 0, 0, width, height))
    const scale = Math.min(1, 128 / Math.max(width, height))
    const preview = draw(Math.max(1, Math.round(width * scale)), Math.max(1, Math.round(height * scale)),
      ctx => ctx.drawImage(canvas, 0, 0, ctx.canvas.width, ctx.canvas.height))
    const jpeg = new Uint8Array(await (await jpegBlob(canvas)).arrayBuffer())
    return { name: file.name, width, height, jpeg, preview: URL.createObjectURL(await jpegBlob(preview)) }
  } finally {
    image.removeAttribute('src')
    URL.revokeObjectURL(url)
  }
}

function button(text, label, action, disabled = false) {
  const control = document.createElement('button')
  control.type = 'button'
  control.textContent = text
  control.title = label
  control.setAttribute('aria-label', label)
  control.disabled = disabled
  control.addEventListener('click', action)
  return control
}

function focusPage(index, control) {
  const row = list.children[index]
  if (!row) return choose.focus()
  const buttons = row.querySelectorAll('button')
  const target = buttons[control]
  if (!target.disabled) target.focus()
  else buttons[control === 0 ? 1 : 0].focus()
}

function move(index, direction) {
  if (busy) return
  const to = index + direction
  if (to < 0 || to >= pages.length) return
  const [page] = pages.splice(index, 1)
  pages.splice(to, 0, page)
  render('Moved page ' + (index + 1) + ' to position ' + (to + 1) + '.')
  focusPage(to, direction < 0 ? 0 : 1)
}

function remove(index) {
  if (busy) return
  const [page] = pages.splice(index, 1)
  URL.revokeObjectURL(page.preview)
  render('Removed page ' + (index + 1) + '.')
  focusPage(Math.min(index, pages.length - 1), 2)
}

function rowFor(page, index) {
  const number = index + 1
  const row = document.createElement('li')
  const thumb = new Image()
  thumb.src = page.preview
  thumb.alt = ''
  const label = document.createElement('div')
  label.className = 'label'
  label.textContent = 'Page ' + number
  const name = document.createElement('small')
  name.dir = 'auto'
  name.textContent = page.name
  name.title = page.name
  label.append(name)
  const buttons = document.createElement('div')
  buttons.append(
    button('↑', 'Move page ' + number + ' earlier', () => move(index, -1), index === 0),
    button('↓', 'Move page ' + number + ' later', () => move(index, 1), index === pages.length - 1),
    button('×', 'Remove page ' + number, () => remove(index))
  )
  row.append(thumb, label, buttons)
  return row
}

function render(info = '') {
  const count = pages.length
  const hasPages = count !== 0
  if (previousPDF) URL.revokeObjectURL(previousPDF)
  previousPDF = undefined
  save.removeAttribute('href')
  byId('controls').hidden = true
  byId('heading').hidden = !hasPages
  byId('count').textContent = count === 1 ? '1 page' : count + ' pages'
  drop.classList.toggle('populated', hasPages)
  byId('empty').hidden = sample.hidden = byId('formats').hidden = hasPages
  choose.hidden = count >= limit
  choose.textContent = hasPages ? 'Add photos' : 'Choose photos'
  list.replaceChildren(...pages.map(rowFor))
  if (hasPages) {
    try {
      const pdf = createPDF(pages, size.value)
      previousPDF = URL.createObjectURL(pdf)
      save.href = previousPDF
      const label = pdf.size < 1000000 ? Math.ceil(pdf.size / 1000) + ' KB' : (pdf.size / 1000000).toFixed(1) + ' MB'
      save.textContent = 'Download PDF · ' + label
      byId('controls').hidden = false
    } catch {
      message('Couldn’t create the PDF. Try removing a page or using smaller photos.', true)
      return
    }
  }
  message(info)
}

async function addPhotos(input) {
  if (busy || !input.length) return
  try {
    checkFiles(input, pages.length)
  } catch (error) {
    message(error.message, true)
    return
  }
  busy = true
  const restoreFocus = converter.contains(document.activeElement)
  drop.setAttribute('aria-busy', 'true')
  choose.disabled = sample.disabled = clear.disabled = size.disabled = true
  byId('controls').hidden = true
  list.inert = true
  const incoming = []
  try {
    for (const file of input) {
      message('Preparing photo ' + (incoming.length + 1) + ' of ' + input.length + '…')
      incoming.push(await toPage(file))
    }
    pages.push(...incoming)
    render('Your PDF is ready. Use the arrows to change page order.')
    if (restoreFocus && document.activeElement === document.body && previousPDF) save.focus()
  } catch (error) {
    for (const page of incoming) URL.revokeObjectURL(page.preview)
    byId('controls').hidden = !previousPDF
    const hint = error instanceof DimensionError ? error.message : 'Try a JPG or PNG.'
    message('Photo ' + (incoming.length + 1) + ' could not be opened. No new pages were added. ' + hint, true)
  } finally {
    list.inert = false
    choose.disabled = sample.disabled = clear.disabled = size.disabled = false
    drop.removeAttribute('aria-busy')
    busy = false
  }
}

async function samplePhoto(name, title, lines) {
  const canvas = draw(800, 1050, ctx => {
    ctx.fillStyle = '#a73820'
    ctx.font = 'bold 24px sans-serif'
    ctx.fillText('WILLOW   /   CERAMICS', 64, 96)
    ctx.fillStyle = '#1a1714'
    ctx.font = 'bold 62px Georgia, serif'
    ctx.fillText(title, 64, 210)
    ctx.font = '34px sans-serif'
    lines.forEach((text, i) => {
      ctx.fillStyle = '#e4dccd'
      ctx.fillRect(64, 310 + 125 * i, 672, 2)
      ctx.fillStyle = '#1a1714'
      ctx.fillText(text, 64, 384 + 125 * i)
    })
  })
  return new File([await jpegBlob(canvas)], name, {type: 'image/jpeg'})
}

choose.addEventListener('click', () => files.click())
files.addEventListener('change', () => {
  const chosen = Array.from(files.files)
  files.value = ''
  addPhotos(chosen)
})
for (const type of ['dragover', 'drop']) {
  window.addEventListener(type, event => event.preventDefault())
}
drop.addEventListener('dragover', () => drop.classList.add('drag'))
drop.addEventListener('dragleave', () => drop.classList.remove('drag'))
drop.addEventListener('drop', event => {
  drop.classList.remove('drag')
  addPhotos(Array.from(event.dataTransfer.files))
})
size.addEventListener('change', () => render('Page size updated.'))
clear.addEventListener('click', () => {
  for (const page of pages) URL.revokeObjectURL(page.preview)
  pages.length = 0
  render('Cleared all pages.')
  choose.focus()
})
sample.addEventListener('click', async () => {
  if (busy) return
  sample.disabled = true
  try {
    const first = await samplePhoto('Checklist.jpg', 'Market checklist', ['Canvas canopy', 'Oak display stands', 'Two folding tables', 'Card reader and cable', 'Paper bags and labels'])
    const second = await samplePhoto('Inventory.jpg', 'Studio inventory', ['48 speckled mugs', '35 small plates', '32 espresso cups', '20 oatmeal bowls', '18 pitchers'])
    if (!pages.length && !busy) await addPhotos([first, second])
  } catch {
    message('Couldn’t prepare the sample. Choose a photo on this device instead.', true)
  } finally {
    sample.disabled = false
  }
})
converter.hidden = false
