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
  const pile = $('pile')
  while (pile.childElementCount < nb) pile.append(document.createElement('i'))
  while (pile.childElementCount > nb) pile.lastElementChild.remove()
  for (const r of [$('nb'), $('moyen')]) {
    r.style.setProperty('--part', `${((r.value - r.min) / (r.max - r.min)) * 100}%`)
  }
}
$('nb').addEventListener('input', compter)
$('moyen').addEventListener('input', compter)
compter()

// L'exemple se déroule une fois, puis reste sur le devis signé. Toute action
// du visiteur l'arrête.
const jours = [...document.querySelectorAll('.jours input')]
if (!matchMedia('(prefers-reduced-motion: reduce)').matches) {
  let i = 0
  const suite = setInterval(() => {
    jours[++i].checked = true
    if (i === jours.length - 1) clearInterval(suite)
  }, 1700)
  for (const type of ['pointerdown', 'keydown']) {
    document.querySelector('.jours').addEventListener(type, () => clearInterval(suite), { once: true })
  }
}
