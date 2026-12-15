import { People } from '@/routes/endpoints'
import { MutationNames } from '../mutations/mutations'

// Select the first of `personIds` (the person to keep) and queue the rest
// to be merged into it.
export default ({ commit, state }, personIds) => {
  state.requestState.isLoading = true

  People.where({ person_id: personIds, extend: ['roles', 'role_counts'] })
    .then(({ body }) => {
      // Results are ordered by name, restore the requested order
      const people = personIds
        .map((id) => body.find((person) => person.id === id))
        .filter(Boolean)

      const [selected, ...toMerge] = people

      if (!selected) return

      commit(MutationNames.SetSelectedPerson, selected)
      commit(MutationNames.AddPersonToFoundList, selected)
      commit(MutationNames.SetMatchPeople, toMerge)
      commit(MutationNames.SetMergePeople, [...toMerge])
    })
    .catch(() => {})
    .finally(() => {
      state.requestState.isLoading = false
    })
}
