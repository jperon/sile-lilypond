# Options : correspondance avec lyluatex

Référence : lyluatex 1.1.7 (`lyluatex.sty` pour la table des options,
`lyluatex.lua` pour la sémantique, `lyluatex.md` et `README.fr.md` pour la
documentation). Ce document inventorie **toutes** les options de lyluatex et
dit ce que sile-lilypond en fait.

Principe de tri : une option n'est retenue que si elle a un effet réel et
vérifiable dans SILE. Tout ce qui ne sert qu'à l'écosystème LaTeX/TeX (styles
de page, étiquettes, inclusion du PDF, protrusion dans la marge TeX…) est
« sans objet sous SILE » ; ce que SILE fait déjà nativement n'est pas réinventé.

## Légende

| Statut | Sens |
| --- | --- |
| **identique** | Même nom et même sémantique que lyluatex. Les notes signalent les différences de mécanique quand il y en a une. |
| **sans objet sous SILE** | N'a de sens que dans l'écosystème LaTeX/TeX, ou SILE le fait déjà nativement (raison donnée). |
| **non retenue** | Un effet serait possible sous SILE, mais l'option sort du périmètre ou n'est pas vérifiable de façon fiable (raison donnée). |

Les formes négatives (`nofragment`, `noindent`, `noragged-right`,
`norelative`, `noprotrusion`, `nofix_badly_cropped_staffgroup_brackets`) sont
des alias de la forme positive avec la valeur `false` (ou `0` pour `indent`).

## Table des options

### Insertion et sélection des systèmes/pages

| Option lyluatex | Défaut lyluatex | Statut sous SILE | Équivalent / raison |
| --- | --- | --- | --- |
| `insert` | `''` (`inline` pour `\lilypond`, `systems` sinon) | **identique** | `systems`, `inline`, `fullpage` et `bare-inline` (= `inline` + `nostaff`) sont pris en charge. |
| `fullpagealign=crop` | `crop` (défaut) | **identique** | La page LilyPond est réglée sur la géométrie SILE (page, cadre) puis insérée à l'échelle du cadre. |
| `fullpagealign=staffline` | | **non retenue** | Aligne les lignes de portée sur les marges du texte en annulant les marges LilyPond et en réglant `top-system-spacing`/`last-bottom-spacing` ; le résultat est purement visuel et n'a pas pu être vérifié de façon fiable ici. La valeur est acceptée avec un avertissement et traitée comme `crop`. |
| `fullpagestyle` | `''` | **sans objet sous SILE** | Style de page LaTeX (en-têtes/pieds) ; SILE a ses propres styles de page. |
| `print-page-number` | `false` | **identique** | Transmis au bloc `\paper` LilyPond en `fullpage`. |
| `first-page-number` | `false` (page courante) | **identique** | Idem ; la page courante est lue dans SILE. |
| `print-first-page-number` | `true` | **identique** | Idem. |

### Musique en ligne

| Option lyluatex | Défaut lyluatex | Statut sous SILE | Équivalent / raison |
| --- | --- | --- | --- |
| `hpadding` | `0.75ex` | **identique** | Espace horizontal inséré à gauche et à droite du fragment en ligne. |
| `valign` | `center` | **identique** | Alignement vertical du fragment en ligne par rapport à la ligne de base (`top`, `center`, `bottom`). |
| `voffset` | `0pt` | **identique** | Décalage vertical ajouté à l'alignement automatique. |

### Dimensions et mise en page

