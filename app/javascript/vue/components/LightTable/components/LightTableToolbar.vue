<template>
  <div class="lt-toolbar">
    <LightTableToolbarGroup>
      <VBtn
        variant="outline"
        color="default"
        title="Select, invert or clear the selection"
        :disabled="!hasItems"
        @click.stop="(e) => selectionMenuRef.openBelow(e.currentTarget)"
      >
        {{
          hasSelection ? `${lightTable.selection.size} selected` : 'Select'
        }}
        <VIcon
          class="margin-xsmall-left"
          name="arrowDown"
          xx-small
        />
      </VBtn>
      <LightTableMenu ref="selectionMenuRef">
        <LightTableMenuItem
          label="Select all"
          :shortcut="selectAllShortcut"
          @click="lightTable.selectOnly(lightTable.items.map((it) => it.id))"
        />
        <LightTableMenuItem
          label="Invert selection"
          :shortcut="invertShortcut"
          @click="lightTable.invertSelection()"
        />
        <LightTableMenuItem
          label="Clear selection"
          shortcut="Esc"
          :disabled="!hasSelection"
          @click="lightTable.clearSelection()"
        />
      </LightTableMenu>
    </LightTableToolbarGroup>

    <template v-if="!readonly">
      <LightTableToolbarGroup>
        <VBtn
          variant="outline"
          color="default"
          title="Change the stacking order of the selection"
          :disabled="!hasSelection"
          @click.stop="(e) => arrangeMenuRef.openBelow(e.currentTarget)"
        >
          Arrange
          <VIcon
            class="margin-xsmall-left"
            name="arrowDown"
            xx-small
          />
        </VBtn>
        <LightTableMenu ref="arrangeMenuRef">
          <LightTableMenuItem
            v-for="item in ARRANGE_ITEMS"
            :key="item.action"
            :label="item.label"
            @click="lightTable[item.action]()"
          />
        </LightTableMenu>
        <VBtn
          variant="outline"
          color="default"
          title="Rotate, scale or reset the selection"
          :disabled="!hasSelection"
          @click.stop="(e) => transformMenuRef.openBelow(e.currentTarget)"
        >
          Transform
          <VIcon
            class="margin-xsmall-left"
            name="arrowDown"
            xx-small
          />
        </VBtn>
        <LightTableMenu ref="transformMenuRef">
          <LightTableMenuItem
            label="Rotate 90° left"
            @click="lightTable.rotateSelected(-90)"
          />
          <LightTableMenuItem
            label="Rotate 90° right"
            @click="lightTable.rotateSelected(90)"
          />
          <LightTableMenuItem
            label="Rotate 180°"
            @click="lightTable.rotateSelected(180)"
          />
          <LightTableMenuItem
            label="Scale 1:1"
            @click="lightTable.setScale(1)"
          />
          <LightTableMenuItem
            label="Reset transform"
            @click="lightTable.resetTransform()"
          />
        </LightTableMenu>
        <label
          class="lt-toolbar__opacity"
          :class="{ 'lt-toolbar__opacity--disabled': !hasSelection }"
          :title="`Opacity ${Math.round(opacity * 100)}%`"
        >
          Opacity
          <input
            type="range"
            min="10"
            max="100"
            step="5"
            :value="Math.round(opacity * 100)"
            :disabled="!hasSelection"
            @input="onOpacityInput"
          />
        </label>
      </LightTableToolbarGroup>

      <LightTableToolbarGroup>
        <VBtn
          variant="outline"
          color="default"
          :title="`Create or change ${regionsLabel}`"
          @click.stop="(e) => regionMenuRef.openBelow(e.currentTarget)"
        >
          {{ labels.region }}
          <VIcon
            class="margin-xsmall-left"
            name="arrowDown"
            xx-small
          />
        </VBtn>
        <LightTableMenu ref="regionMenuRef">
          <LightTableMenuItem
            :label="
              hasSelection
                ? `New ${regionLabel} with selection`
                : `New empty ${regionLabel}`
            "
            @click="
              lightTable.regionFromSelection({ name: `New ${regionLabel}` })
            "
          />
          <LightTableMenuItem
            label="Claim"
            :title="`Move the selected images to the ${regionLabel} they were dropped on`"
            :disabled="!hasSelection"
            @click="lightTable.claimSelected()"
          />
          <LightTableMenuItem
            :label="`Remove from ${regionLabel}`"
            :disabled="!hasGroupedSelection"
            @click="lightTable.unassignSelected()"
          />
          <LightTableSubmenu
            label="Move to"
            :disabled="!hasSelection || !lightTable.regions.length"
          >
            <LightTableMenuItem
              v-for="destination in lightTable.regions"
              :key="destination.id"
              :disabled="
                lightTable.selectedItems.value.every(
                  (it) => it.regionId === destination.id
                )
              "
              @click="
                lightTable.assignToRegion(
                  [...lightTable.selection],
                  destination.id
                )
              "
            >
              <span
                class="lt-toolbar__swatch"
                :style="{
                  backgroundColor: lightTable.regionColor(destination)
                }"
              />
              {{ destination.name || `Unnamed ${regionLabel}` }}
            </LightTableMenuItem>
          </LightTableSubmenu>
        </LightTableMenu>
      </LightTableToolbarGroup>

      <LightTableToolbarGroup>
        <VBtn
          variant="outline"
          color="default"
          :disabled="!hasSelection"
          title="Remove the selected images from the table"
          @click="lightTable.removeItems([...lightTable.selection])"
        >
          Remove from table
        </VBtn>
      </LightTableToolbarGroup>
    </template>

    <LightTableToolbarGroup>
      <VBtn
        variant="outline"
        color="default"
        title="Zoom to fit all content"
        @click="lightTable.fitAll()"
      >
        Fit all
      </VBtn>
      <VBtn
        variant="outline"
        color="default"
        :disabled="!hasSelection"
        title="Zoom to fit the selection"
        @click="lightTable.fitSelection()"
      >
        Fit selection
      </VBtn>
      <VBtn
        variant="outline"
        color="default"
        @click="lightTable.viewport.reset()"
      >
        Reset view
      </VBtn>
      <template v-if="!readonly">
        <VBtn
          variant="outline"
          :color="lightTable.grid.snap ? 'primary' : 'default'"
          :title="`Grid options. Snap to grid is ${lightTable.grid.snap ? 'on' : 'off'}`"
          @click.stop="(e) => gridMenuRef.openBelow(e.currentTarget)"
        >
          Grid
          <VIcon
            class="margin-xsmall-left"
            name="arrowDown"
            xx-small
          />
        </VBtn>
        <LightTableMenu ref="gridMenuRef">
          <div
            class="padding-xsmall"
            @click.stop
          >
            <label
              class="horizontal-left-content middle gap-xsmall padding-xsmall text-xs"
              :title="`Snap moved images and ${regionsLabel} to the grid (${snapShortcut}). Hold Alt while dragging to move freely`"
            >
              <input
                type="checkbox"
                :checked="lightTable.grid.snap"
                @change="(e) => lightTable.setGrid({ snap: e.target.checked })"
              />
              Snap to grid
            </label>
            <label
              class="horizontal-left-content middle gap-xsmall padding-xsmall text-xs"
              title="Show the grid on the table. Snap to grid keeps working while the grid is hidden"
            >
              <input
                type="checkbox"
                :checked="lightTable.grid.visible"
                @change="
                  (e) => lightTable.setGrid({ visible: e.target.checked })
                "
              />
              Show grid
            </label>
            <label
              class="horizontal-left-content middle gap-xsmall padding-xsmall text-xs"
              title="Grid size in pixels at 100% zoom"
            >
              Grid size (px)
              <input
                type="number"
                class="lt-toolbar__grid-size"
                :min="MIN_GRID_SIZE"
                :max="MAX_GRID_SIZE"
                step="5"
                :value="lightTable.grid.size"
                @change="onGridSizeChange"
              />
            </label>
          </div>
        </LightTableMenu>
      </template>
    </LightTableToolbarGroup>

    <slot name="append" />
  </div>
