import {
  ATTR_CURRENT_USER_ID,
  ATTR_CURRENT_USER_IS_ADMINISTRATOR,
  ATTR_CURRENT_USER_PERSON_ID
} from '@/constants/index.js'

export function getCurrentUserId() {
  return document
    .querySelector(`[${ATTR_CURRENT_USER_ID}]`)
    .getAttribute(ATTR_CURRENT_USER_ID)
}

// @return [Number, undefined] the Person the current user is linked to, if any
export function getCurrentUserPersonId() {
  const id = document
    .querySelector(`[${ATTR_CURRENT_USER_PERSON_ID}]`)
    ?.getAttribute(ATTR_CURRENT_USER_PERSON_ID)

  return id ? Number(id) : undefined
}

export function isCurrentUserAdministrator() {
  const el = document.querySelector(`[${ATTR_CURRENT_USER_IS_ADMINISTRATOR}]`)

  return el?.getAttribute(ATTR_CURRENT_USER_IS_ADMINISTRATOR) === 'true'
}

export function getCSRFToken() {
  return document
    .querySelector('meta[name="csrf-token"]')
    .getAttribute('content')
}
