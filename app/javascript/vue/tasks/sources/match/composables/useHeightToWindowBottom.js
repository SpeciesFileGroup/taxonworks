import { onBeforeUnmount, onMounted, ref, unref, watch } from 'vue'

// The height from an element's top to the bottom of the window (from the
// window's top once the element's top has scrolled past it), kept up as the
// page scrolls and the window resizes.
//
// For a `position: sticky` panel that can be taller than the window: capped
// at 100vh, its bottom is below the window until it sticks, so scrolling the
// panel alone can't reach it.
//
// TODO: make this a shared composable that also clears any bar fixed at the
// window's top (as Assign taxon name does for its options panel), and use it
// for the sticky options panels of Assign taxon name and Match OTUs by taxon
// name too, each of which handles only part of this, or none of it.
//
// @param elementRef a ref to an element or a component
// @return a ref of the height in px, null while there's no element
export function useHeightToWindowBottom(elementRef) {
  const height = ref(null)

  function update() {
    const target = unref(elementRef)
    const element = target?.$el ?? target

    height.value = element
      ? window.innerHeight - Math.max(element.getBoundingClientRect().top, 0)
      : null
  }

  // The element may come and go, e.g. with a v-if.
  watch(elementRef, update, { flush: 'post' })

  onMounted(() => {
    window.addEventListener('scroll', update, { passive: true })
    window.addEventListener('resize', update)
    update()
  })

  onBeforeUnmount(() => {
    window.removeEventListener('scroll', update)
    window.removeEventListener('resize', update)
  })

  return height
}
