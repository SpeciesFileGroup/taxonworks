function downloadTextFile (text, fileType, fileName) {
  downloadBlob(new Blob([text], { type: fileType }), fileName)
}

function downloadBlob (blob, fileName) {
  const fileType = blob.type
  const a = document.createElement('a')

  a.download = fileName
  a.href = URL.createObjectURL(blob)
  a.dataset.downloadurl = [fileType, a.download, a.href].join(':')
  a.style.display = 'none'
  document.body.appendChild(a)
  a.click()
  document.body.removeChild(a)
  setTimeout(() => { URL.revokeObjectURL(a.href) }, 1500)
}

function blobToArrayBuffer (blob) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader()

    reader.addEventListener('loadend', (_) => {
      resolve(reader.result)
    })
    reader.addEventListener('error', reject)
    reader.readAsArrayBuffer(blob)
  })
}

// e.g. '12 MB', '1.3 GB'
function formatBytes(bytes) {
  const mb = bytes / 2 ** 20
  if (mb >= 1024) return `${(mb / 1024).toFixed(1)} GB`
  return `${mb < 10 ? mb.toFixed(1) : Math.round(mb)} MB`
}

// The length of text in UTF-8 bytes, without encoding it.
function utf8ByteLength(text) {
  let bytes = 0
  for (let i = 0; i < text.length; i++) {
    const code = text.charCodeAt(i)
    if (code < 0x80) bytes += 1
    else if (code < 0x800 || (code >= 0xd800 && code < 0xe000)) bytes += 2
    else bytes += 3
  }
  return bytes
}

export {
  blobToArrayBuffer,
  downloadBlob,
  downloadTextFile,
  formatBytes,
  utf8ByteLength
}