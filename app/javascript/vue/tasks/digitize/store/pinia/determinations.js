import { defineStore } from 'pinia'
import { TaxonDetermination } from '@/routes/endpoints'
import { addToArray, removeFromArray, randomUUID } from '@/helpers'

export const useTaxonDeterminationStore = defineStore('taxonDeterminations', {
  state: () => ({
    determinations: []
  }),

  getters: {
    hasUnsaved(state) {
      return state.determinations.some((c) => c.isUnsaved)
    }
  },

  actions: {
    load({ objectId, objectType }) {
      return TaxonDetermination.where({
        taxon_determination_object_id: [objectId],
        taxon_determination_object_type: [objectType]
      }).then(({ body }) => {
        this.determinations = body.map((item) => ({
          ...item,
          uuid: randomUUID(),
          isUnsaved: false
        }))
      })
    },

    add(determination) {
      addToArray(
        this.determinations,
        { ...determination, isUnsaved: true },
        {
          property: 'uuid',
          prepend: true
        }
      )
    },

    remove(determination) {
      if (determination.id) {
        TaxonDetermination.destroy(determination.id)
          .then(() => {
            removeFromArray(this.determinations, determination, { property: 'uuid' })
            TW.workbench.alert.create(
              'Taxon determination was successfully destroyed.',
              'notice'
            )
          })
          .catch(() => {})
      } else {
        removeFromArray(this.determinations, determination, { property: 'uuid' })
      }
    },

    async save({ objectId, objectType }) {
      const determinations = this.determinations.filter((d) => d.isUnsaved)

      const requests = determinations.map((determination) => {
        const { position, ...determinationAttributes } = determination
        const payload = {
          taxon_determination: {
            ...determinationAttributes,
            taxon_determination_object_id: objectId,
            taxon_determination_object_type: objectType
          }
        }

        const request = determination.id
          ? TaxonDetermination.update(determination.id, payload)
          : TaxonDetermination.create(payload)

        request.then(({ body }) => {
          body.uuid = determination.uuid
          addToArray(this.determinations, body, { property: 'uuid' })
        })

        return request
      })

      const responses = await Promise.all(requests)

      if (requests.length && this.determinations.length > 1) {
        await this.reorder()
      }

      return responses
    },

    async reorder() {
      const id = this.determinations.map((item) => item.id).filter(Boolean)

      await TaxonDetermination.reorder({ id })

      this.determinations.forEach((item, index) => {
        item.position = index + 1
      })
    },

    reset({ keepRecords }) {
      if (keepRecords) {
        this.determinations.forEach((item) => {
          Object.assign(item, {
            id: null,
            global_id: null,
            isUnsaved: true,
            roles_attributes:
              item.determiner_roles?.map((item) => ({
                type: item.type,
                person_id: item.person.id
              })) || []
          })
        })
      } else {
        this.$reset()
      }
    }
  }
})
