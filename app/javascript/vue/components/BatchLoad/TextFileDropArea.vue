<template>
  <div>
    <div
      class="text-file-drop-area"
      :class="{ 'text-file-drop-area--active': isDragging }"
      @dragover.prevent="isDragging = true"
      @dragleave.prevent="isDragging = false"
      @drop.prevent="handleDrop"
    >
      <textarea
        ref="textareaRef"
        v-model="text"
        class="full_width"
        :placeholder="placeholder"
        :rows="rows"
        @input="handleInput"
        @paste="handlePaste"
      />
    </div>
    <div
      v-if="fileError"
      class="feedback feedback-danger feedback-thin margin-small-top"
    >
      {{ fileError }}
    </div>
    <div
      v-if="textBytes"
      class="feedback feedback-danger feedback-thin margin-small-top"
    >
      The text is {{ formatBytes(textBytes) }}; up to
      {{ formatBytes(maxBytes) }} can be processed here. Split it into
      smaller parts.
    </div>
  </div>
</template>

<script setup>
// A textarea that also accepts a dropped or pasted text file, for batch load
// input (TSV, CSV, BibTeX, ...). A file pasted while focus is outside any
// text field is loaded too (see useDropzonePasteManager).
import {
  computed,
  onBeforeUnmount,
  onMounted,
  ref,
  useTemplateRef,
  watch
} from 'vue'
import { useDropzonePasteManager } from '@/composables/useDropzonePasteManager'
import { formatBytes, utf8ByteLength } from '@/helpers/files'

const isDragging = ref(false)
const fileError = ref(null)
const textareaRef = useTemplateRef('textareaRef')

const props = defineProps({
  placeholder: {
    type: String,
    default: ''
  },

  rows: {
    type: Number,
    default: 12
  },

  // When false, a loaded file is only emitted (as 'file'), e.g. for a
  // parent that parses it, and the textarea is left alone.
  fileToText: {
    type: Boolean,
    default: true
  },

  autofocus: {
    type: Boolean,
    default: false
  },

  // the server's limit (e.g. Utilities::CSV::MAX_BYTES): a larger file is
  // refused before it's read, and longer text (pasted or typed) is flagged
  // (as tooLarge) so that it isn't sent
  maxBytes: {
    type: Number,
    required: true
  }
})

const emit = defineEmits(['file'])

// Its line breaks are always '\n': a textarea's value has only those (the
// browser converts typed and pasted ones), and a loaded file's are converted
// to match, so users split lines on '\n' alone. The 'file' event's text is
// converted too.
const text = defineModel('text', { type: String, required: true })

// The name of the file the text was loaded from, null when typed or pasted;
// cleared once the text is edited (a loaded file sets `text` without an
// `input` event).
const fileName = defineModel('fileName', { type: String, default: null })

// Whether the text is over maxBytes; set here, for the parent to hold back
// what would send it.
const tooLarge = defineModel('tooLarge', { type: Boolean, default: false })

// The text's size when it's over maxBytes, otherwise 0. Each UTF-16 code
// unit is 1 to 3 bytes (a surrogate pair, 4 together), so text of at most
// maxBytes / 3 units isn't counted.
const textBytes = computed(() => {
  if (text.value.length * 3 <= props.maxBytes) return 0
  const bytes = utf8ByteLength(text.value)
  return bytes > props.maxBytes ? bytes : 0
})

watch(
  textBytes,
  (bytes) => {
    tooLarge.value = bytes > 0
  },
  { immediate: true }
)

const { registerPaster, unregisterPaster } = useDropzonePasteManager()
const pasteZone = { handler: handlePaste, prioritize: false }

// Decoded strictly: a lenient decode would silently replace the bytes of a
// non-UTF-8 file (e.g. a Windows-1252 export) with U+FFFD.
async function loadFile(file) {
  fileError.value = null

  if (file.size > props.maxBytes) {
    fileError.value =
      `'${file.name}' is ${formatBytes(file.size)}; files up to ` +
      `${formatBytes(props.maxBytes)} can be loaded here. Split it into ` +
      'smaller files.'
    return
  }

  let fileText
  try {
    fileText = new TextDecoder('utf-8', { fatal: true }).decode(
      await file.arrayBuffer()
    )
  } catch (e) {
    // TypeError: not UTF-8; anything else (e.g. the browser running out of
    // memory) isn't the file's encoding
    fileError.value =
      e instanceof TypeError
        ? `'${file.name}' is not UTF-8 text. Save or export it as UTF-8 and try again.`
        : `'${file.name}' couldn't be read.`
    return
  }

  // Line breaks as the textarea has them (see `text`).
  fileText = fileText.replace(/\r\n?/g, '\n')

  if (props.fileToText) {
    text.value = fileText
    fileName.value = file.name
  }
  emit('file', { name: file.name, text: fileText })
}

// Typed (or pasted) text replaces whatever a file left.
function handleInput() {
  fileName.value = null
  fileError.value = null
}

function handleDrop(event) {
  isDragging.value = false
  const file = event.dataTransfer?.files?.[0]
  if (file) loadFile(file)
}

function handlePaste(event) {
  const clipboardData = event.clipboardData
  const items = clipboardData?.items
  if (!items?.length) return

  // Spreadsheet copies often also put an image of the selection on the
  // clipboard; prefer the text, which pastes natively into the textarea.
  if (clipboardData.getData('text')?.trim()) {
    if (event.target === textareaRef.value) {
      fileName.value = null
      fileError.value = null
    }
    return
  }

  for (const item of items) {
    if (item.kind !== 'file') continue
    const file = item.getAsFile()
    if (!file?.size) continue // browsers can report empty phantom files
    event.preventDefault()
    loadFile(file)
    return
  }
}

onMounted(() => {
  registerPaster(pasteZone)
  if (props.autofocus) textareaRef.value?.focus()
})

onBeforeUnmount(() => {
  unregisterPaster(pasteZone)
})
</script>

<style scoped>
.text-file-drop-area {
  border: 2px dashed var(--border-color);
  border-radius: 4px;
  transition: border-color 0.2s;
}

.text-file-drop-area--active {
  border-color: var(--color-primary);
  background-color: var(--badge-blue-bg);
}

.text-file-drop-area textarea {
  border: none;
}
</style>
