import { defineStore } from 'pinia'
import { TaxonDetermination } from '@/routes/endpoints'
import { addToArray, removeFromArray, randomUUID } from '@/helpers'

function isSameDetermination(a, b) {
  return ['otu_id', 'year_made', 'month_made', 'day_made'].every(
    (attribute) =>
      (Number(a[attribute]) || null) === (Number(b[attribute]) || null)
  )
}

export default defineStore('taxonDeterminations', {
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
            TW.workbench.alert.create(
              'Taxon determination was successfully destroyed.',
              'notice'
            )
          })
          .catch(() => {})
      }

      removeFromArray(this.determinations, determination, { property: 'uuid' })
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
        const id = this.determinations.map((item) => item.id).filter(Boolean)

        await TaxonDetermination.reorder({ id })

        this.determinations.forEach((item, index) => {
          item.position = index + 1
        })
      }

      return responses
    },

    async loadInListOrder({ objectId, objectType }) {
      const listOrder = [...this.determinations]
      const listIds = listOrder.map((item) => item.id).filter(Boolean)

      await this.load({ objectId, objectType })

      const loaded = [...this.determinations]
      const usedIds = new Set()
      const sortedDeterminations = []

      listOrder.forEach((item) => {
        const match = item.id
          ? loaded.find((d) => d.id === item.id)
          : loaded.find(
              (d) =>
                !usedIds.has(d.id) &&
                !listIds.includes(d.id) &&
                isSameDetermination(d, item)
            )

        if (match && !usedIds.has(match.id)) {
          usedIds.add(match.id)
          sortedDeterminations.push(match)
        }
      })

      sortedDeterminations.push(...loaded.filter((d) => !usedIds.has(d.id)))

      const isSameOrder = sortedDeterminations.every(
        (item, index) => item.id === loaded[index].id
      )

      if (!isSameOrder) {
        await TaxonDetermination.reorder({
          id: sortedDeterminations.map((item) => item.id)
        })
      }

      sortedDeterminations.forEach((item, index) => {
        item.position = index + 1
      })

      this.determinations = sortedDeterminations
    },

    reset({ keepRecords }) {
      if (keepRecords) {
        this.determinations.forEach((item) => {
          Object.assign(item, {
            id: null,
            isUnsaved: true
          })
        })
      } else {
        this.$reset()
      }
    }
  }
})