</template>

<script setup>
import { inject, computed, ref } from 'vue'
import { capitalize, getPlatformKey } from '@/helpers'
import VBtn from '@/components/ui/VBtn/index.vue'
import VIcon from '@/components/ui/VIcon/index.vue'
import LightTableMenu from './LightTableMenu.vue'
import LightTableMenuItem from './LightTableMenuItem.vue'
import LightTableSubmenu from './LightTableSubmenu.vue'
import LightTableToolbarGroup from './LightTableToolbarGroup.vue'
import { MAX_GRID_SIZE, MIN_GRID_SIZE } from '../utils/geometry.js'

const ARRANGE_ITEMS = [
  { label: 'Bring to front', action: 'bringToFront' },
  { label: 'Bring forward', action: 'bringForward' },
  { label: 'Send backward', action: 'sendBackward' },
  { label: 'Send to back', action: 'sendToBack' }
]

defineProps({
  readonly: {
    type: Boolean,
    default: false
  }
})

const lightTable = inject('lightTable')
const labels = inject('ltLabels')
const selectionMenuRef = ref(null)
const arrangeMenuRef = ref(null)
const transformMenuRef = ref(null)
const regionMenuRef = ref(null)
const gridMenuRef = ref(null)

const regionLabel = computed(() => labels.value.region.toLowerCase())
const regionsLabel = computed(() => labels.value.regions.toLowerCase())
const hasSelection = computed(() => lightTable.selection.size > 0)
const hasGroupedSelection = computed(() =>
  lightTable.selectedItems.value.some((it) => it.regionId)
)
const hasItems = computed(() => lightTable.items.length > 0)
const platformKey = capitalize(getPlatformKey())
const selectAllShortcut = `${platformKey}+A`
const invertShortcut = `${platformKey}+I`
const snapShortcut = `${platformKey}+Shift+G`

const opacity = computed(() => lightTable.selectedItems.value[0]?.opacity ?? 1)

function onGridSizeChange(event) {
  lightTable.setGrid({ size: event.target.value })
  event.target.value = lightTable.grid.size
}

function onOpacityInput(event) {
  lightTable.setOpacity(Number(event.target.value) / 100)
}
</script>

<style scoped>
.lt-toolbar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: var(--spacing-xs) var(--spacing-sm);
  padding: var(--spacing-xs) var(--spacing-sm);
  font-size: var(--font-size-xs);
  border-bottom: 1px solid var(--border-color);
}

.lt-toolbar__opacity {
  display: inline-flex;
  align-items: center;
  gap: var(--spacing-xxs);
  color: var(--text-color);
}

.lt-toolbar__opacity input[type='range'] {
  width: 90px;
  cursor: pointer;
}

.lt-toolbar__grid-size {
  width: 70px;
}

.lt-toolbar__swatch {
  display: inline-block;
  width: 10px;
  height: 10px;
  margin-right: var(--spacing-xxs);
  border-radius: 2px;
}

.lt-toolbar__opacity--disabled {
  color: var(--text-muted-color);
  cursor: not-allowed;
}
</style>
