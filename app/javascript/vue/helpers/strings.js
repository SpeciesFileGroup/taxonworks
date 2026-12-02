function capitalize(str = '') {
  if (typeof str !== 'string') {
    return str
  }

  return str.charAt(0).toUpperCase() + str.substring(1)
}

function decapitalize(str = '') {
  if (typeof str !== 'string') {
    return str
  }

  return str.charAt(0).toLowerCase() + str.substring(1)
}

// The first half of a character, at the end of a string. JavaScript strings
// are UTF-16: a character outside the Basic Multilingual Plane (an emoji,
// say, or a rare CJK character) is two code units, a "high surrogate" in
// \uD800-\uDBFF followed by a "low surrogate". `slice` counts code units, so
// it can cut between the two, leaving half a character that shows as �.
const TRAILING_HALF_CHARACTER = /[\uD800-\uDBFF]$/

// `str` cut to at most `maxLen` characters, then `ellipsis` (not counted in
// maxLen). It's cut at the last `separator` if one is within `within`
// characters of maxLen, else at maxLen (never through a character outside
// the Basic Multilingual Plane, which counts as two).
function shorten(
  str,
  maxLen,
  separator = ' ',
  { ellipsis = ' ...', within = Infinity } = {}
) {
  if (str.length <= maxLen) return str

  const separatorIndex = str.lastIndexOf(separator, maxLen)
  const head =
    separatorIndex > 0 && maxLen - separatorIndex <= within
      ? str.slice(0, separatorIndex)
      : str.slice(0, maxLen).replace(TRAILING_HALF_CHARACTER, '')

  return `${head}${ellipsis}`
}

function toSnakeCase(string) {
  return string
    .replace(/\s+/g, '_')
    .replace(/[A-Z]/g, (letter) => `_${letter.toLowerCase()}`)
    .replace(/-+/g, '_')
    .replace(/_+/g, '_')
    .replace(/^_/, '')
    .replace(/_$/, '')
    .toLowerCase()
}

function toPascalCase(str) {
  const words = str.replace(/([a-z])([A-Z])/g, '$1 $2').split(/[_-\s]+/)
  const pascalCaseStr = words
    .map((word) => word.charAt(0).toUpperCase() + word.slice(1).toLowerCase())
    .join('')

  return pascalCaseStr
}

function replaceAt(index, string, newString) {
  return index > -1
    ? string.substr(0, index) +
        newString +
        string.substr(index + newString.length)
    : string
}

function stringInline(text) {
  return text.replace(/\s+|\n|\r/g, ' ').trim()
}

function humanize(text = '') {
  if (typeof text !== 'string') {
    return text
  }

  return text
    .replace(/^[\s_]+|[\s_]+$/g, '')
    .replace(/[_\s]+/g, ' ')
    .replace(/^[a-z]/, (m) => m.toUpperCase())
}

function isEmpty(stringVar) {
  return stringVar == null || stringVar === ''
}

// pluralize(1, 'row') => 'row', pluralize(2, 'row') => 'rows',
// pluralize(2, 'already exists', 'already exist') => 'already exist'
function pluralize(count, singular, plural = `${singular}s`) {
  return count === 1 ? singular : plural
}

export {
  capitalize,
  decapitalize,
  shorten,
  toSnakeCase,
  replaceAt,
  stringInline,
  humanize,
  isEmpty,
  pluralize,
  toPascalCase
}
