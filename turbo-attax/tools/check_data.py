"""Contrôle des données : python3 tools/check_data.py (depuis turbo-attax/)."""
import json, pathlib, sys

D = pathlib.Path(__file__).resolve().parent.parent / "data"
cards, cats, prices = (json.loads((D / f"{n}.json").read_text("utf8")) for n in ("cards", "categories", "prices"))
err = []
idx = {(y, n): (nom, cat) for y, n, nom, cat in cards}
if len(idx) != len(cards):
    err.append("numéros en double dans une même année")
known = {(c[0], c[1]) for c in cats}
err += [f"catégorie sans rareté : {y} {cat}" for y, cat in {(c[0], c[3]) for c in cards} - known]
err += [f"niveau hors 1-6 : {c}" for c in cats if c[2] not in range(1, 7)]
for p in prices:
    ref = f"{p['y']} n° {p['n']}"
    c = idx.get((p["y"], p["n"]))
    if not c or p["who"].lower() not in " ".join(c).lower():
        err.append(f"{ref} : le prix de « {p['who']} » ne correspond pas à la liste ({c})")
    if not 0 < p["lo"] <= p["hi"]:
        err.append(f"{ref} : fourchette invalide")
    if p["cur"] not in ("EUR", "USD", "GBP") or p["k"] not in ("cote", "vente", "demande"):
        err.append(f"{ref} : devise ou type inconnu")
    if not p["u"].startswith("https://"):
        err.append(f"{ref} : source manquante")
print("\n".join(err) or f"OK : {len(cards)} cartes, {len(cats)} catégories, {len(prices)} prix")
sys.exit(bool(err))
