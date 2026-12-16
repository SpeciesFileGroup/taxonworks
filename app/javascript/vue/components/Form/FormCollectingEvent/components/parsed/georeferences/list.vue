<template>
  <div class="vue-table-container">
    <table class="vue-table table-striped">
      <thead>
        <tr>
          <th class="word-keep-all line-nowrap">Georeference ID</th>
          <th class="word-keep-all">Shape</th>
          <th class="word-keep-all">Coordinates</th>
          <th class="word-keep-all">Has error polygon</th>
          <th class="word-keep-all line-nowrap">Error radius</th>
          <th class="word-keep-all">Inferred error radius</th>
          <th class="word-keep-all">Type</th>
          <th class="word-keep-all">Date</th>
          <th class="word-keep-all">Georeferencers</th>
          <th />
        </tr>
      </thead>
      <tbody>
        <tr
          v-for="item in list"
          :key="item.uuid"
          class="list-complete-item"
        >
          <td>{{ item.id }}</td>
          <td class="word-keep-all">
            <span v-if="isTmpWkt(item) || isTempGeolocate(item)">
              Available after save
            </span>
            <span v-else>
              {{ getGeoJsonType(item) }}
            </span>
          </td>
          <td>{{ getCoordinatesByType(item) }}</td>
          <td>{{ item.has_error_polygon ? 'Yes' : 'No' }}</td>
          <td class="line-nowrap">
            <EditInPlace
              v-model="item.error_radius"
              @end="emit('update', item)"
            />
          </td>
          <td>{{ item.inferred_error_radius }}</td>
          <td class="word-keep-all">{{ item.type }}</td>
          <td>
            <div class="horizontal-left-content">
              <VDate
                v-model:day="item.day_georeferenced"
                v-model:month="item.month_georeferenced"
                v-model:year="item.year_georeferenced"
                placeholder
                @change="emit('dateChanged', item)"
              />
            </div>
          </td>
          <td>
            <span v-if="item.id">{{ georeferencerNames(item) }}</span>
            <GeoreferencersButton
              v-else
              v-model="item.roles_attributes"
            />
          </td>
          <td>
            <div class="vue-table-options gap-small">
              <RadialAnnotator
                v-if="item.global_id"
                :global-id="item.global_id"
              />
              <RadialObject
                v-if="item.global_id"
                :global-id="item.global_id"
                @create="georeferencersChanged(item, $event)"
                @delete="georeferencersChanged(item, $event)"
              />
              <VBtn
                :color="item.id ? 'destroy' : 'primary'"
                circle
                @click="deleteItem(item)"
              >
                <VIcon
                  name="trash"
                  x-small
                />
              </VBtn>
            </div>
          </td>
        </tr>
      </tbody>
    </table>
  </div>
</template>

<script setup>
import RadialAnnotator from '@/components/radials/annotator/annotator.vue'
import RadialObject from '@/components/radials/object/radial.vue'
import GeoreferencersButton from './GeoreferencersButton.vue'
import EditInPlace from '@/components/editInPlace'
import VDate from '@/components/ui/Date/DateFields.vue'
import VBtn from '@/components/ui/VBtn/index.vue'
import VIcon from '@/components/ui/VIcon/index.vue'
import { formatGeoJsonGeometryForDisplay } from '@/helpers/geojson'
import { GEOREFERENCE_GEOLOCATE, GEOREFERENCE_WKT } from '@/constants/index.js'

const GEOREFERENCER_ROLES_SLICE = 'georeferencer_roles'

const props = defineProps({
  list: {
    type: Array,
    default: () => []
  }
})

const emit = defineEmits([
  'delete',
  'update',
  'dateChanged',
  'georeferencersChanged'
])

function deleteItem(item) {
  if (item.id) {
    if (
      window.confirm(
        "You're trying to delete this record. Are you sure you want to proceed?"
      )
    ) {
      emit('delete', item)
    }
  } else {
    emit('delete', item)
  }
}
function georeferencerNames(item) {
  return (item.georeferencer_roles || [])
    .map((role) => role.person.cached)
    .join('; ')
}

function georeferencersChanged(item, { slice }) {
  if (slice === GEOREFERENCER_ROLES_SLICE) {
    emit('georeferencersChanged', item)
  }
}

function geojsonObject(object) {
  return object.geo_json
    ? object.geo_json
    : JSON.parse(object.geographic_item_attributes.shape)
}

function getGeoJsonType(object) {
  return geojsonObject(object).geometry.type
}

function getCoordinatesByType(object) {
  if (isTmpWkt(object)) {
    return object.wkt
  }

  if (isTempGeolocate(object)) {
    return object.iframe_response
  }

  const geometry = geojsonObject(object).geometry

  return geometry
    ? formatGeoJsonGeometryForDisplay(geometry)
    : 'Available after save'
}

function isTmpWkt(object) {
  return object.type === GEOREFERENCE_WKT && !object.id
}

function isTempGeolocate(object) {
  return object.type === GEOREFERENCE_GEOLOCATE && !object.id
}

</script>
