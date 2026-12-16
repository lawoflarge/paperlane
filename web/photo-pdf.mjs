// Each image comes from an opaque RGB canvas in this browser.
export const limit = 12
export const maxBytes = 25 * 1024 * 1024
export const formats = ['image/jpeg', 'image/png', 'image/webp', 'image/heic', 'image/heif']
export class DimensionError extends Error {}

export function checkFiles(files, existing) {
  if (!files.length) return
  if (files.length + existing > limit) throw new Error('Choose up to 12 photos in total.')
  for (const file of files) {
    if (!formats.includes(file.type)) throw new Error('Choose JPG, PNG, WebP or a supported HEIC photo.')
    if (!file.size || file.size > maxBytes) throw new Error('Choose nonempty photos up to 25 MB each.')
  }
}

export function fit(width, height) {
  if (![width, height].every(n => Number.isSafeInteger(n) && n > 0) || width * height > 80000000) {
    throw new DimensionError('Choose a smaller photo, up to 80 megapixels.')
  }
  const scale = Math.min(1, 2200 / Math.max(width, height))
  return [width, height].map(value => Math.max(1, Math.round(scale * value)))
}

// Check common large raster formats before handing the file to an image decoder.
// The browser reports the final, orientation-aware dimensions for all formats.
export function checkHeader(buffer) {
  const view = new DataView(buffer)
  if (view.byteLength < 24) return
  const byte = i => view.getUint8(i)
  const word = i => view.getUint16(i)
  const tag = i => view.getUint32(i)
  if (tag(0) === 0x89504e47 && tag(12) === 0x49484452) {
    fit(tag(16), tag(20))
  } else if (tag(8) === 0x57454250 && view.byteLength >= 30) {
    if (tag(12) === 0x56503858) {
      const size = i => 1 + byte(i) + 256 * byte(i + 1) + 65536 * byte(i + 2)
      fit(size(24), size(27))
    } else if (tag(12) === 0x5650384c) {
      const packed = view.getUint32(21, true)
      fit(1 + (packed & 16383), 1 + ((packed >>> 14) & 16383))
    } else if (tag(12) === 0x56503820) {
      fit(view.getUint16(26, true) & 16383, view.getUint16(28, true) & 16383)
    }
  } else if (word(0) === 0xffd8) {
    let i = 2
    while (i + 9 <= view.byteLength && byte(i) === 0xff) {
      const marker = byte(i + 1)
      if (marker === 0xda || marker === 0xd9) break
      if (marker === 0xff) { i++; continue }
      if (marker >= 0xc0 && marker <= 0xcf && ![0xc4, 0xc8, 0xcc].includes(marker)) {
        fit(word(i + 7), word(i + 5))
        break
      }
      const size = word(i + 2)
      if (size < 2) break
      i += size + 2
    }
  }
}

export function pageSize(width, height, format) {
  if (format === 'photo') {
    const scale = 792 / Math.max(width, height)
    return [width * scale, height * scale]
  }
  if (format !== 'letter' && format !== 'a4') throw new Error('Choose a page size.')
  const size = format === 'letter' ? [612, 792] : [595.28, 841.89]
  return width > height ? size.reverse() : size
}

export function createPDF(pages, format) {
  if (!pages.length || pages.length > limit) throw new Error('Choose between 1 and 12 photos.')
  const chunks = []
  const offsets = [0]
  const encoder = new TextEncoder()
  let length = 0

  function write(value) {
    const data = typeof value === 'string' ? encoder.encode(value) : value
    chunks.push(data)
    length += data.byteLength
  }

  function object(content, stream) {
    offsets.push(length)
    write(offsets.length - 1 + ' 0 obj\n<< ' + content)
    if (stream) {
      write(' /Length ' + stream.byteLength + ' >>\nstream\n')
      write(stream)
      write('\nendstream')
    } else {
      write(' >>')
    }
    write('\nendobj\n')
  }

  write('%PDF-1.4\n%')
  write(new Uint8Array([226, 227, 207, 211, 10]))
  object('/Type /Catalog /Pages 2 0 R')
  const kids = pages.map((_, i) => (i * 3 + 3) + ' 0 R').join(' ')
  object('/Type /Pages /Count ' + pages.length + ' /Kids [' + kids + ']')

  for (const {width, height, jpeg} of pages) {
    fit(width, height)
    if (!(jpeg instanceof Uint8Array) || jpeg.length < 4 || jpeg[0] !== 255 || jpeg[1] !== 216 ||
        jpeg.at(-2) !== 255 || jpeg.at(-1) !== 217) throw new Error('The photo could not be encoded.')
    const [w, h] = pageSize(width, height, format)
    const scale = Math.min(w / width, h / height)
    const drawWidth = width * scale
    const drawHeight = height * scale
    const matrix = [drawWidth, 0, 0, drawHeight, (w - drawWidth) / 2, (h - drawHeight) / 2]
      .map(n => n.toFixed(4)).join(' ')
    const index = offsets.length
    object('/Type /Page /Parent 2 0 R /MediaBox [0 0 ' + w.toFixed(4) + ' ' + h.toFixed(4) +
      '] /Resources << /XObject << /Photo ' + (index + 1) + ' 0 R >> >> /Contents ' + (index + 2) + ' 0 R')
    object('/Type /XObject /Subtype /Image /Width ' + width + ' /Height ' + height +
      ' /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode', jpeg)
    object('', encoder.encode('q\n' + matrix + ' cm\n/Photo Do\nQ'))
  }

  const xref = length
  write('xref\n0 ' + offsets.length + '\n0000000000 65535 f \n')
  for (const offset of offsets.slice(1)) write(String(offset).padStart(10, '0') + ' 00000 n \n')
  write('trailer\n<< /Size ' + offsets.length + ' /Root 1 0 R >>\nstartxref\n' + xref + '\n%%EOF\n')
  return new Blob(chunks, { type: 'application/pdf' })
}
