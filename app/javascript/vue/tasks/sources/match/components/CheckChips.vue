<template>
  <div class="check-chips">
    <template
      v-for="field in COMPARED_FIELDS"
      :key="field.key"
    >
      <VBadge
        v-if="evaluation.checks[field.key] !== CHECK.NONE"
        class="check-chip"
        :color="CHECK_BADGE_COLORS[evaluation.checks[field.key]]"
        :title="`${field.label}: ${evaluation.details[field.key]}`"
      >
        {{ field.label }}
      </VBadge>
    </template>
  </div>
</template>

<script setup>
import VBadge from '@/components/ui/VBadge/VBadge.vue'
import { CHECK, CHECK_BADGE_COLORS, COMPARED_FIELDS } from '../constants.js'

defineProps({
  // a candidate's evaluateCandidate() result: { checks, details }
  evaluation: {
    type: Object,
    required: true
  }
})
</script>

<style scoped>
.check-chips {
  display: flex;
  flex-wrap: wrap;
  gap: 2px;
}

.check-chip {
  cursor: help;
}
</style>
