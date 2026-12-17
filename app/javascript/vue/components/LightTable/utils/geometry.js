import { parseViewBox } from './svg.js'

export const REGION_HEADER_H = 26
export const REGION_PAD = 20
export const REGION_EMPTY_W = 320
export const REGION_EMPTY_H = 240
export const DEFAULT_GRID_SIZE = 40
export const MIN_GRID_SIZE = 5
export const MAX_GRID_SIZE = 400
export const ROTATION_SNAP_STEP = 15
const MIN_VISIBLE_GRID_PIXELS = 8

export function itemAABB(item) {
  const w = item.w * item.scale
  const h = item.h * item.scale
  const rad = (item.rotation * Math.PI) / 180
  const cos = Math.abs(Math.cos(rad))
  const sin = Math.abs(Math.sin(rad))
  const aw = w * cos + h * sin
  const ah = w * sin + h * cos

  return {
    x: item.x - aw / 2,
    y: item.y - ah / 2,
    w: aw,
    h: ah
  }
}

export function unionBounds(boxes) {
  if (!boxes.length) return null

  let minX = Infinity
  let minY = Infinity
  let maxX = -Infinity
  let maxY = -Infinity

  for (const b of boxes) {
    if (b.x < minX) minX = b.x
    if (b.y < minY) minY = b.y
    if (b.x + b.w > maxX) maxX = b.x + b.w
    if (b.y + b.h > maxY) maxY = b.y + b.h
  }

  return { x: minX, y: minY, w: maxX - minX, h: maxY - minY }
}

export function pointInArea(x, y, area) {
  if (!area) return false

  return (
    x >= area.x && x <= area.x + area.w && y >= area.y && y <= area.y + area.h
  )
}

export function gridDimsForCount(n, aspect = 4 / 3) {
  const m = Math.max(1, n)
  const cols = Math.max(1, Math.round(Math.sqrt(m * aspect)))
  const rows = Math.ceil(m / cols)

  return { cols, rows }
}

export function regionAreaFor(region, members) {
  const bounds = unionBounds(members.map(itemAABB))

  if (!bounds) {
    return {
      x: region.x,
      y: region.y,
      w: REGION_EMPTY_W,
      h: REGION_EMPTY_H
    }
  }

  return {
    x: bounds.x - REGION_PAD,
    y: bounds.y - REGION_PAD - REGION_HEADER_H,
    w: bounds.w + REGION_PAD * 2,
    h: bounds.h + REGION_PAD * 2 + REGION_HEADER_H
  }
}

export function fitSize(w, h, maxWidth) {
  if (!w || !h) return null
  const factor = w > maxWidth ? maxWidth / w : 1

  return { w: w * factor, h: h * factor }
}

export function itemMediaWidth(item) {
  return parseViewBox(item.viewBox)?.w || item.mediaWidth || null
}

export function itemCanvasPixelsPerUnit(item) {
  const mediaWidth = itemMediaWidth(item)

  if (!item.pixelsPerUnit || !mediaWidth) return null

  return (item.pixelsPerUnit * item.w * item.scale) / mediaWidth
}

export function snapToGrid(value, size) {
  return size > 0 ? Math.round(value / size) * size : value
}

export function snappedOffset(box, dx, dy, size) {
  return {
    x: snapToGrid(box.x + dx, size) - box.x,
    y: snapToGrid(box.y + dy, size) - box.y
  }
}

export function snapAngle(degrees, step = ROTATION_SNAP_STEP) {
  return Math.round(degrees / step) * step
}

export function clampGridSize(value) {
  const size = Math.round(Number(value))

  if (!Number.isFinite(size)) return DEFAULT_GRID_SIZE

  return Math.min(MAX_GRID_SIZE, Math.max(MIN_GRID_SIZE, size))
}

export function visibleGridStep(size, zoom) {
  let step = size

  while (step * zoom < MIN_VISIBLE_GRID_PIXELS) step *= 2

  return step
}

export const MIN_ITEM_SCALE = 0.05

const HANDLE_SIGNS = {
  tl: [-1, -1],
  t: [0, -1],
  tr: [1, -1],
  r: [1, 0],
  br: [1, 1],
  b: [0, 1],
  bl: [-1, 1],
  l: [-1, 0]
}

function isRightAngle(degrees) {
  const remainder = ((degrees % 90) + 90) % 90

  return remainder < 0.01 || remainder > 89.99
}

function snappedScale(anchor, perScale, scale, gridSize) {
  const candidates = ['x', 'y']
    .filter((axis) => Math.abs(perScale[axis]) > 1e-9)
    .map(
      (axis) =>
        (snapToGrid(anchor[axis] + perScale[axis] * scale, gridSize) -
          anchor[axis]) /
        perScale[axis]
    )
    .filter((candidate) => candidate >= MIN_ITEM_SCALE)

  if (!candidates.length) return scale

  return candidates.reduce((best, candidate) =>
    Math.abs(candidate - scale) < Math.abs(best - scale) ? candidate : best
  )
}

export function resizeFromHandle(
  item,
  handle,
  point,
  { fromCenter = false, gridSize = 0 } = {}
) {
  const [sx, sy] = HANDLE_SIGNS[handle]
  const rad = (item.rotation * Math.PI) / 180
  const cos = Math.cos(rad)
  const sin = Math.sin(rad)
  const toWorld = (lx, ly) => ({
    x: lx * cos - ly * sin,
    y: lx * sin + ly * cos
  })
  const reach = fromCenter ? 0.5 : 1
  const localDiagonal = { x: sx * item.w * reach, y: sy * item.h * reach }
  const offset = fromCenter
    ? { x: 0, y: 0 }
    : toWorld(-localDiagonal.x * item.scale / 2, -localDiagonal.y * item.scale / 2)
  const anchor = { x: item.x + offset.x, y: item.y + offset.y }
  const perScale = toWorld(localDiagonal.x, localDiagonal.y)
  const pointer = { x: point.x - anchor.x, y: point.y - anchor.y }

  let scale =
    (pointer.x * perScale.x + pointer.y * perScale.y) /
    (perScale.x ** 2 + perScale.y ** 2)

  if (gridSize > 0 && isRightAngle(item.rotation)) {
    scale = snappedScale(anchor, perScale, scale, gridSize)
  }

  scale = Math.max(MIN_ITEM_SCALE, scale)

  if (fromCenter) return { scale, x: item.x, y: item.y }

  return {
    scale,
    x: anchor.x + (perScale.x * scale) / 2,
    y: anchor.y + (perScale.y * scale) / 2
  }
}
