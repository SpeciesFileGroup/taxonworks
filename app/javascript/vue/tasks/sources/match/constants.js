import { FILTER_ALL } from '@/composables/usePagedList.js'

export const MAX_ROWS = 3000

// Rows sent per /sources/match request; the server allows at most
// SourcesController::MATCH_ROWS_LIMIT (500).
export const CHUNK_SIZE = 200

// The longest value (verbatim or field) a row may have, the server's
// Match::Source::InputRow::MAX_LENGTH; rows with longer ones are refused.
export const MAX_FIELD_LENGTH = 10000

// The most the fuzzy option allows, as the server's
// Match::Source::Field::Authors::MAX_EDITS; first author distances above it
// are capped by the server.
export const MAX_AUTHOR_EDITS = 3

// The server's Match::Source::Options::MAX_YEAR_TOLERANCE; candidates are
// gathered up to this many years from a row's year.
export const MAX_YEAR_TOLERANCE = 2

export const ROWS_PER_PAGE = 100

// Input columns are recognized by these names only (see InputPanel); any
// other column is ignored.
export const FIELD = {
  VERBATIM: 'verbatim',
  AUTHORS: 'authors',
  YEAR: 'year',
  TITLE: 'title',
  JOURNAL: 'journal',
  VOLUME: 'volume',
  PAGES: 'pages',
  DOI: 'doi'
}

// Tooltips for the example table, only where they add something the
// example rows don't show.
export const FIELD_HELP = {
  [FIELD.VERBATIM]: 'Split into authors, year, and the rest where possible',
  [FIELD.YEAR]: 'May have a letter suffix, e.g. 1936a',
  [FIELD.VOLUME]: 'May include issue and pages, e.g. 10(2):149-158',
  [FIELD.PAGES]:
    "The first page is compared: it agrees with any of the Source's pages, or a page within any of its ranges",
  [FIELD.DOI]: 'With or without https://doi.org/'
}

// The fields a candidate is compared on (Match::Source::Field), in the
// order its chips show them.
export const COMPARED_FIELDS = [
  { key: 'doi', label: 'DOI' },
  { key: 'authors', label: 'Authors' },
  { key: 'year', label: 'Year' },
  { key: 'title', label: 'Title' },
  { key: 'journal', label: 'Journal' },
  { key: 'volume', label: 'Volume' },
  { key: 'page', label: 'Page' }
]

// A row's status: the server's (Match::Source::Evaluation#status), or the
// curator's decision.
export const STATUS = {
  MATCHED: 'matched',
  SELECTED: 'selected', // the curator picked the Source
  AMBIGUOUS: 'ambiguous',
  UNMATCHED: 'unmatched',
  NO_MATCH: 'no_match', // the curator said none of the candidates is it
  EMPTY: 'empty'
}

export const STATUS_LABELS = {
  [STATUS.MATCHED]: 'Matched',
  [STATUS.SELECTED]: 'User selected',
  [STATUS.AMBIGUOUS]: 'Ambiguous',
  [STATUS.UNMATCHED]: 'Unmatched',
  [STATUS.NO_MATCH]: 'No match (user)',
  [STATUS.EMPTY]: 'Empty'
}

// VBadge colors; purple is the curator's decision.
export const STATUS_BADGE_COLORS = {
  [STATUS.MATCHED]: 'green',
  [STATUS.SELECTED]: 'purple',
  [STATUS.AMBIGUOUS]: 'yellow',
  [STATUS.UNMATCHED]: 'red',
  [STATUS.NO_MATCH]: 'purple',
  [STATUS.EMPTY]: 'default'
}

// The row has a Source (e.g. to export).
export const FOUND_STATUSES = [STATUS.MATCHED, STATUS.SELECTED]

// The row has no Source and needs one (e.g. to create).
export const NOT_FOUND_STATUSES = [STATUS.UNMATCHED, STATUS.NO_MATCH]