| Option lyluatex | Défaut lyluatex | Statut sous SILE | Équivalent / raison |
| --- | --- | --- | --- |
| `line-width` | `\linewidth` | **identique** | Défaut = largeur de ligne du cadre SILE. L'ancien nom `linewidth` reste un alias silencieux. |
| `staffsize` | `0` | **identique** | `#(set-global-staff-size N)` ; `0` = taille de police courante / 0,6. |
| `inline-staffsize` | `0` | **identique** | `0` = `staffsize` / 1,5. L'ancien nom `inlinestaffsize` reste un alias silencieux. |
| `ragged-right` | `default` | **identique** | `default` = comportement LilyPond, `true`/`false` explicites. |
| `noragged-right` | `default` | **identique** | Alias de `ragged-right=false`. |
| `indent` | `''` (`0`) | **identique** | Indentation du premier système ; un score mono-système est décalé de `-indent` pour rester aligné (comme lyluatex). |
| `noindent` | `default` | **identique** | Alias de `indent=0`. |
| `autoindent` | `true` | **non retenue** | Son rôle est de compenser la protrusion gauche mesurée sur la bbox TeX ; sous SILE les systèmes sont des images mises à l'échelle, sans protrusion mesurable séparément. L'option est acceptée sans effet. |
| `system-count` | `0` | **identique** | Transmis à `\paper` (`system-count = N`) quand > 0. |
| `quote` | `false` | **identique** | Réduit la largeur de ligne de `leftgutter + rightgutter` et décale la partition du gutter gauche. |
| `gutter` | `0.4in` | **identique** | Marge supplémentaire des partitions « citées ». |
| `leftgutter` | `''` (= `gutter`) | **identique** | Marge gauche des partitions « citées ». |
| `rightgutter` | `''` (= `gutter`) | **identique** | Marge droite des partitions « citées ». |
| `exampleindent` | `gutter` | **identique** | Alias de `gutter` (compatibilité lilypond-book). |
| `papersize` | `false` | **identique** | `fullpage` : `#(set-paper-size "…")`. |
| `paperwidth` | `\paperwidth` | **identique** | `fullpage` : largeur de la page LilyPond (défaut = cadre SILE). |
| `paperheight` | `\paperheight` | **identique** | `fullpage` : hauteur de la page LilyPond (défaut = cadre SILE). |
| `extra-top-margin` | `0` | **identique** | `fullpage` : marge supérieure ajoutée. |
| `extra-bottom-margin` | `0` | **identique** | `fullpage` : marge inférieure ajoutée. |
| `twoside` | dépend du document | **sans objet sous SILE** | La mise en page recto/verso est gérée par SILE ; en `fullpage` la page LilyPond est insérée comme image dans le cadre SILE. |
| `max-protrusion` | `\maxdimen` | **sans objet sous SILE** | Limite de protrusion des lignes de portée dans la marge TeX ; SILE insère des images mises à l'échelle du cadre, sans compensation de protrusion. |
| `max-left-protrusion` | `''` | **sans objet sous SILE** | Idem. |
| `max-right-protrusion` | `''` | **sans objet sous SILE** | Idem. |
| `protrusion` | `''` | **sans objet sous SILE** | Idem. |
| `noprotrusion` | `default` | **sans objet sous SILE** | Idem. |

### Enroulement automatique du code

| Option lyluatex | Défaut lyluatex | Statut sous SILE | Équivalent / raison |
| --- | --- | --- | --- |
| `fragment` | `''` (`true` commande/environnement, `false` fichier) | **identique** | Entoure le code de `{ }` ; désactivé automatiquement si `\book`, `\header`, `\layout`, `\paper` ou `\score` est présent. |
| `nofragment` | `default` | **identique** | Alias de `fragment=false`. |
| `relative` | `false` | **identique** | `\relative c[octaves] { … }` ; nombre positif = apostrophes, négatif = virgules ; implique `fragment`. `true` vaut `1`. |
| `norelative` | `default` | **identique** | Alias de `relative=false`. |

### Polices

| Option lyluatex | Défaut lyluatex | Statut sous SILE | Équivalent / raison |
| --- | --- | --- | --- |
| `pass-fonts` | `false` | **identique** | Transmet les familles de polices du document à LilyPond (texte, paroles, titres) via `\paper`. |
| `current-font` | police courante | **identique** | Sous SILE : `font.family` courant. |
| `current-font-as-main` | `false` | **identique** | Utilise `current-font` comme police principale (serif) de LilyPond. |
| `rmfamily` | `''` | **identique** | Famille « romain » ; défaut = police du document. |
| `sffamily` | `''` | **identique** | Famille sans empattement. SILE n'a qu'une famille courante : défaut = même police que `rmfamily`. |
| `ttfamily` | `''` | **identique** | Famille monospace ; défaut = même police que `rmfamily`. |

### Affichage de la portée

| Option lyluatex | Défaut lyluatex | Statut sous SILE | Équivalent / raison |
| --- | --- | --- | --- |
| `noclef` | `false` | **identique** | Retire `Clef_engraver`. |
| `notimesig` | `false` | **identique** | Retire `Time_signature_engraver`. |
| `nostaffsymbol` | `false` | **identique** | Retire `Staff_symbol_engraver`. |
| `notiming` | `false` | **identique** | `timing = ##f`. |
| `notime` | `false` | **identique** | Préréglage : `notimesig` + `notiming`. |
| `nostaff` | `false` | **identique** | Préréglage : `nostaffsymbol` + `notimesig` + `noclef` (garde le timing). |

