// A page's assets on its edit form: choosing, uploading, inserting,
// detaching and putting them in order. The popups are outside the form, at
// the end of the page. Everything is saved with the page.
//
// It's also where CKEditor finds assets, on a page or a message (which has
// no list of its own): the CKEditor extension's files_plugin.js says how.
// The popups then put the asset in the editor's text, in detail.place.
// Pictures dropped or pasted in the text are uploaded at once; other files
// open the upload form, as who can open them may matter.
import { Controller } from "@hotwired/stimulus"

const POPUPS = ["attach_asset", "upload_asset"]

export default class extends Controller {
  static targets = ["list", "message"]
  static values = { changed: String, failed: String, absolute: Boolean }

  connect() {
    this.clicked = this.clicked.bind(this)
    this.upload = this.upload.bind(this)
    this.choose = this.choose.bind(this)
    this.addFiles = this.addFiles.bind(this)
    this.element.addEventListener("editor-files:choose", this.choose)
    this.element.addEventListener("editor-files:add", this.addFiles)
    this.keydown = (event) => { if (event.key === "Escape") this.close() }
    this.popups = POPUPS.map((id) => document.getElementById(id)).filter(Boolean)
    for (const element of [this.element, ...this.popups]) element.addEventListener("click", this.clicked)
    document.getElementById("upload_asset_form")?.addEventListener("submit", this.upload)
    document.addEventListener("keydown", this.keydown)
    if (this.hasListTarget) this.watchDragging()
  }

  disconnect() {
    for (const popup of this.popups) popup.removeEventListener("click", this.clicked)
    document.getElementById("upload_asset_form")?.removeEventListener("submit", this.upload)
    document.removeEventListener("keydown", this.keydown)
    this.element.removeEventListener("editor-files:choose", this.choose)
    this.element.removeEventListener("editor-files:add", this.addFiles)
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

  choose(event) {
    event.preventDefault()
    this.show("attach_asset", event.detail.place)
  }

  async addFiles(event) {
    event.preventDefault()
    const { files, place } = event.detail
    const picture = (file) => file.type.startsWith("image/") && file.type !== "image/svg+xml"
    if (!files.every(picture)) {
      const chosen = new DataTransfer()
      for (const file of files) chosen.items.add(file)
      document.getElementById("upload_asset_files").files = chosen.files
      document.querySelector("#upload_asset .upload_error").textContent = ""
      return this.show("upload_asset", place)
    }
    const failures = [], notes = []
    for (const file of files) {
      const { html, errors, note } = await this.send(this.pictureForm(file))
      if (html) this.insertAll(html, place)
      if (note) notes.push(note)
      if (errors) failures.push(errors)
    }
    failures.length ? place.fail([...failures, ...notes].join(" ")) : place.end(notes.join(" "))
  }

  // A picture on its own, with nothing filled in.
  pictureForm(file) {
    const form = document.getElementById("upload_asset_form")
    const data = new FormData()
    for (const name of ["authenticity_token", "for_attachment"]) {
      const field = form.elements[name]
      if (field) data.set(name, field.value)
    }
    data.set("asset[files][]", file)
    return data
  }

  show(id, place = this.place) {
    this.place = null // kept when one popup opens the other
    this.close(false)
    this.place = place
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

  // The note is for whoever uploaded, such as that a picture was made smaller.
  close(refocus = true, note = "") {
    if (!this.overlay) return
    this.overlay.remove()
    this.overlay = null
    const { place } = this
    this.place = null
    for (const popup of this.popups) popup.style.display = "none"
    if (place) place.end(note)
    else if (refocus) this.opener?.focus()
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
    const { place } = this
    const { html, errors, note } = await this.send(new FormData(form))
    button.disabled = false
    if (html) {
      place ? this.insertAll(html, place) : this.add(html)
      form.reset()
    }
    if (errors) return void (error.textContent = [errors, note].filter(Boolean).join(" "))
    if (note && !place) this.messageTarget.textContent += ` ${note}`
    this.close(true, note)
  }

  // The new assets as the page's list has them, what went wrong, and a note.
  async send(body) {
    try {
      const { action } = document.getElementById("upload_asset_form")
      const response = await fetch(action, { method: "POST", body, headers: { "X-Requested-With": "XMLHttpRequest", Accept: "text/html" } })
      const text = await response.text()
      if (!response.ok) return { errors: response.status === 422 ? text : this.failedValue }
      const said = (name) => decodeURIComponent(response.headers.get(name) || "")
      return { html: text, errors: said("X-Asset-Errors"), note: said("X-Asset-Notes") }
    } catch {
      return { errors: this.failedValue }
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
      event.dataTransfer.effectAllowed = "copyMove"
      // For CKEditor, to put it where it's dropped in the text.
      const { html } = dragged?.querySelector("[data-asset-action=insert]").dataset || {}
      if (html) event.dataTransfer.setData("application/x-radiant-ckeditor", this.addressed(html))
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
    if (this.place) {
      this.place.insert(this.addressed(html))
    } else if (editor) {
      editor.model.change(() => editor.model.insertContent(editor.data.toModel(editor.data.processor.toView(html))))
      editor.editing.view.focus()
    } else if (textarea) {
      textarea.setRangeText(radius, textarea.selectionStart, textarea.selectionEnd, "end")
      textarea.focus()
    }
    this.close(false)
  }

  // Each of the assets in a list's HTML, put in the editor's text.
  insertAll(html, place) {
    const template = document.createElement("template")
    template.innerHTML = html
    for (const { dataset } of template.content.querySelectorAll("[data-asset-action=insert]")) place.insert(this.addressed(dataset.html))
  }

  // In a message the site's own address goes first, as it's read elsewhere.
  addressed(html) {
    return this.absoluteValue ? html.replace(/((?:src|href)=")(?=\/)/g, `$1${location.origin}`) : html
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
