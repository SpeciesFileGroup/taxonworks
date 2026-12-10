<template>
  <div
    id="browse-otu"
    :style="
      anchorScrollOffset
        ? { '--browse-otu-anchor-offset': `${anchorScrollOffset}px` }
        : undefined
    "
  >
    <VSpinner
      v-if="settingStore.isLoading"
      legend="Loading..."
      full-screen
      :logo-size="{ width: '100px', height: '100px' }"
    />
    <ModalSelectOtu
      :otus="otuStore.otus"
      @selected="loadOtu"
      @close="otuStore.otus = []"
    />
    <div class="flex-separate middle">
      <div class="horizontal-left-content">
        <ul
          v-if="navigate && false"
          class="no_bullets"
        >
          <li v-for="item in navigate.previous">
            <a
              :href="`${RouteNames.BrowseOtu}?otu_id=${item.id}`"
              v-html="item.object_tag"
            />
          </li>
        </ul>
      </div>
    </div>
    <template v-if="otuStore.otu">
      <HeaderBar
        ref="headerBar"
        class="separate-bottom"
        :menu="menu"
        :otu="otuStore.otu"
        :preferences="preferences"
        :storage-key="KEY_STORAGE"
      />
      <div class="separate-top separate-bottom"></div>

      <div
        class="mx-auto flex-col gap-medium"
        :class="containerClass"
      >
        <div
          v-for="(row, rowIndex) in rows"
          :key="rowIndex"
          class="browse-otu-row gap-medium"
          :class="{
            'browse-otu-row--split': visibleColumnCount(row) > 1,
            'browse-otu-row--hidden': !visibleColumnCount(row)
          }"
        >
          <div
            v-for="(column, columnIndex) in row.columns"
            :key="columnIndex"
            class="browse-otu-row__column flex-col gap-medium"
            :class="{
              'browse-otu-row__column--hidden': !isColumnVisible(column)
            }"
          >
            <component
              v-for="element in column"
              :key="element"
              class="full_width"
              :title="PANEL_COMPONENTS[element].title"
              :status="PANEL_COMPONENTS[element].status"
              v-bind="PANEL_COMPONENTS[element]?.bind"
              :otu="otuStore.otu"
              :otus="otuStore.selectedOtus"
              :taxon-name="otuStore.taxonName"
              :is="PANEL_COMPONENTS[element].component"
            />
          </div>
        </div>
      </div>
    </template>
    <div
      v-else
      class="container-2xl mx-auto"
    >
      <SearchOtu
        class="margin-medium-top"
        @select="loadOtu"
      />
    </div>
  </div>
</template>

<script setup>
import { computed, ref, watch, onBeforeMount, onBeforeUnmount } from 'vue'
import { RouteNames } from '@/routes/routes'
import { useUserPreferences, usePopstateListener } from '@/composables'
import { useOtuStore } from './store'
import { PANEL_COMPONENTS, migrateTaskPreferences } from './constants'
import { resolveLayoutRows, flattenRows } from './utils/resolveLayoutRows.js'
import { useSettingsStore } from './store'
import HeaderBar from './components/HeaderBar/HeaderBar.vue'
import VSpinner from '@/components/ui/VSpinner.vue'
import SearchOtu from './components/Navbar/NavbarSearchOtu.vue'
import ModalSelectOtu from './components/ModalSelectOtu.vue'
import ShowForThisGroup from '@/tasks/nomenclature/new_taxon_name/helpers/showForThisGroup.js'
import setParam from '@/helpers/setParam'

defineOptions({
  name: 'BrowseOtu'
})

const KEY_STORAGE = 'task::BrowseOtus'

const { preferences, loadPreferences, setPreference } = useUserPreferences()
const otuStore = useOtuStore()
const settingStore = useSettingsStore()

loadPreferences().then(() => {
  const stored = preferences.value?.layout?.[KEY_STORAGE]
  const migrated = migrateTaskPreferences(stored)

  if (migrated !== stored) {
    setPreference(KEY_STORAGE, migrated)
  }
})

const taskPreferences = computed(
  () => preferences.value?.layout?.[KEY_STORAGE] || {}
)

const containerClass = computed(() =>
  taskPreferences.value.fullWidth ? 'container-full' : 'container-2xl'
)

const rows = computed(() =>
  resolveLayoutRows(taskPreferences.value)
    .map((row) => ({
      columns: row.columns
        .map((column) =>
          column.filter((key) => showForRanks(PANEL_COMPONENTS[key]))
        )
        .filter((column) => column.length)
    }))
    .filter((row) => row.columns.length)
)

