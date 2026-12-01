<template>
  <div class="field label-above">
    <label :for="inputId">
      <span :data-help="HELP">Only match against Sources from the Source filter</span>
    </label>
    <div class="horizontal-left-content gap-small middle">
      <input
        :id="inputId"
        class="full_width"
        type="text"
        :value="isStored ? '' : link"
        :placeholder="placeholder"
        @change="emit('update:link', $event.target.value)"
      />
      <VBtn
        v-if="link"
        color="primary"
        title="Match against all Sources"
        @click="emit('update:link', '')"
      >
        Clear
      </VBtn>
    </div>

    <div
      v-if="!link"
      class="subtle margin-small-top"
    >
      Paste one, or send Sources here with the Source filter's radial
      linker.
    </div>
    <div
      v-else-if="!hasParams"
      class="feedback feedback-warning feedback-thin margin-small-top"
    >
      This link has no Source filter parameters.
    </div>
    <div
      v-else-if="link"
      class="subtle margin-small-top"
    >
      <span v-if="isCounting">Counting Sources...</span>
      <span v-else-if="count !== null">
        Matching against {{ count.toLocaleString() }}
        {{ pluralize(count, 'Source') }}
      </span>
      <template v-if="!isStored">
        &middot;
        <a
          :href="filterUrl"
          target="_blank"
        >
          Open in the Source filter
        </a>
      </template>
    </div>
  </div>
</template>

<script setup>
import { computed, ref, useId, watch } from 'vue'
import { Source } from '@/routes/endpoints'
import { RouteNames } from '@/routes/routes.js'
import { getPagination } from '@/helpers'
import { pluralize } from '@/helpers/strings.js'
import VBtn from '@/components/ui/VBtn/index.vue'
import { paramsFromLink, queryFromLink } from '../composables/useRestrictTo.js'

const inputId = useId()

// Sources the link's filter returns; null until counted, or when counting
// failed
const count = ref(null)
const isCounting = ref(false)

const HELP =
  "Only these Sources are considered as matches for the citations: all the results of a Source filter, whatever page the link was copied from. Paste the filter's link from the browser's address bar (all or just the part after ?), or send results here with the Source filter's radial linker."

const props = defineProps({
  // A Source filter link, see useRestrictTo
  link: {
    type: String,
    default: ''
  },

  // The link was sent too long for a URL; it's not shown
  isStored: {
    type: Boolean,
    default: false
  }
})

const emit = defineEmits(['update:link'])

const params = computed(() => paramsFromLink(props.link))

const hasParams = computed(() => Object.keys(params.value).length > 0)

const filterUrl = computed(
  () => `${RouteNames.FilterSources}?${queryFromLink(props.link)}`
)

const placeholder = computed(() =>
  props.isStored
    ? `<${count.value?.toLocaleString() ?? 'Many'} Sources sent from the Source filter>`
    : 'Optional: a Source filter link'
)

let latestRequest = 0

watch(
  params,
  async (value) => {
    const request = ++latestRequest
    count.value = null
    isCounting.value = hasParams.value
    if (!hasParams.value) return

    const total = await Source.filter({ ...value, per: 1 })
      .then((response) => getPagination(response).total)
      .catch(() => null)

    if (request === latestRequest) {
      count.value = total
      isCounting.value = false
    }
  },
  { immediate: true }
)
</script>
