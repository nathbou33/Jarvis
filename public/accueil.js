const PRIX = 19
const $ = (id) => document.getElementById(id)
const euros = (n) => `${n.toLocaleString('fr-FR').replace(/\u202f/g, '\u00a0')}\u00a0€`

function compter() {
  const nb = Number($('nb').value)
  const moyen = Number($('moyen').value)
  $('nb-val').textContent = nb
  $('moyen-val').textContent = euros(moyen)
  $('total').textContent = euros(nb * moyen)
  $('mois').textContent = `${Math.floor(moyen / PRIX)} mois`
  for (const r of [$('nb'), $('moyen')]) {
    r.style.setProperty('--part', `${((r.value - r.min) / (r.max - r.min)) * 100}%`)
  }
}
$('nb').addEventListener('input', compter)
$('moyen').addEventListener('input', compter)
compter()
