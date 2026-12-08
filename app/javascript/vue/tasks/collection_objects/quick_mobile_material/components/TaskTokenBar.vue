<template>
  <NavBar>
    <div class="flex-separate middle gap-medium">
      <div class="task-token-bar-side">
        <b v-if="store.composition">{{ store.composition.name }}</b>
      </div>
      <div class="horizontal-left-content middle gap-small">
        <span>Status:</span>
        <span
          class="feedback feedback-thin"
          :class="statusClass"
        >
          {{ store.status }}
        </span>
        <span v-if="store.status === STATUS.Connected">
          Session ends in {{ formatSeconds(store.secondsLeft) }}
        </span>
      </div>
      <div class="task-token-bar-side horizontal-right-content middle gap-small">
        <VBtn
          color="primary"
          medium
          title="Refresh the status and the table"
          @click="store.refresh()"
        >
          Refresh
        </VBtn>
        <VBtn
          color="destroy"
          medium
          title="End the mobile session"
          :disabled="!store.taskToken"
          @click="store.invalidateTaskToken()"
        >
          Invalidate
        </VBtn>
      </div>
    </div>
  </NavBar>
</template>

<script setup>
import { computed, watch } from 'vue'
import { useInterval } from '@/composables'
import { STATUS } from '../constants'
import { formatSeconds } from '../utils'
import useStore from '../store/store'
import NavBar from '@/components/layout/NavBar.vue'
import VBtn from '@/components/ui/VBtn/index.vue'

const store = useStore()

useInterval(() => store.tick(), 1000)

const statusClass = computed(() => ({
  'feedback-success': store.status === STATUS.Connected,
  'feedback-info': store.status === STATUS.Waiting,
  'feedback-warning': [STATUS.Expired, STATUS.Invalidated].includes(store.status)
}))

// When the QR code runs out check once whether it was scanned (not polling,
// and never issue a new token automatically)
watch(
  () => store.isQrCodeLive,
  (live, wasLive) => {
    if (wasLive && !live) store.loadTaskTokenStatus().catch(() => {})
  }
)
</script>

<style scoped>
/* Equal sides keep the status centered in the bar */
.task-token-bar-side {
  flex: 1 1 0;
}
</style>
