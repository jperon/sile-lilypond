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
| **identique** | Même nom et même sémantique que lyluatex, déjà en place. |
| **à implémenter** | A un effet réel sous SILE ; prévue dans cette passe. |
| **sans objet sous SILE** | N'a de sens que dans l'écosystème LaTeX/TeX, ou SILE le fait déjà nativement (raison donnée). |
| **non retenue** | Un effet serait possible sous SILE, mais l'option sort du périmètre de cette passe (raison donnée). |

Les formes négatives (`nofragment`, `noindent`, `noragged-right`,
`norelative`, `noprotrusion`, `nofix_badly_cropped_staffgroup_brackets`) sont
des alias de la forme positive avec la valeur `false` (ou `0` pour `indent`).

## Table des options

### Insertion et sélection des systèmes/pages

| Option lyluatex | Défaut lyluatex | Statut sous SILE | Équivalent / raison |
| --- | --- | --- | --- |
| `insert` | `''` (`inline` pour `\lilypond`, `systems` sinon) | **à implémenter** | `systems`, `inline` et `fullpage` existent déjà ; ajouter `bare-inline` (= `inline` + `nostaff`). |
| `fullpagealign=crop` | `crop` (défaut) | **à implémenter** | La page LilyPond est réglée sur la géométrie SILE (page, cadre, marges) puis insérée à l'échelle du cadre ; vérifiable par la géométrie du `.ly` généré et la taille de page du PDF. |
| `fullpagealign=staffline` | | **non retenue** | Aligne les lignes de portée sur les marges du texte en annulant les marges LilyPond et en réglant `top-system-spacing`/`last-bottom-spacing` ; le résultat est purement visuel et je ne peux pas le vérifier de façon fiable dans cette passe. |
| `fullpagestyle` | `''` | **sans objet sous SILE** | Style de page LaTeX (en-têtes/pieds) ; SILE a ses propres styles de page. |
| `print-page-number` | `false` | **à implémenter** | Transmis au bloc `\paper` LilyPond en `fullpage` ; vérifiable dans le `.ly` généré et le PDF. |
| `first-page-number` | `false` (page courante) | **à implémenter** | Idem ; la page courante est lue dans SILE. |
| `print-first-page-number` | `true` | **à implémenter** | Idem. |

### Musique en ligne

