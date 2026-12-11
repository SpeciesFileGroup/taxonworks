<template>
  <Teleport
    v-for="element in loadingElements"
    :key="elements.indexOf(element)"
    :to="element"
  >
    <VSpinner
      :show-legend="false"
      :legend-style="{ display: 'none' }"
      :resize="false"
      :logo-size="{ width: '14px', height: '14px' }"
    />
  </Teleport>
  <VModal
    v-if="isModalVisible"
    @close="() => (isModalVisible = false)"
  >
    <template #header>
      <h3>Validations</h3>
    </template>
    <template #body>
      <ul class="no_bullets soft_validation list">
        <li
          v-for="(message, index) in currentMessages"
          :key="index"
        >
          <span v-html="message" />
        </li>
      </ul>
    </template>
  </VModal>
</template>

<script setup>
import { ref, onBeforeUnmount, onMounted } from 'vue'
import { SoftValidation } from '@/routes/endpoints'
import VModal from '@/components/ui/Modal.vue'
import VSpinner from '@/components/ui/VSpinner.vue'

defineOptions({
  name: 'ValidationModal'
})

const isModalVisible = ref(false)
const currentMessages = ref([])
const loadingElements = ref([])
const requests = new Map()
const messagesByElement = new WeakMap()
let elements = []
let observer

onMounted(() => {
  elements = [
    ...document.querySelectorAll('.taxonomic_history .soft_validation_anchor')
  ]

  observer = new IntersectionObserver(handleIntersection)

  elements.forEach((el) => {
    el.addEventListener('click', handleClick)
    observer.observe(el)
  })
})

onBeforeUnmount(() => {
  observer?.disconnect()
  elements.forEach((el) => el.removeEventListener('click', handleClick))
})

function handleIntersection(entries) {
  entries.forEach((entry) => {
    if (entry.isIntersecting) {
      observer.unobserve(entry.target)
      loadValidations(entry.target)
    }
  })
}

function getValidations(globalId) {
  if (!requests.has(globalId)) {
    requests.set(
      globalId,
      SoftValidation.find(globalId).then(({ body }) =>
        body.soft_validations.map((validation) => validation.message)
      )
    )
  }

  return requests.get(globalId)
}

function loadValidations(el) {
  el.classList.add('d-inline-block')
  loadingElements.value.push(el)

  getValidations(el.getAttribute('data-global-id'))
    .then((messages) => {
      if (messages.length) {
        messagesByElement.set(el, messages)
      } else {
        el.remove()
      }
    })
    .catch(() => {})
    .finally(() => {
      el.classList.remove('d-inline-block')
      loadingElements.value = loadingElements.value.filter(
        (item) => item !== el
      )
    })
}

function handleClick(e) {
  const messages = messagesByElement.get(e.currentTarget)

  if (messages) {
    currentMessages.value = messages
    isModalVisible.value = true
  }
}
</script>
