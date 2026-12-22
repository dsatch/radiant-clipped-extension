// The asset list, on the Assets tab and in the page form's popup: it
// follows the search box and filters, and in the popup its page links too.
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["form", "list"]
  static values = { picking: Boolean }

  connect() {
    if (this.pickingValue) this.listTarget.addEventListener("click", (event) => this.turnPage(event))
  }

  disconnect() {
    clearTimeout(this.timer)
  }

  submit(event) {
    event.preventDefault()
    this.search()
  }

  search() {
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.load(this.address()), 250)
  }

  // Also called by the page form when it opens the popup.
  address() {
    return `${this.formTarget.action}?${new URLSearchParams(new FormData(this.formTarget))}`
  }

  turnPage(event) {
    const link = event.target.closest(".pagination a")
    if (!link) return
    event.preventDefault()
    this.load(link.href)
  }

  async load(address) {
    const url = new URL(address, document.baseURI)
    if (this.pickingValue) {
      url.searchParams.set("picking", "1")
      url.searchParams.set("pp", "20")
    }
    const request = (this.request = Symbol())
    const response = await fetch(url, { headers: { "X-Requested-With": "XMLHttpRequest", Accept: "text/html" } })
    // A slower answer to an earlier search is dropped.
    if (!response.ok || request !== this.request) return
    this.listTarget.innerHTML = await response.text()
    // The tab's own page links are for the list it opened with.
    if (!this.pickingValue) document.querySelector("#actions .pagination")?.remove()
  }
}
