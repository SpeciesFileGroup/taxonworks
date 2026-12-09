import { defineStore } from 'pinia'
import {
  Composition,
  Namespace,
  QuickMobileMaterial,
  Repository
} from '@/routes/endpoints'
import { getCurrentProjectId } from '@/helpers'
import { useUserPreferences } from '@/composables'
import { LAYOUT_TASK } from '@/constants'
import { STATUS, TASK_TOKEN_STATE } from '../constants'

const KEY_STORAGE_SETTINGS = 'Task::QuickMobileMaterial::Settings'

export default defineStore('quickMobileMaterial', {
  state: () => ({
    composition: null,
    repository: null,
    namespace: null,
    qrCode: null, // { svg, expiresAt }
    taskToken: null, // { state, expires_at }, the cache entry
    wasInvalidated: false,
    items: [],
    isLoading: false,
    now: Date.now()
  }),

  getters: {
    // All three inputs are required before a QR code can be issued
    isReady(state) {
      return !!(state.composition && state.repository && state.namespace)
    },

    isQrCodeLive(state) {
      return (
        !!state.qrCode &&
        state.taskToken?.state === TASK_TOKEN_STATE.Pending &&
        new Date(state.qrCode.expiresAt).getTime() > state.now
      )
    },

    // Seconds until the live token (QR or active session) expires
    secondsLeft(state) {
      const expiresAt =
        state.taskToken?.state === TASK_TOKEN_STATE.Active
          ? state.taskToken.expires_at
          : state.qrCode?.expiresAt

      if (!expiresAt) return 0

      return Math.max(
        0,
        Math.round((new Date(expiresAt).getTime() - state.now) / 1000)
      )
    },

    status(state) {
      const live = this.secondsLeft > 0

      if (state.taskToken?.state === TASK_TOKEN_STATE.Active && live) {
        return STATUS.Connected
      }

      if (state.taskToken?.state === TASK_TOKEN_STATE.Pending && live) {
        return STATUS.Waiting
      }

      if (state.wasInvalidated) return STATUS.Invalidated
      if (state.qrCode || state.taskToken) return STATUS.Expired

      return STATUS.NotStarted
    }
  },

  actions: {
    tick() {
      this.now = Date.now()
    },

    async loadSettings() {
      const { preferences, loadPreferences } = useUserPreferences()

      await loadPreferences()

      const { repository_id, namespace_id } =
        preferences.value?.layout?.[KEY_STORAGE_SETTINGS]?.[
          getCurrentProjectId()
        ] || {}

      const [repository, namespace] = await Promise.all([
        repository_id
          ? Repository.find(repository_id).then(({ body }) => body).catch(() => null)
          : null,
        namespace_id
          ? Namespace.find(namespace_id).then(({ body }) => body).catch(() => null)
          : null
      ])

      this.repository = repository
      this.namespace = namespace
    },

    saveSettings() {
      const { preferences, setPreference } = useUserPreferences()

      setPreference(KEY_STORAGE_SETTINGS, {
        ...preferences.value?.layout?.[KEY_STORAGE_SETTINGS],
        [getCurrentProjectId()]: {
          repository_id: this.repository?.id || null,
          namespace_id: this.namespace?.id || null
        }
      })
    },

    // Changing a setting ends the live token, its attributes are stale.
    // A new QR code is issued only on request (QrCodeButton).
    async setSetting(name, value) {
      this[name] = value
      this.saveSettings()

      if (this.taskToken) await this.invalidateTaskToken()
    },

    async loadComposition(id) {
      this.isLoading = true

      try {
        const { body } = await Composition.find(id)

        this.composition = body
        this.qrCode = null
        await Promise.all([this.loadItems(), this.loadTaskTokenStatus()])
      } finally {
        this.isLoading = false
      }
    },

    async createComposition(name) {
      const { body } = await Composition.create({
        composition: { name, type: LAYOUT_TASK }
      })

      this.composition = body
      this.items = []
    },

    // The live token points to the prior composition, end it
    async unsetComposition() {
      this.composition = null
      this.items = []

      if (this.taskToken) await this.invalidateTaskToken()
    },

    // Never called automatically, it would end an active Mobile session
    async issueTaskToken() {
      const { body } = await QuickMobileMaterial.issueTaskToken({
        composition_id: this.composition.id,
        repository_id: this.repository?.id,
        namespace_id: this.namespace?.id
      })

      this.qrCode = { svg: body.svg, expiresAt: body.expires_at }
      this.taskToken = body.task_token_status
      this.wasInvalidated = false
      this.tick()
    },

    async invalidateTaskToken() {
      await QuickMobileMaterial.invalidateTaskToken()

      this.qrCode = null
      this.taskToken = null
      this.wasInvalidated = true
    },

    async loadTaskTokenStatus() {
      const { body } = await QuickMobileMaterial.taskTokenStatus()

      this.taskToken = body.task_token_status
      this.tick()
    },

    async loadItems() {
      if (!this.composition) return

      const { body } = await QuickMobileMaterial.items({
        composition_id: this.composition.id
      })

      this.items = body
    },

    // Manual refresh, there is no polling
    async refresh() {
      this.isLoading = true

      try {
        await Promise.all([this.loadItems(), this.loadTaskTokenStatus()])
      } finally {
        this.isLoading = false
      }
    }
  }
})