### Langue

| Option lyluatex | Défaut lyluatex | Statut sous SILE | Équivalent / raison |
| --- | --- | --- | --- |
| `language` | `''` | **identique** | Langue d'entrée LilyPond (`\language "…"`). La variante MusicXML (`musicxml2ly --language`) est sans objet : conversion déléguée (voir plus bas). |

### Étiquettes

| Option lyluatex | Défaut lyluatex | Statut sous SILE | Équivalent / raison |
| --- | --- | --- | --- |
| `label` | `false` | **sans objet sous SILE** | SILE n'a pas de mécanisme `\label`/`\ref` générique ; les références croisées se font avec d'autres paquets (`indexer`, `tableofcontents`). |
| `labelprefix` | `ly_` | **sans objet sous SILE** | Idem. |

### Nom de fichier

| Option lyluatex | Défaut lyluatex | Statut sous SILE | Équivalent / raison |
| --- | --- | --- | --- |
| `printfilename` | `false` | **identique** | Affiche le nom du fichier avant la partition (pour les partitions venant d'un fichier). |

### Impression du code LilyPond

| Option lyluatex | Défaut lyluatex | Statut sous SILE | Équivalent / raison |
| --- | --- | --- | --- |
| `verbatim` | `false` | **identique** | Imprime le code LilyPond avant la partition. |
| `addversion` | `false` | **identique** | Imprime la version de LilyPond avant le code verbatim. |
| `intertext` | `''` | **identique** | Texte inséré entre le code verbatim et la partition. |

### Divers

| Option lyluatex | Défaut lyluatex | Statut sous SILE | Équivalent / raison |
| --- | --- | --- | --- |
| `includepaths` | `./` | **identique** | Chemins de recherche des fichiers de partition et des `\include` ; transmis à LilyPond par `-I`. Sous SILE, une valeur contenant des virgules s'écrit entre guillemets : `includepaths="dir1,dir2"`. |
| `program` | `lilypond` | **identique** | Exécutable LilyPond. |
| `tmpdir` | `tmp-ly` | **identique** | Répertoire du cache de compilation. |
| `ly-version` | `2.18.2` | **identique** | `\version "…"` écrit dans le code généré. Défaut sile-lilypond : aucune ligne `\version` (le préambule est écrit pour le LilyPond courant) ; une valeur explicite est écrite telle quelle. |
| `cleantmp` | `false` | **non retenue** | Nettoyage du cache en fin de document ; sans effet sur le rendu, et `rm -rf tmp-ly` suffit puisque le cache est adressé par contenu. |
| `write-headers` | `false` | **identique** | Écrit le préambule généré dans un `.ily` pour les partitions venant d'un fichier. |
| `optimize-pdf` | `false` | **sans objet sous SILE** | Optimise le PDF avant inclusion TeX ; ici les PDF LilyPond sont insérés comme images dans la sortie SILE, il n'y a pas d'inclusion PDF TeX à optimiser. |
| `debug` | `false` | **identique** | Écrit le log LilyPond dans `tmpdir` et conserve les fichiers intermédiaires. |
| `showfailed` | `false` | **identique** | En cas d'échec de LilyPond : avertir et continuer au lieu d'arrêter la compilation (pas d'encadré d'information comme en LaTeX, mais le document continue). |
| `force-compilation` | `false` | **identique** | Force la recompilation. L'ancien nom `nocache` reste un alias silencieux. |
| `fix_badly_cropped_staffgroup_brackets` | `false` | **identique** | Bricolage de `\layout` pour un bug LilyPond connu. |
| `nofix_badly_cropped_staffgroup_brackets` | `default` | **identique** | Alias de `fix_badly_cropped_staffgroup_brackets=false`. |
| `raw-pdf` | `false` | **sans objet sous SILE** | Dans lyluatex, `raw-pdf` n'est pas « compiler sans insérer » : il expose les noms de fichiers PDF bruts via `\lyscore` pour que des paquets LaTeX les enrobent eux-mêmes. sile-lilypond insère directement les images ; il n'y a pas de couche d'enrobage LaTeX équivalente. |
| `currfiledir` | interne | **sans objet sous SILE** | Renseigné par le moteur TeX pour résoudre les chemins relatifs ; SILE résout déjà les fichiers par `SILE_PATH` et le répertoire courant. |
| `clip-regions` | `''` | **non retenue** | Sélection de mesures via `-dclip-systems` : faisable (c'est une fonction de LilyPond), mais hors du périmètre de cette passe. |
| `include_after_body` | `false` | **identique** | `\include` après le code. |
| `include_before_body` | `false` | **identique** | `\include` avant le code. |
| `include_footer` | `false` | **identique** | `\include` en fin de fichier. |
| `include_header` | `false` | **identique** | `\include` dans le préambule. |

### Options MusicXML

Toutes ces options ne concernent que `\musicxmlfile` et sont passées à
`musicxml2ly` par lyluatex. sile-lilypond délègue la conversion à scoretk (ou
aux convertisseurs LilyPond avec `converter=lilypond`) : elles sont donc sans
objet ici, sauf `language`, qui est par ailleurs implémentée comme langue
d'entrée LilyPond.

| Option lyluatex | Défaut lyluatex | Statut sous SILE | Équivalent / raison |
| --- | --- | --- | --- |
| `xml2ly` | `musicxml2ly` | **sans objet sous SILE** | Le convertisseur se choisit avec l'option `converter` de sile-lilypond, pas avec `xml2ly`. |
| `absolute` | `false` | **sans objet sous SILE** | Commutateur de `musicxml2ly` ; conversion déléguée. (Pour désactiver `relative`, utiliser `norelative`.) |
| `language` | `false` | **sans objet sous SILE** (MusicXML) | Commutateur de `musicxml2ly` ; conversion déléguée. La langue d'entrée LilyPond, elle, est implémentée. |
| `lxml` | `false` | **sans objet sous SILE** | Commutateur de `musicxml2ly` ; conversion déléguée. |
| `no-articulation-directions` | `true` | **sans objet sous SILE** | Idem. |
| `no-beaming` | `true` | **sans objet sous SILE** | Idem. |
| `no-page-layout` | `true` | **sans objet sous SILE** | Idem. |
| `no-rest-positions` | `true` | **sans objet sous SILE** | Idem. |
| `verbose` | `false` | **sans objet sous SILE** | Idem. |

## Options propres à sile-lilypond

Ces options n'existent pas dans lyluatex ; elles restent et sont documentées à
part.

| Option | Défaut | Effet |
| --- | --- | --- |
| `converter` | `scoretk` | Convertisseur des formats non LilyPond : `scoretk`, son chemin, ou `lilypond` (abc2ly/musicxml2ly/midi2ly). |
| `format` | `auto` | Format d'entrée de `\musicfile` et des blocs `raw` texte : `abc`, `mei`, `musicxml`, `mxl`, `midi`, `mscz`, `mscx`, `ly`. Local uniquement (dépend du fichier). |
| `systemspacing` | `12pt` | Espace vertical entre systèmes pour `insert=systems`. |
| `inline` | `false` | Raccourci : `insert=inline`. |
| `fullpage` | `false` | Raccourci : `insert=fullpage`. |

## Anciens noms conservés en alias silencieux

| Ancien nom | Nouveau nom |
| --- | --- |
| `linewidth` | `line-width` |
| `inlinestaffsize` | `inline-staffsize` |
| `nocache` | `force-compilation` |

## Commandes

| lyluatex | sile-lilypond |
| --- | --- |
| `\lily[options]{code}` | `\lilypond[options]{code}` et son alias `\lily[options]{code}` |
| `\begin{ly}…\end{ly}` | `\begin{lilypond}…\end{lilypond}` (et `\begin{lily}`) |
| `\lilypondfile[options]{fichier}` | `\lilypondfile[options]{fichier}` |
| `\includely[options]{fichier}` | `\lilypondfile`, et son alias `\includely` |
| `\musicxmlfile[options]{fichier}` | `\musicfile[options]{fichier}` (tous formats via scoretk) |
| Options du paquet / `\setluaoption{ly}{clé}{valeur}` | `\lilypondsetup[clé=valeur]` et son alias `\lysetup[clé=valeur]`, ou `\set[parameter=lilypond.clé,value=valeur]` |
