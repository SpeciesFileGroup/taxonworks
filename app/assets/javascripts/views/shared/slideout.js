var TW = TW || {}
TW.views = TW.views || {}
TW.views.shared = TW.views.shared || {}
TW.views.shared.slideout = TW.views.shared.slideout || {}

Object.assign(TW.views.shared.slideout, {
  init() {
    this.KEY_EVENT_MAP = {
      F1: 'pinboard',
      F2: 'pdfviewer',
      F3: 'clipboard'
    }

    this.emitLoadPdfViewerEvent = this.emitLoadPdfViewer.bind(this)
    this.togglePanelEvent = this.togglePanel.bind(this)
    this.handleKeyboardEvent = this.handleKeyboard.bind(this)

    this.handleEvents()
    this.fillButtonTooltip()
  },

  fillButtonTooltip() {
    document.querySelectorAll('.slide-panel').forEach((element) => {
      const descriptionElement = element.querySelector(
        '.slide-panel-description'
      )
      const panelHeader = element.querySelector('.slide-panel-header')

      if (descriptionElement && panelHeader) {
        descriptionElement.textContent = panelHeader.textContent
      }
    })
  },

  emitLoadPdfViewer(e) {
    const element = e.target
    const url = element.getAttribute('data-pdfviewer')

    if (url) {
      e.preventDefault()

      document.dispatchEvent(
        new CustomEvent('pdfViewer:load', {
          detail: {
            url,
            sourceId: element.getAttribute('data-sourceid')
          }
        })
      )
    }
  },

  togglePanel(e) {
    const element = e.target.closest('[data-control-slide-panel]')
    const attr = element?.getAttribute('data-control-slide-panel')

    if (attr) {
      const panelElement = document.querySelector(`[data-panel-name="${attr}"]`)
      const isOpen = panelElement.classList.contains('slide-panel-show')
      const eventName = isOpen ? 'onSlidePanelClose' : 'onSlidePanelOpen'
      const detail = { name: attr }

      panelElement.classList.toggle('slide-panel-show')

      document.dispatchEvent(new CustomEvent(eventName, { detail }))

      e.preventDefault()
    }
  },

  handleKeyboard(e) {
    const slicePanel = this.KEY_EVENT_MAP[e.key]

    if (slicePanel) {
      const el = document.querySelector(
        `[data-control-slide-panel="${slicePanel}"]`
      )

      Object.values(this.KEY_EVENT_MAP).forEach((panelName) => {
        if (panelName !== slicePanel) {
          const panelEl = document.querySelector(
            `[data-panel-name="${panelName}"]`
          )

          panelEl?.classList.remove('slide-panel-show')
        }
      })

      el?.click()
      e.preventDefault()
    }
  },

  closePanel(panelName) {
    const panelElement = document.querySelector(
      `[data-panel-name=${panelName}]`
    )

    if (panelElement) {
      panelElement.classList.remove('slide-panel-show')
    }
  },

  openPanel(panelName) {
    const panelElement = document.querySelector(
      `[data-panel-name=${panelName}]`
    )

    if (panelElement) {
      panelElement.classList.add('slide-panel-show')
    }
  },

  handleEvents() {
    document.addEventListener('click', this.toggleHeaderEvent)
    document.addEventListener('click', this.togglePanelEvent)
    document.addEventListener('click', this.emitLoadPdfViewerEvent)
    window.addEventListener('keydown', this.handleKeyboardEvent)
  },

  removeEvents() {
    document.removeEventListener('click', this.toggleHeaderEvent)
    document.removeEventListener('click', this.togglePanelEvent)
    document.removeEventListener('click', this.emitLoadPdfViewerEvent)
    window.removeEventListener('keydown', this.handleKeyboardEvent)
  },

  closeHideSlideoutPanel: function (panel) {
    this.closeSlideoutPanel(panel)
    this.openSlideoutPanel(panel)
  }
})

document.addEventListener('turbolinks:load', function () {
  TW.views.shared.slideout.removeEvents()
  TW.views.shared.slideout.init()
})