const menu = computed(() =>
  flattenRows(rows.value)
    .map((name) => PANEL_COMPONENTS[name].title)
    .filter((title) => !settingStore.isPanelHidden(title))
)

watch(
  () => taskPreferences.value.hideEmptyPanels,
  (value) => {
    settingStore.hideEmptyPanels = !!value
  },
  { immediate: true }
)

function isColumnVisible(column) {
  return column.some(
    (key) => !settingStore.isPanelHidden(PANEL_COMPONENTS[key].title)
  )
}

function visibleColumnCount(row) {
  return row.columns.filter(isColumnVisible).length
}

const navigate = ref()
const headerBar = ref(null)
const anchorScrollOffset = ref(0)

let headerBarResizeObserver

function measureAnchorScrollOffset() {
  const headerBarElement = headerBar.value?.$el
  const pageHeader = document.querySelector('#header-wrapper')
  const isPageHeaderFixed =
    pageHeader && getComputedStyle(pageHeader).position === 'fixed'

  anchorScrollOffset.value =
    (headerBarElement?.clientHeight || 0) +
    (isPageHeaderFixed ? pageHeader.offsetHeight : 0)
}

watch(headerBar, (component) => {
  headerBarResizeObserver?.disconnect()

  if (!component) return

  const pageHeader = document.querySelector('#header-wrapper')

  headerBarResizeObserver = new ResizeObserver(measureAnchorScrollOffset)
  headerBarResizeObserver.observe(component.$el)

  if (pageHeader) {
    headerBarResizeObserver.observe(pageHeader)
  }
})

function syncUrlWithOtu(otuId) {
  const params = new URLSearchParams(window.location.search)
  const isResolvingEntryUrl = !!(
    params.get('taxon_name_id') || params.get('collection_object_id')
  )

  setParam(
    RouteNames.BrowseOtu,
    {
      otu_id: otuId,
      taxon_name_id: undefined,
      collection_object_id: undefined
    },
    undefined,
    false,
    isResolvingEntryUrl
  )
}

watch(
  () => otuStore.otu?.id,
  (otuId) => {
    if (otuId) syncUrlWithOtu(otuId)
  }
)

onBeforeMount(() => {
  otuStore.initFromUrl()
})

usePopstateListener(otuStore.initFromUrl)

onBeforeUnmount(() => {
  headerBarResizeObserver?.disconnect()
})

function loadOtu({ id }) {
  otuStore.$reset()
  otuStore.handleOtu(id)
}

function showForRanks(section) {
  const rankGroup = section.rankGroup

  if (section.taxonName && !otuStore.taxonName) return false

  return rankGroup
    ? otuStore.taxonName
      ? ShowForThisGroup(rankGroup, otuStore.taxonName)
      : section.otu
    : true
}
</script>

<style lang="scss">
#browse-otu {
  .anchor {
    scroll-margin-top: calc(
      var(--browse-otu-anchor-offset, 9rem) + var(--spacing-md)
    );
  }
  .browse-otu-row {
    display: grid;
    grid-template-columns: minmax(0, 1fr);
  }
  // `min-width: 0` keeps wide panel tables from blowing the grid track out
  .browse-otu-row__column {
    min-width: 0;
  }
  .browse-otu-row--hidden,
  .browse-otu-row__column--hidden {
    display: none;
  }
  @media all and (min-width: 1200px) {
    .browse-otu-row--split {
      grid-template-columns: minmax(0, 2fr) minmax(500px, 1fr);
    }
    // The shorter column's last panel absorbs the leftover height, so a split
    // row ends flush instead of ragged. `.panel` is already a flex column, so
    // the body takes the space rather than leaving it below the content.
    .browse-otu-row--split .browse-otu-row__column > :last-child {
      flex-grow: 1;

      > .body {
        flex-grow: 1;
      }
    }
  }
  .autocomplete-search-bar {
    input {
      width: 400px;
    }
  }
  .container {
    margin: 0 auto;
    width: 1240px;
    min-width: auto;
  }
  .section-title {
    text-transform: uppercase;
    font-size: 14px;
  }
  .expand-box {
    width: 24px;
    height: 24px;
    padding: 0px;
    background-size: 10px;
    background-position: center;
  }

  .mark-box {
    width: 10px;
    height: 10px;
    padding: 0px;
  }
}
</style>
