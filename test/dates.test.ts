import { describe, expect, it } from 'vitest'
import { ajouterJours, dateLongue, estOuvre, jourOuvre, paris, planifier } from '../src/dates'
import { euros, rediger, SEQUENCE_PAR_DEFAUT } from '../src/messages'
import { emailValide, enCentimes } from '../src/saisie'

describe('calendrier', () => {
  it('donne le jour et l’heure de Paris, été comme hiver', () => {
    expect(paris(new Date('2026-01-15T23:30:00Z'))).toEqual({ jour: '2026-01-16', heure: 0 })
    expect(paris(new Date('2026-07-15T07:00:00Z'))).toEqual({ jour: '2026-07-15', heure: 9 })
  })
  it('saute les week-ends et les jours fériés', () => {
    expect(estOuvre('2026-04-06')).toBe(false) // lundi de Pâques
    expect(estOuvre('2026-05-14')).toBe(false) // Ascension
    expect(estOuvre('2026-05-25')).toBe(false) // lundi de Pentecôte
    expect(jourOuvre('2026-12-25')).toBe('2026-12-28')
    expect(jourOuvre('2026-03-10')).toBe('2026-03-10')
  })
  it('passe les fins de mois', () => {
    expect(ajouterJours('2028-02-28', 1)).toBe('2028-02-29')
    expect(dateLongue('2026-03-01')).toBe('1er mars')
  })
})

describe('planifier', () => {
  it('suit les délais pour un devis du jour', () => {
    expect(planifier('2026-03-02', [3, 8, 15], '2026-03-02')).toEqual(['2026-03-05', '2026-03-10', '2026-03-17'])
  })
  it('étale les messages d’un vieux devis à partir de demain', () => {
    expect(planifier('2026-01-05', [3, 8, 15], '2026-03-02')).toEqual(['2026-03-03', '2026-03-09', '2026-03-16'])
  })
  it('ne prévoit jamais deux messages le même jour', () => {
    const d = planifier('2026-03-05', [1, 2, 3], '2026-03-06')
    expect(new Set(d).size).toBe(3)
  })
})

describe('messages', () => {
  it('remplit les accolades et signe', () => {
    const m = rediger(
      SEQUENCE_PAR_DEFAUT[0]!,
      { client_nom: 'Mme Garnier', objet: 'la peinture du salon', montant_centimes: 184050, envoye_le: '2026-03-03' },
      { nom: 'Julien Morel', entreprise: 'Morel Peinture', telephone: '' },
    )
    expect(m.sujet).toBe('Votre devis pour la peinture du salon')
    expect(m.texte.replace(/\s/g, ' ')).toContain('le 3 mars un devis de 1 840,50 € pour la peinture du salon')
    expect(m.texte.endsWith('Bonne journée,\nJulien Morel\nMorel Peinture')).toBe(true)
    expect(m.texte).not.toMatch(/[{}]/)
  })
  it('n’écrit pas les centimes d’un montant rond', () => {
    expect(euros(184000).replace(/\s/g, ' ')).toBe('1 840 €')
  })
})

describe('saisie', () => {
  it('lit les montants comme on les écrit', () => {
    expect(enCentimes('1 840,50 €')).toBe(184050)
    expect(enCentimes('1840')).toBe(184000)
    for (const faux of ['', '0', 'abc', '-5', '1.2.3', '1,234']) expect(enCentimes(faux)).toBeNull()
  })
  it('refuse les adresses incomplètes', () => {
    expect(emailValide('a@b.fr')).toBe(true)
    for (const faux of ['a@b', 'a b@c.fr', '<x>@c.fr', 'a@b.fr, c@d.fr']) expect(emailValide(faux)).toBe(false)
  })
})
