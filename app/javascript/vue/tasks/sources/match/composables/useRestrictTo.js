import { ref } from 'vue'
import qs from 'qs'
import { LinkerStorage } from '@/shared/Filter/utils'
import { RouteNames } from '@/routes/routes.js'

export const RESTRICT_TO_PARAM = 'restrict_to'

const PAGINATION_PARAMS = ['per', 'page', 'paginate']

// qs stops at 1000 params (`parameterLimit`) and 20 array items
// (`arrayLimit`) by default; a Source filter sends up to 2500 checked ids.
const QS_OPTIONS = { arrayLimit: 10000, parameterLimit: 10000 }

// The query string of a Source filter link, whole or in part, read as the
// server reads it (Queries::Query::Filter.params_from_link): what follows
// `?`, or the whole text when it has params of its own, `author=Smith`.
// Brackets may be encoded several times over (`%25255B`).
export function queryFromLink(link) {
  const text = (link || '').trim()
  let query = text.includes('?')
    ? text.slice(text.indexOf('?') + 1)
    : text.includes('=')
      ? text
      : ''

  query = query.split('#')[0]

  let previous
  while (previous !== query) {
    previous = query
    query = query.replace(/%25(5B|5D)/gi, '%$1')
  }

  return query
}

// The Source filter params of a link, without paging: the server matches
// against all of the filter's results.
export function paramsFromLink(link) {
  const params = qs.parse(queryFromLink(link), QS_OPTIONS)

  PAGINATION_PARAMS.forEach((param) => delete params[param])

  return params
}

// The Sources a match is restricted to, as a Source filter link: given in
// the `restrict_to` URL param, or sent from the Source filter's radial
// linker. The linker sends its filter params in the URL, which are turned
// into a link here (and the URL into `?restrict_to=<link>`), or, when they
// are too long for a URL, through LinkerStorage; those are never put in the
// URL, see `isStored`.
export function useRestrictTo() {
  // Sent as the match request's `restrict_to`.
  const link = ref('')

  // The link came through LinkerStorage, too long for the URL (e.g.
  // thousands of checked Source ids); not shown in the box or put in the
  // URL.
  const isStored = ref(false)

  const { [RESTRICT_TO_PARAM]: given, ...sent } = qs.parse(
    window.location.search,
    { ignoreQueryPrefix: true, ...QS_OPTIONS }
  )
  const stored = LinkerStorage.getParameters()

  LinkerStorage.removeParameters()

  if (stored && Object.keys(stored).length) {
    link.value = qs.stringify(stored, { arrayFormat: 'brackets' })
    isStored.value = true
    syncUrl()
  } else if (Object.keys(sent).length) {
    link.value = `${RouteNames.FilterSources}?${qs.stringify(sent, {
      arrayFormat: 'brackets'
    })}`
    syncUrl()
  } else if (typeof given === 'string') {
    link.value = given
  }

  // The URL keeps the link, so a bookmark restores it.
  function syncUrl() {
    const path = window.location.pathname
    const url =
      isStored.value || !link.value
        ? path
        : `${path}?${qs.stringify({ [RESTRICT_TO_PARAM]: link.value })}`

    history.replaceState(null, null, url)
  }

  function setLink(value) {
    link.value = (value || '').trim()
    isStored.value = false
    syncUrl()
  }

  return {
    link,
    isStored,
    setLink
  }
}
