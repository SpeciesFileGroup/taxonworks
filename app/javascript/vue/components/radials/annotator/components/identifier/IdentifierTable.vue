<template>
  <table class="table-striped">
    <thead>
      <tr>
        <th>Identifier</th>
        <th>Type</th>
        <th />
      </tr>
    </thead>
    <VDraggable
      class="table-entrys-list"
      tag="tbody"
      handle=".handle"
      item-key="id"
      v-model="list"
      @end="updatePosition"
    >
      <template #item="{ element }">
        <tr class="cursor-grab">
          <td v-html="element.cached"></td>
          <td v-text="element.type" />
          <td>
            <div class="horizontal-right-content gap-small">
              <VBtn
                color="primary"
                circle
                class="handle"
                title="Press and hold to drag identifier"
              >
                <VIcon
                  title="Press and hold to drag identifier"
                  color="white"
                  name="scrollV"
                  small
                />
              </VBtn>
              <VBtn
                v-if="isEditable(element)"
                circle
                color="primary"
                title="Edit"
                @click="() => emit('edit', { ...element })"
              >
                <VIcon
                  x-small
                  name="pencil"
                />
              </VBtn>
              <VBtn
                circle
                color="destroy"
                @click="() => deleteItem(element)"
              >
                <VIcon
                  x-small
                  name="trash"
                />
              </VBtn>
            </div>
          </td>
        </tr>
      </template>
    </VDraggable>
  </table>
</template>

<script setup>
import { Identifier } from '@/routes/endpoints'
import VBtn from '@/components/ui/VBtn/index.vue'
import VIcon from '@/components/ui/VIcon/index.vue'
import VDraggable from 'vuedraggable'

const props = defineProps({
  editableTypes: {
    type: Array,
    default: () => []
  }
})

const list = defineModel({
  type: Array,
  default: () => []
})

const emit = defineEmits(['edit', 'delete'])

function isEditable(item) {
  return props.editableTypes.includes(item.type)
}

function updatePosition() {
  if (list.value.length > 1) {
    const id = list.value.map((item) => item.id)

    Identifier.reorder({ id }).catch(() => {})
  }
}

function deleteItem(item) {
  if (
    window.confirm(
      `You're trying to delete this record. Are you sure you want to proceed?`
    )
  ) {
    emit('delete', item)
  }
}
</script>
