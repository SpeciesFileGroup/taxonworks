import { defaultOptions } from '../constants.js'

// The user's preference (useUserPreferences) the last options used are
// remembered under.
export const OPTIONS_PREFERENCE_KEY = 'tasks::sources::match::options'

// Saved options over the defaults: an option added since keeps its default,
// one dropped since, or of another type, is ignored.
export function withDefaults(saved) {
  const defaults = defaultOptions()
  if (!saved || typeof saved !== 'object') return defaults

  return Object.fromEntries(
    Object.entries(defaults).map(([key, value]) => [
      key,
      typeof saved[key] === typeof value ? saved[key] : value
    ])
  )
}

export function sameOptions(a, b) {
  return Object.keys(defaultOptions()).every((key) => a[key] === b[key])
}
