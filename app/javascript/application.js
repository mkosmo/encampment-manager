// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import "@hotwired/turbo-rails"
import "controllers"
import "trix"
import "@rails/actiontext"

// Event details support formatting and links, without file uploads.
document.addEventListener("trix-file-accept", event => {
  if (event.target.matches("trix-editor.event-details")) event.preventDefault()
})
