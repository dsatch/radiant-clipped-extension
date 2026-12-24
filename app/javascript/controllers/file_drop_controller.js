// Files dropped from the computer go into the upload form's file field, and
// "file-drop:dropped" opens the form, so its other fields can be filled in.
// They're dropped on this element, or anywhere, or on the open upload form.
// Elsewhere they're refused: the browser would leave the page to open one.
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { input: String, anywhere: Boolean }

  connect() {
    this.listeners = {
      // Chrome says a picture dragged within the page is a file too.
      dragstart: () => { this.within = true },
      dragend: () => { this.within = false },
      dragover: (event) => this.over(event),
      drop: (event) => this.drop(event)
    }
    for (const [name, listener] of Object.entries(this.listeners)) window.addEventListener(name, listener)
  }

  disconnect() {
    for (const [name, listener] of Object.entries(this.listeners)) window.removeEventListener(name, listener)
    this.clear()
  }

  over(event) {
    if (!this.watching(event)) return
    event.preventDefault()
    const here = this.accepts(event.target)
    event.dataTransfer.dropEffect = here ? "copy" : "none"
    this.element.classList.add("file_drop_ready")
    this.element.classList.toggle("file_drop_over", here)
    // Browsers don't agree on how they say a drag has left, but this event
    // repeats for as long as it's here.
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.clear(), 700)
  }

  drop(event) {
    if (!this.watching(event)) return
    event.preventDefault()
    this.clear()
    if (!this.accepts(event.target)) return
    const chosen = new DataTransfer()
    for (const item of event.dataTransfer.items) {
      const file = item.kind === "file" && !item.webkitGetAsEntry?.()?.isDirectory && item.getAsFile()
      if (file) chosen.items.add(file)
    }
    if (!chosen.files.length) return
    this.input.files = chosen.files
    this.dispatch("dropped")
  }

  // Not the editor's own drops, nor those on a file field, which takes them.
  watching(event) {
    return !this.within && !event.defaultPrevented && event.dataTransfer?.types.includes("Files") && !event.target.closest?.("input[type=file]")
  }

  accepts(target) {
    return this.anywhereValue || this.element.contains(target) || !!this.input.closest(".popup")?.contains(target)
  }

  clear() {
    clearTimeout(this.timer)
    this.element.classList.remove("file_drop_ready", "file_drop_over")
  }

  get input() {
    return document.getElementById(this.inputValue)
  }
}
