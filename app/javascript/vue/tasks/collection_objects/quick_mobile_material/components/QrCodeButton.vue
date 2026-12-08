<template>
  <VBtn
    color="primary"
    medium
    :disabled="!store.isReady"
    :title="
      store.isReady
        ? 'Show the QR code to scan with the mobile app'
        : 'Name this work, select a repository and a namespace first'
    "
    @click="open"
  >
    Generate mobile QR code
  </VBtn>
  <VModal
    v-if="isModalVisible"
    :container-style="{ width: 'auto', maxWidth: '95vw' }"
    @close="isModalVisible = false"
  >
    <template #header>
      <h3>Scan with the mobile app</h3>
    </template>
    <template #body>
      <div class="flex-col middle gap-medium">
        <QrCode
          v-if="store.isQrCodeLive"
          :svg="store.qrCode.svg"
          size="min(75vh, 90vw)"
          label="Scan with the mobile app"
        />
        <template v-else>
          <span v-if="store.status === STATUS.Connected">
            A mobile app is connected, the session ends in
            {{ formatSeconds(store.secondsLeft) }}.
          </span>
          <span v-else>The QR code is no longer valid.</span>
          <VBtn
            color="primary"
            medium
            @click="newQrCode"
          >
            Show a new QR code
          </VBtn>
        </template>
        <span v-if="store.isQrCodeLive">
          Expires in {{ formatSeconds(store.secondsLeft) }}
        </span>
      </div>
    </template>
  </VModal>
</template>

<script setup>
import { ref } from 'vue'
import { STATUS } from '../constants'
import { formatSeconds } from '../utils'
import useStore from '../store/store'
import QrCode from '@/components/ui/QrCode/QrCode.vue'
import VBtn from '@/components/ui/VBtn/index.vue'
import VModal from '@/components/ui/Modal.vue'

const store = useStore()

const isModalVisible = ref(false)

// Shows the live QR code, or issues one when there is no token at all.
// An active session is never ended without confirmation.
async function open() {
  if (!store.isQrCodeLive && store.status !== STATUS.Connected) {
    await store.issueTaskToken()
  }

  isModalVisible.value = true
}

function newQrCode() {
  if (
    store.status === STATUS.Connected &&
    !window.confirm(
      'A mobile app is connected. A new QR code ends its session. Continue?'
    )
  ) {
    return
  }

  store.issueTaskToken()
}
</script>
