// =====================================================================
//  Rangement A4 à tiroirs avec porte-étiquettes
//  Prévu pour la Bambu Lab H2C (volume utile ~305 x 320 x 320 mm)
//  Unités : mm.  Ouvrir dans OpenSCAD, changer les paramètres,
//  puis F6 + "Exporter en STL" pour régénérer une pièce.
// =====================================================================

/* [Pièce à générer] */
partie = "apercu"; // [apercu, caisson, tiroir, etiquette]

/* [Configuration] */
nb_tiroirs      = 4;      // nombre de tiroirs dans le caisson
hauteur_tiroir  = 50;     // hauteur des parois d'un tiroir (≈ 400 feuilles)
texte_etiquette = "MATHS";
taille_texte    = 8;

/* [Papier] */
largeur_utile    = 222;   // intérieur du tiroir (A4 = 210)
profondeur_utile = 302;   // intérieur du tiroir (A4 = 297)

/* [Tiroir] */
ep_paroi_t = 1.6;         // parois latérales et arrière
ep_fond_t  = 1.2;         // fond
ep_facade  = 3;           // façade

/* [Caisson] */
ep_caisson = 2.0;
jeu_lat    = 0.6;         // jeu de chaque côté du tiroir
jeu_vert   = 1.5;         // jeu au-dessus du tiroir
jeu_fond   = 1.0;         // jeu derrière le tiroir
rail_l     = 4;           // largeur des glissières
rail_e     = 2.4;         // épaisseur des glissières
ajours     = true;        // losanges décoratifs sur les côtés (économise du filament)

/* [Porte-étiquette] */
etiq_l     = 80;          // largeur de l'étiquette glissée dedans
etiq_h     = 25;          // hauteur de l'étiquette
etiq_jeu   = 1.2;         // épaisseur de la fente (carton / étiquette imprimée)
etiq_levre = 1.2;
etiq_bord  = 4;
etiq_z     = 6;           // hauteur du bas du porte-étiquette
etiq_barre = 3;

/* [Poignée] */
encoche_l = 60;
encoche_p = 14;

$fn = 64;

// ---------- dimensions dérivées ----------
tiroir_L = largeur_utile + 2*ep_paroi_t;
tiroir_P = profondeur_utile + ep_paroi_t;        // profondeur derrière la façade
int_L    = tiroir_L + 2*jeu_lat;
ext_L    = int_L + 2*ep_caisson;
int_P    = tiroir_P + jeu_fond;
ext_P    = int_P + ep_caisson;
empl_h   = hauteur_tiroir + jeu_vert;            // hauteur d'un emplacement
pas      = empl_h + rail_e;
int_H    = nb_tiroirs*empl_h + (nb_tiroirs-1)*rail_e;
ext_H    = int_H + 2*ep_caisson;
facade_L = ext_L - 1;
facade_H = pas - 1;
etiq_p   = etiq_jeu + etiq_levre;                // saillie du porte-étiquette

function plancher(i) = ep_caisson + i*pas;

echo(str("Caisson : ", ext_L, " x ", ext_P, " x ", ext_H, " mm (L x P x H)"));
echo(str("Tiroir  : ", facade_L, " x ", ep_facade + tiroir_P + etiq_p, " x ", facade_H, " mm"));

// =====================================================================
//  CAISSON  (repère d'utilisation : x = largeur, y = profondeur, z = hauteur)
// =====================================================================
module caisson() {
    difference() {
        union() {
            difference() {
                translate([-ext_L/2, 0, 0]) cube([ext_L, ext_P, ext_H]);
                translate([-int_L/2, -1, ep_caisson]) cube([int_L, int_P + 1, int_H]);
            }
            // glissières
            if (nb_tiroirs > 1)
                for (i = [1 : nb_tiroirs - 1], s = [-1, 1])
                    translate([s > 0 ? int_L/2 - rail_l : -int_L/2 - 0.01,
                               0, plancher(i) - rail_e])
                        cube([rail_l + 0.01, int_P + 0.01, rail_e]);
        }
        // dos ajouré (cadre de 20 mm)
        translate([0, int_P - 1, ext_H/2]) rotate([-90, 0, 0])
            linear_extrude(ep_caisson + 2)
                offset(r = 10) square([int_L - 60, int_H - 60], center = true);
        // losanges sur les côtés (autoportants : bords à 45° une fois imprimé debout)
        if (ajours) {
            d   = empl_h - 16;                 // diagonale du losange
            esp = d + 8;
            n   = floor((int_P - 50 - d) / esp) + 1;
            y0  = (int_P - (n - 1)*esp) / 2;
            for (i = [0 : nb_tiroirs - 1], k = [0 : n - 1])
                translate([0, y0 + k*esp, plancher(i) + empl_h/2])
                    rotate([45, 0, 0])
                        cube([ext_L + 2, d/sqrt(2), d/sqrt(2)], center = true);
        }
    }
}

