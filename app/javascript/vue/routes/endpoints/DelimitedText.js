import AjaxCall from '@/helpers/ajaxCall'

const BASE = '/tasks/shared/delimited_text'

// The most text either parses, as the server's Utilities::CSV::MAX_BYTES:
// larger text is refused (413), so a task can refuse it before sending.
export const DELIMITED_TEXT_MAX_BYTES = 50 * 1024 * 1024

// Both answer 422 with `base` errors when the text can't be read, 413 when
// it's over the server's limit (Utilities::CSV::MAX_BYTES). maxRows: the
// most rows (lines) wanted; `more` says whether there are others.
export const DelimitedText = {
  // { headers, rows: [{ header: value }], more } from CSV or TSV text,
  // header row first.
  parse: (text, { maxRows } = {}) =>
    AjaxCall('post', `${BASE}/parse.json`, { delimited_text: text, max_rows: maxRows }),

  // { lines: [String], more } from text with one value per line and no
  // header row.
  parseLines: (text, { maxRows } = {}) =>
    AjaxCall('post', `${BASE}/parse_lines.json`, { delimited_text: text, max_rows: maxRows })
}