| Option lyluatex | Défaut lyluatex | Statut sous SILE | Équivalent / raison |
| --- | --- | --- | --- |
| `hpadding` | `0.75ex` | **à implémenter** | Espace horizontal inséré à gauche et à droite du fragment en ligne ; vérifiable par la largeur de la boîte et la position du texte dans le PDF. |
| `valign` | `center` | **à implémenter** | Alignement vertical du fragment en ligne par rapport à la ligne de base (`top`, `center`, `bottom`) ; vérifiable dans le PDF (position verticale de l'image). |
| `voffset` | `0pt` | **à implémenter** | Décalage vertical ajouté à l'alignement automatique ; vérifiable dans le PDF. |

### Dimensions et mise en page

| Option lyluatex | Défaut lyluatex | Statut sous SILE | Équivalent / raison |
| --- | --- | --- | --- |
| `line-width` | `\linewidth` | **à implémenter** | Renommage de `linewidth` (ancien nom conservé en alias silencieux) ; défaut = largeur de ligne du cadre SILE. |
| `staffsize` | `0` | **identique** | Déjà `#(set-global-staff-size N)` ; `0` = taille de police courante / 0,6. |
| `inline-staffsize` | `0` | **à implémenter** | Renommage de `inlinestaffsize` ; `0` = `staffsize` / 1,5. |
| `ragged-right` | `default` | **à implémenter** | Aujourd'hui `ragged-right = ##t` est codé en dur ; suivre la sémantique lyluatex (`default` = comportement LilyPond, `true`/`false` explicites). |
| `noragged-right` | `default` | **à implémenter** | Alias de `ragged-right=false`. |
| `indent` | `''` (`0`) | **à implémenter** | Indentation du premier système. |
| `noindent` | `default` | **à implémenter** | Alias de `indent=0`. |
| `autoindent` | `true` | **à implémenter (partiel)** | Ajuste ou annule l'indentation selon la sélection de systèmes. La compensation de protrusion (mesure de la bbox TeX) n'a pas d'équivalent sous SILE : les systèmes sont des images mises à l'échelle. |
| `system-count` | `0` | **à implémenter** | Transmis à `\paper` (`system-count = N`) quand > 0. |
| `quote` | `false` | **à implémenter** | Réduit la largeur de ligne de `leftgutter + rightgutter` et décale la partition (compatibilité lilypond-book). |
| `gutter` | `0.4in` | **à implémenter** | Marge supplémentaire des partitions « citées ». |
| `leftgutter` | `''` (= `gutter`) | **à implémenter** | Marge gauche des partitions « citées ». |
| `rightgutter` | `''` (= `gutter`) | **à implémenter** | Marge droite des partitions « citées ». |
| `exampleindent` | `gutter` | **à implémenter** | Alias de `gutter` (compatibilité lilypond-book). |
| `papersize` | `false` | **à implémenter** | `fullpage` : `#(set-paper-size "…")` ; par défaut, dimensions de la page SILE. |
| `paperwidth` | `\paperwidth` | **à implémenter** | `fullpage` : largeur de la page LilyPond (défaut = page SILE). |
| `paperheight` | `\paperheight` | **à implémenter** | `fullpage` : hauteur de la page LilyPond (défaut = page SILE). |
| `extra-top-margin` | `0` | **à implémenter** | `fullpage` : marge supérieure ajoutée. |
| `extra-bottom-margin` | `0` | **à implémenter** | `fullpage` : marge inférieure ajoutée. |
| `twoside` | dépend du document | **sans objet sous SILE** | La mise en page recto/verso est gérée par SILE ; en `fullpage` la page LilyPond est insérée comme image dans le cadre SILE. |
| `max-protrusion` | `\maxdimen` | **sans objet sous SILE** | Limite de protrusion des lignes de portée dans la marge TeX ; SILE insère des images mises à l'échelle du cadre, sans compensation de protrusion. |
| `max-left-protrusion` | `''` | **sans objet sous SILE** | Idem. |
| `max-right-protrusion` | `''` | **sans objet sous SILE** | Idem. |
| `protrusion` | `''` | **sans objet sous SILE** | Idem. |
| `noprotrusion` | `default` | **sans objet sous SILE** | Idem. |

### Enroulement automatique du code

| Option lyluatex | Défaut lyluatex | Statut sous SILE | Équivalent / raison |
| --- | --- | --- | --- |
| `fragment` | `''` (`true` commande/environnement, `false` fichier) | **à implémenter** | Entoure le code de `{ }` ; désactivé automatiquement si `\book`, `\header`, `\layout`, `\paper` ou `\score` est présent. |
| `nofragment` | `default` | **à implémenter** | Alias de `fragment=false`. |
| `relative` | `false` | **à implémenter** | `\relative c[octaves] { … }` ; nombre positif = apostrophes, négatif = virgules ; implique `fragment`. |
| `norelative` | `default` | **à implémenter** | Alias de `relative=false`. |

### Polices

| Option lyluatex | Défaut lyluatex | Statut sous SILE | Équivalent / raison |
| --- | --- | --- | --- |
| `pass-fonts` | `false` | **à implémenter** | Transmet les familles de polices du document à LilyPond (texte, paroles, titres) via `\paper`. |
| `current-font` | police courante | **à implémenter** | Sous SILE : `font.family` courant. |
| `current-font-as-main` | `false` | **à implémenter** | Utilise `current-font` comme police principale (serif) de LilyPond. |
| `rmfamily` | `''` | **à implémenter** | Famille « romain » ; défaut = police du document. |
| `sffamily` | `''` | **à implémenter** | Famille sans empattement. SILE n'a qu'une famille courante : défaut = même police que `rmfamily`. |
| `ttfamily` | `''` | **à implémenter** | Famille monospace ; défaut = même police que `rmfamily`. |

### Affichage de la portée

| Option lyluatex | Défaut lyluatex | Statut sous SILE | Équivalent / raison |
| --- | --- | --- | --- |
| `noclef` | `false` | **à implémenter** | Retire `Clef_engraver`. |
| `notimesig` | `false` | **à implémenter** | Retire `Time_signature_engraver`. |
| `nostaffsymbol` | `false` | **à implémenter** | Retire `Staff_symbol_engraver`. |
| `notiming` | `false` | **à implémenter** | `timing = ##f`. |
| `notime` | `false` | **à implémenter** | Préréglage : `notimesig` + `notiming`. |
| `nostaff` | `false` | **à implémenter** | Préréglage : `nostaffsymbol` + `notimesig` + `noclef` (garde le timing). |

### Langue

| Option lyluatex | Défaut lyluatex | Statut sous SILE | Équivalent / raison |
| --- | --- | --- | --- |
| `language` | `''` | **à implémenter** | Langue d'entrée LilyPond (`\language "…"`). La variante MusicXML (`musicxml2ly --language`) est sans objet : conversion déléguée (voir plus bas). |

### Étiquettes

| Option lyluatex | Défaut lyluatex | Statut sous SILE | Équivalent / raison |
| --- | --- | --- | --- |
| `label` | `false` | **sans objet sous SILE** | SILE n'a pas de mécanisme `\label`/`\ref` générique ; les références croisées se font avec d'autres paquets (`indexer`, `tableofcontents`). |
| `labelprefix` | `ly_` | **sans objet sous SILE** | Idem. |

### Nom de fichier

| Option lyluatex | Défaut lyluatex | Statut sous SILE | Équivalent / raison |
| --- | --- | --- | --- |
| `printfilename` | `false` | **à implémenter** | Affiche le nom du fichier avant la partition (pour les partitions venant d'un fichier). |

### Impression du code LilyPond

| Option lyluatex | Défaut lyluatex | Statut sous SILE | Équivalent / raison |
| --- | --- | --- | --- |
| `verbatim` | `false` | **à implémenter** | Imprime le code LilyPond avant la partition. |
| `addversion` | `false` | **à implémenter** | Imprime la version de LilyPond avant le code verbatim. |
| `intertext` | `''` | **à implémenter** | Texte inséré entre le code verbatim et la partition. |

### Divers

| Option lyluatex | Défaut lyluatex | Statut sous SILE | Équivalent / raison |
| --- | --- | --- | --- |
| `includepaths` | `./` | **à implémenter** | Chemins de recherche des fichiers de partition et des `\include` ; transmis à LilyPond par `-I`. |
| `program` | `lilypond` | **identique** | Exécutable LilyPond. |
| `tmpdir` | `tmp-ly` | **identique** | Répertoire du cache de compilation. |
| `ly-version` | `2.18.2` | **à implémenter** | `\version "…"` écrit dans le code généré. Défaut sile-lilypond : aucune ligne `\version` (le préambule est écrit pour le LilyPond courant) ; une valeur explicite est écrite telle quelle. |
| `cleantmp` | `false` | **non retenue** | Nettoyage du cache en fin de document ; sans effet sur le rendu, et `rm -rf tmp-ly` suffit puisque le cache est adressé par contenu. |
| `write-headers` | `false` | **à implémenter** | Écrit le préambule généré dans un `.ily` pour les partitions venant d'un fichier. |
| `optimize-pdf` | `false` | **sans objet sous SILE** | Optimise le PDF avant inclusion TeX ; ici les PDF LilyPond sont insérés comme images dans la sortie SILE, il n'y a pas d'inclusion PDF TeX à optimiser. |
| `debug` | `false` | **à implémenter** | Conserve les fichiers intermédiaires et écrit le log LilyPond. |
| `showfailed` | `false` | **à implémenter** | En cas d'échec de LilyPond : avertir et continuer au lieu d'arrêter la compilation. |
| `force-compilation` | `false` | **à implémenter** | Force la recompilation ; renommage de `nocache` (ancien nom conservé en alias silencieux). |
| `fix_badly_cropped_staffgroup_brackets` | `false` | **à implémenter** | Bricolage de `\layout` pour un bug LilyPond connu. |
| `nofix_badly_cropped_staffgroup_brackets` | `default` | **à implémenter** | Alias de `fix_badly_cropped_staffgroup_brackets=false`. |
| `raw-pdf` | `false` | **sans objet sous SILE** | Dans lyluatex, `raw-pdf` n'est pas « compiler sans insérer » : il expose les noms de fichiers PDF bruts via `\lyscore` pour que des paquets LaTeX les enrobent eux-mêmes. sile-lilypond insère directement les images ; il n'y a pas de couche d'enrobage LaTeX équivalente. |
| `currfiledir` | interne | **sans objet sous SILE** | Renseigné par le moteur TeX pour résoudre les chemins relatifs ; SILE résout déjà les fichiers par `SILE_PATH` et le répertoire courant. |
| `clip-regions` | `''` | **non retenue** | Sélection de mesures via `-dclip-systems` : faisable (c'est une fonction de LilyPond), mais hors du périmètre de cette passe. |
| `include_after_body` | `false` | **à implémenter** | `\include` après le code. |
| `include_before_body` | `false` | **à implémenter** | `\include` avant le code. |
| `include_footer` | `false` | **à implémenter** | `\include` en fin de fichier. |
| `include_header` | `false` | **à implémenter** | `\include` dans le préambule. |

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
| `\lily[options]{code}` | `\lilypond[options]{code}` (alias `\lily` à ajouter) |
| `\begin{ly}…\end{ly}` | `\begin{lilypond}…\end{lilypond}` |
| `\lilypondfile[options]{fichier}` | `\lilypondfile[options]{fichier}` |
| `\includely[options]{fichier}` | `\lilypondfile` (alias `\includely` à ajouter) |
| `\musicxmlfile[options]{fichier}` | `\musicfile[options]{fichier}` (tous formats via scoretk) |
| Options du paquet / `\setluaoption{ly}{clé}{valeur}` | `\lilypondsetup[clé=valeur]` (alias `\lysetup` à ajouter) ou `\set[parameter=lilypond.clé,value=valeur]` |
