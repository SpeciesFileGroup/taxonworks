<template>
  <VBtn
    variant="outline"
    color="default"
    title="Choose which scalebars to show"
    :disabled="disabled"
    @click.stop="(e) => menuRef.openBelow(e.currentTarget)"
  >
    Scalebars
    <VIcon
      class="margin-xsmall-left"
      name="arrowDown"
      xx-small
    />
  </VBtn>
  <LightTableMenu ref="menuRef">
    <div
      class="padding-xsmall"
      @click.stop
    >
      <label
        v-for="option in SCALEBAR_OPTIONS"
        :key="option.key"
        class="horizontal-left-content middle gap-xsmall padding-xsmall text-xs"
        :title="option.title"
      >
        <input
          type="checkbox"
          :checked="options[option.key]"
          @change="(e) => setOption(option.key, e.target.checked)"
        />
        {{ option.label }}
      </label>
    </div>
  </LightTableMenu>
</template>

<script setup>
import { ref } from 'vue'
import { LightTableMenu } from '@/components/LightTable'
import { SCALEBAR_OPTIONS } from '../constants'
import VBtn from '@/components/ui/VBtn/index.vue'
import VIcon from '@/components/ui/VIcon/index.vue'

defineProps({
  disabled: {
    type: Boolean,
    default: false
  }
})

const options = defineModel({
  type: Object,
  required: true
})

const menuRef = ref(null)

function setOption(key, value) {
  options.value = { ...options.value, [key]: value }
}
</script>
