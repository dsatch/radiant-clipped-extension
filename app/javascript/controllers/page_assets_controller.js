// A page's assets on its edit form: choosing, uploading, inserting,
// detaching and putting them in order. The popups are outside the form, at
// the end of the page. Everything is saved with the page.
import { Controller } from "@hotwired/stimulus"

const POPUPS = ["attach_asset", "upload_asset"]

export default class extends Controller {
  static targets = ["list", "message"]
  static values = { changed: String, failed: String }

  connect() {
    this.clicked = this.clicked.bind(this)
    this.upload = this.upload.bind(this)
    this.keydown = (event) => { if (event.key === "Escape") this.close() }
    this.popups = POPUPS.map((id) => document.getElementById(id)).filter(Boolean)
    for (const element of [this.element, ...this.popups]) element.addEventListener("click", this.clicked)
    document.getElementById("upload_asset_form")?.addEventListener("submit", this.upload)
    document.addEventListener("keydown", this.keydown)
    this.watchDragging()
  }

  disconnect() {
    for (const popup of this.popups) popup.removeEventListener("click", this.clicked)
    document.getElementById("upload_asset_form")?.removeEventListener("submit", this.upload)
    document.removeEventListener("keydown", this.keydown)
    this.close()
  }

  open(event) {
    this.opener = event.currentTarget
    this.show(event.currentTarget.dataset.popup)
  }

  // Files dropped here are already in the upload form.
  dropped() {
    document.querySelector("#upload_asset .upload_error").textContent = ""
    this.show("upload_asset")
  }

  show(id) {
    this.close(false)
    const popup = document.getElementById(id)
    this.overlay = document.createElement("div")
    this.overlay.className = "popup-overlay"
    this.overlay.addEventListener("click", () => this.close())
    document.body.append(this.overlay)
    popup.style.display = ""
    popup.querySelector("input:not([type=hidden])")?.focus()
    if (id === "attach_asset") {
      const list = this.application.getControllerForElementAndIdentifier(popup, "asset-list")
      list?.load(list.address())
    }
  }

  close(refocus = true) {
    if (!this.overlay) return
    this.overlay.remove()
    this.overlay = null
    for (const popup of this.popups) popup.style.display = "none"
    if (refocus) this.opener?.focus()
  }

  clicked(event) {
    const popup = event.target.closest("[data-asset-popup]")?.dataset.assetPopup
    if (popup) return popup === "close" ? this.close() : this.show(popup)
    const button = event.target.closest("[data-asset-action]")
    if (button) this[button.dataset.assetAction](button)
  }

  async attach(button) {
    button.disabled = true
    try {
      const response = await fetch(button.dataset.url, { headers: { "X-Requested-With": "XMLHttpRequest", Accept: "text/html" } })
      if (response.ok) this.add(await response.text())
    } finally {
      button.disabled = false
    }
  }

  async upload(event) {
    event.preventDefault()
    const form = event.target
    const button = form.querySelector("[type=submit]")
    const error = form.querySelector(".upload_error")
    error.textContent = ""
    button.disabled = true
    try {
      const response = await fetch(form.action, {
        method: "POST", body: new FormData(form), headers: { "X-Requested-With": "XMLHttpRequest", Accept: "text/html" }
      })
      const text = await response.text()
      if (!response.ok) {
        error.textContent = response.status === 422 ? text : this.failedValue
        return
      }
      this.add(text)
      form.reset()
      const failures = response.headers.get("X-Asset-Errors")
      if (failures) error.textContent = decodeURIComponent(failures)
      else this.close()
    } catch {
      error.textContent = this.failedValue
    } finally {
      button.disabled = false
    }
  }

  // An asset already on the page isn't added twice; one that was detached
  // comes back.
  add(html) {
    const template = document.createElement("template")
    template.innerHTML = html
    for (const item of template.content.querySelectorAll("li.asset")) {
      const there = this.items(true).find((li) => li.dataset.attachment === item.dataset.attachment)
      if (there) this.detached(there, false)
      else this.listTarget.append(item)
    }
    this.reordered()
  }

  detach(button) {
    const item = button.closest("li.asset")
    if (item.querySelector("[data-asset-field=destroy]")) this.detached(item, true)
    else item.remove()
    this.reordered()
  }

  detached(item, gone) {
    const field = item.querySelector("[data-asset-field=destroy]")
    if (field) field.value = gone ? "1" : ""
    item.hidden = gone
  }

  earlier(button) {
    const items = this.items()
    const at = items.indexOf(button.closest("li.asset"))
    if (at > 0) items[at - 1].before(items[at])
    button.focus()
    this.reordered()
  }

  later(button) {
    const items = this.items()
    const at = items.indexOf(button.closest("li.asset"))
    if (at < items.length - 1) items[at + 1].after(items[at])
    button.focus()
    this.reordered()
  }

  watchDragging() {
    let dragged
    this.listTarget.addEventListener("dragstart", (event) => {
      dragged = event.target.closest("li.asset")
      event.dataTransfer.effectAllowed = "move"
    })
    this.listTarget.addEventListener("dragover", (event) => {
      if (!dragged) return
      event.preventDefault()
      const over = event.target.closest("li.asset")
      if (!over || over === dragged) return
      const box = over.getBoundingClientRect()
      event.clientX < box.left + box.width / 2 ? over.before(dragged) : over.after(dragged)
    })
    this.listTarget.addEventListener("dragend", () => {
      dragged = null
      this.reordered()
    })
  }

  // Puts the asset at the cursor of the part that's showing: its picture or
  // link in CKEditor, its Radius tag in a text box.
  insert(button) {
    const part = [...document.querySelectorAll("#pages .page")].find((page) => page.style.display !== "none")
    const editor = part?.querySelector(".ck-editor__editable")?.ckeditorInstance
    const textarea = part?.querySelector("textarea")
    const { radius, html } = button.dataset
    if (editor) {
      editor.model.change(() => editor.model.insertContent(editor.data.toModel(editor.data.processor.toView(html))))
      editor.editing.view.focus()
    } else if (textarea) {
      textarea.setRangeText(radius, textarea.selectionStart, textarea.selectionEnd, "end")
      textarea.focus()
    }
    this.close(false)
  }

  items(all = false) {
    return [...this.listTarget.querySelectorAll("li.asset")].filter((item) => all || !item.hidden)
  }

  reordered() {
    this.items().forEach((item, index) => {
      item.querySelector("[data-asset-field=position]").value = index + 1
    })
    this.messageTarget.textContent = this.changedValue
    this.messageTarget.classList.add("important")
  }
}
