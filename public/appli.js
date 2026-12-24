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

// Ajout d'un devis : le premier message s'affiche tel que le client le lira.
const direct = document.getElementById('direct')
if (direct) {
  const val = (id) => document.getElementById(id).value.trim()
  const montant = () => {
    const n = Number(val('montant').replace(/[\s€]/g, '').replace(',', '.'))
    if (!n) return '…'
    const chiffres = Number.isInteger(n) ? 0 : 2
    return `${n.toLocaleString('fr-FR', { minimumFractionDigits: chiffres, maximumFractionDigits: 2 }).replace(/\u202f/g, '\u00a0')}\u00a0€`
  }
  const date = () => {
    const d = new Date(`${val('envoye_le')}T00:00:00Z`)
    if (Number.isNaN(d.getTime())) return '…'
    return d.toLocaleDateString('fr-FR', { timeZone: 'UTC', day: 'numeric', month: 'long' }).replace(/^1 /, '1er ')
  }
  const signature = direct.querySelector('span').textContent
  const entreprise = signature.split('\n')[1] ?? ''
  const ecrire = () => {
    const valeurs = { client: val('client_nom') || '…', objet: val('objet') || '…', montant: montant(), date: date(), entreprise }
    const remplir = (t) => t.replace(/\{(\w+)\}/g, (tout, cle) => valeurs[cle] ?? tout)
    direct.querySelector('.sujet').textContent = remplir(direct.dataset.objet)
    direct.querySelector('.texte').textContent = `${remplir(direct.dataset.corps)}\n${signature}`
  }
  document.querySelector('.saisie form').addEventListener('input', ecrire)
  ecrire()
  direct.hidden = false
}