// =====================================================================
//  TIROIR  (déjà dans le bon sens d'impression : fond sur le plateau)
//  y = 0 : face avant de la façade
// =====================================================================
module encoche() {
    r = 8;
    translate([0, ep_facade + 1, 0]) rotate([90, 0, 0])
        linear_extrude(ep_facade + 10)
            hull() {
                for (s = [-1, 1])
                    translate([s*(encoche_l/2 - r), facade_H - encoche_p + r]) circle(r);
                translate([-encoche_l/2, facade_H - encoche_p + r]) square([encoche_l, encoche_p]);
            }
}

module porte_etiquette() {
    L = etiq_l + 2*etiq_bord;
    zb = etiq_z + etiq_barre;               // l'étiquette repose ici
    // barre basse, chanfrein 45° dessous => pas de support
    hull() {
        translate([-L/2, -0.01, etiq_z - etiq_p]) cube([L, 0.02, etiq_p + etiq_barre]);
        translate([-L/2, -etiq_p, etiq_z]) cube([L, etiq_p, etiq_barre]);
    }
    // montants latéraux avec lèvre qui retient l'étiquette
    for (s = [-1, 1]) mirror([s < 0 ? 1 : 0, 0, 0]) {
        translate([etiq_l/2, -etiq_p, zb - 0.01]) cube([etiq_bord, etiq_p + 0.01, etiq_h + 0.01]);
        translate([etiq_l/2 - 3, -etiq_p, zb - 0.01]) cube([3.01, etiq_levre, etiq_h + 0.01]);
    }
}

module tiroir() {
    difference() {
        union() {
            translate([-tiroir_L/2, ep_facade - 0.01, 0]) cube([tiroir_L, tiroir_P + 0.01, hauteur_tiroir]);
            translate([-facade_L/2, 0, 0]) cube([facade_L, ep_facade, facade_H]);
        }
        translate([-largeur_utile/2, ep_facade, ep_fond_t])
            cube([largeur_utile, profondeur_utile, hauteur_tiroir + 5]);
        encoche();
    }
    porte_etiquette();
}

// =====================================================================
//  ÉTIQUETTE  (à imprimer à plat ; changer de couleur à 0,8 mm pour le texte)
// =====================================================================
module etiquette(txt = texte_etiquette) {
    w = etiq_l - 0.8;
    h = etiq_h - 0.5;
    translate([-w/2, -h/2, 0]) cube([w, h, 0.8]);
    translate([0, 0, 0.79])
        linear_extrude(0.6)
            resize([min(66, len(txt)*taille_texte*0.75), 0], auto = [false, true])
                text(txt, size = taille_texte, font = "Liberation Sans:style=Bold",
                     halign = "center", valign = "center");
}

// =====================================================================
//  SORTIE
// =====================================================================
if (partie == "caisson") {
    // imprimé debout sur le dos, ouvertures vers le haut : aucun support
    translate([0, -ext_H/2, ext_P]) rotate([-90, 0, 0]) caisson();
} else if (partie == "tiroir") {
    translate([0, -(ep_facade + tiroir_P)/2, 0]) tiroir();
} else if (partie == "etiquette") {
    etiquette();
} else {
    color("WhiteSmoke") caisson();
    for (i = [0 : nb_tiroirs - 1])
        translate([0, -ep_facade - (i == 1 ? 140 : 0), plancher(i)]) {
            color(i % 2 ? "SteelBlue" : "LightSteelBlue") tiroir();
            color("Gold") translate([0, -0.05, etiq_z + etiq_barre + (etiq_h - 0.5)/2])
                rotate([90, 0, 0]) etiquette(["À TRIER", "MATHS", "ESPAGNOL", "DIVERS"][i % 4]);
        }
}
