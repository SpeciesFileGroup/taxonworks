<template>
  <LightTableSubmenu
    label="Scalebars"
    :disabled="disabled"
  >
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
  </LightTableSubmenu>
</template>

<script setup>
import { LightTableSubmenu } from '@/components/LightTable'
import { SCALEBAR_OPTIONS } from '../constants'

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

function setOption(key, value) {
  options.value = { ...options.value, [key]: value }
}
</script>
