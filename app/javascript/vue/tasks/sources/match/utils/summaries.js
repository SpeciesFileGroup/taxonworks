import { shorten } from '@/helpers/strings.js'

// The row's input as one line, its fields (the task's input columns, the
// server's) in order.
export function inputSummary(input, fields) {
  return fields
    .map((field) => input[field])
    .filter(Boolean)
    .join(' · ')
}

// The longest crossRefQuery, in UTF-16 code units: it's sent in a URL, and
// the server refuses query strings over 10 KB (Puma's limit). Encoded, a code
// unit is at most 9 bytes; CrossRef needs far less of a citation to find it.
const CROSSREF_QUERY_MAX_LENGTH = 1000

// A cut crossRefQuery ends at a space if one is this close to the cut.
const CROSSREF_QUERY_BREAK_WITHIN = 100

// What New source's CrossRef search is given for a row with no Source: its
// DOI when one was read, else the citation as given, else its fields as one
// line; cut to CROSSREF_QUERY_MAX_LENGTH, at a space near the cut if
// there is one.
export function crossRefQuery(input, parsed, fields) {
  if (parsed?.doi) return parsed.doi

  const verbatim = input.verbatim?.trim()
  const query =
    verbatim ||
    fields
      .map((field) => input[field]?.trim())
      .filter(Boolean)
      .join(' ')

  return shorten(query, CROSSREF_QUERY_MAX_LENGTH, ' ', {
    ellipsis: '',
    within: CROSSREF_QUERY_BREAK_WITHIN
  })
}

// What the server read from the row - the values compared to each
// candidate - for spotting bad parses.
export function parsedSummary(parsed) {
  if (!parsed) return ''

  const parts = [
    ['authors', parsed.surnames?.join(', ')],
    ['year', parsed.year ? `${parsed.year}${parsed.year_suffix || ''}` : null],
    ['volume', parsed.volume],
    ['first page', parsed.first_page],
    ['DOI', parsed.doi]
  ].filter(([, value]) => value)

  if (!parts.length) return 'Read as: nothing recognized'

  return (
    'Read as: ' + parts.map(([label, value]) => `${label} ${value}`).join(' · ')
  )
}