export const ROW_FILTER = {
  ALL: FILTER_ALL,
  MATCHED: STATUS.MATCHED,
  AMBIGUOUS: STATUS.AMBIGUOUS,
  UNMATCHED: STATUS.UNMATCHED,
  SELECTED: STATUS.SELECTED,
  NO_MATCH: STATUS.NO_MATCH,
  NOT_IN_PROJECT: 'not_in_project'
}

export const NOT_IN_PROJECT_LABEL = 'Source not in project'

export const ROW_FILTER_LABELS = {
  [ROW_FILTER.ALL]: 'All',
  [ROW_FILTER.MATCHED]: STATUS_LABELS[STATUS.MATCHED],
  [ROW_FILTER.AMBIGUOUS]: STATUS_LABELS[STATUS.AMBIGUOUS],
  [ROW_FILTER.UNMATCHED]: STATUS_LABELS[STATUS.UNMATCHED],
  [ROW_FILTER.SELECTED]: STATUS_LABELS[STATUS.SELECTED],
  [ROW_FILTER.NO_MATCH]: STATUS_LABELS[STATUS.NO_MATCH],
  [ROW_FILTER.NOT_IN_PROJECT]: NOT_IN_PROJECT_LABEL
}

// How a single field of a candidate compares to its row
// (Match::Source::Field#check).
export const CHECK = {
  PASS: 'pass', // agrees
  DIFFERS: 'differs', // disagrees, but the options don't require it to agree
  FAIL: 'fail', // disagrees and the options require it to agree
  NONE: 'none' // not compared, missing from the row or the Source
}

export const CHECK_BADGE_COLORS = {
  [CHECK.PASS]: 'green',
  [CHECK.DIFFERS]: 'yellow',
  [CHECK.FAIL]: 'red',
  [CHECK.NONE]: 'default'
}

export const AUTHOR_SCOPE = {
  FIRST: 'first', // the row's first author is the Source's first author
  ROW: 'row', // ... and every other author in the row is in the Source
  ALL: 'all' // ... and the Source has no others
}

export const AUTHOR_SCOPE_OPTIONS = [
  { value: AUTHOR_SCOPE.FIRST, label: 'First author agrees' },
  {
    value: AUTHOR_SCOPE.ROW,
    label: 'First author agrees, and all others in the row are in the Source',
    description: 'Allows rows that list only some authors (et al.).'
  },
  { value: AUTHOR_SCOPE.ALL, label: 'Same authors' }
]

export const AUTHOR_MATCHING = {
  EXACT: 'exact',
  FOLDED: 'folded',
  FUZZY: 'fuzzy'
}

export const AUTHOR_MATCHING_OPTIONS = [
  {
    value: AUTHOR_MATCHING.EXACT,
    label: 'Exact',
    description:
      'Surnames spelled identically, name particles aside ' +
      '(van der Merwe = Merwe).'
  },
  {
    value: AUTHOR_MATCHING.FOLDED,
    label: 'Ignore diacritics and case',
    description:
      'Müller = Muller, De Long = DeLong; name particles are optional ' +
      '(van der Merwe = Merwe).'
  },
  {
    value: AUTHOR_MATCHING.FUZZY,
    label: 'Fuzzy',
    description: 'As above, also allowing misspellings.'
  }
]

// The task's preset: what it starts with (until the user's last options are
// remembered) and what Reset returns to. The task owns it - the server has no
// defaults (every option is sent with each match), and the API has its own
// preset (Match::Source::Options::API_PRESET), which doesn't follow this one.
//
// A fresh object each call, so callers never share mutable state.
export function defaultOptions() {
  return {
    limitToProject: false,
    preferProjectSources: true,
    yearTolerance: 0,
    matchYearSuffix: false,
    authorScope: AUTHOR_SCOPE.ROW,
    authorMatching: AUTHOR_MATCHING.FUZZY,
    authorMaxEdits: 1,
    requireFirstAuthorInitials: true,
    minTitleSimilarity: 0.6,
    minJournalSimilarity: 0,
    requireVolume: true,
    requirePage: true
  }
}
