// The row's input as one line, its fields (the task's input columns, the
// server's) in order.
export function inputSummary(input, fields) {
  return fields
    .map((field) => input[field])
    .filter(Boolean)
    .join(' · ')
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
