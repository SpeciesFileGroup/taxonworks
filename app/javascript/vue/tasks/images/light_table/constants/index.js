export const DRAG_TYPE = 'application/x-tw-light-table-item'

export const LABELS = { region: 'Group', regions: 'Groups' }

export const SCALEBAR_OPTIONS = [
  {
    key: 'item',
    label: 'Image scalebars',
    title: 'Show a scalebar on each image that has a scale'
  },
  {
    key: 'table',
    label: 'Table scalebar',
    title:
      'Show one scalebar for the table, or for the selection when only the selected images share a scale'
  },
  {
    key: 'rank',
    label: 'Highest / lowest px/cm',
    title: 'Tag the images with the highest and lowest px/cm on the table'
  }
]

export const SCALEBAR_DEFAULTS = { item: false, table: true, rank: false }
