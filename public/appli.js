// Deux secondes de réflexion avant ce qui ne se rattrape pas.
for (const f of document.querySelectorAll('form[data-confirmer]')) {
  f.addEventListener('submit', (e) => {
    if (!confirm(f.dataset.confirmer)) e.preventDefault()
  })
}
// Un double appui ne doit pas créer deux devis.
addEventListener('submit', (e) => {
  if (e.defaultPrevented) return
  if (e.target.dataset.parti) return e.preventDefault()
  e.target.dataset.parti = '1'
})
addEventListener('pageshow', () => {
  for (const f of document.querySelectorAll('form[data-parti]')) delete f.dataset.parti
})
