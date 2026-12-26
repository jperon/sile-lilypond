# sile-lilypond

Un paquet [SILE](https://sile-typesetter.org/) pour insérer de la musique
[LilyPond](https://lilypond.org/) dans un document, dans l'esprit de
`lyluatex` pour LuaLaTeX — mais **sans aucune dépendance à TeX, LaTeX ou
TeX Live**. Seuls SILE et LilyPond (et éventuellement `gs`, utilisé en
interne par LilyPond) sont nécessaires ; les autres formats de musique
(ABC, MEI, MusicXML, MIDI, MuseScore) demandent en plus `scoretk`.

Testé avec SILE 0.15.13 (LuaJIT) et LilyPond 2.27.

## Installation

Le paquet se charge avec :

```
\use[module=packages.lilypond]
```

SILE doit pouvoir trouver le dossier `packages/lilypond/`. Le plus simple
est de pointer `SILE_PATH` vers la racine de ce dépôt :

```
SILE_PATH=/chemin/vers/sile-lilypond sile mon-document.sil
```

ou, pour une installation durable, de copier `packages/lilypond` dans un
répertoire de votre choix (par exemple `~/.local/share/sile/packages/`)
et d'ajouter ce répertoire à `SILE_PATH` :

```
mkdir -p ~/.local/share/sile/packages
cp -r packages/lilypond ~/.local/share/sile/packages/
export SILE_PATH=~/.local/share/sile
```

### Avec Nix

Le dépôt fournit un flake (`flake.nix`) : un paquet qui installe le module
sous `share/sile/packages/lilypond`, un wrapper `sile` qui règle
`SILE_PATH` et met `lilypond` dans le `PATH`, et un environnement de
développement.

```
# exécuter SILE avec le paquet, sans installation
nix run . -- examples/demo.sil

# installer le wrapper dans le profil de l'utilisateur
nix profile install .#default

# construire puis utiliser le résultat directement
nix build .#default
./result/bin/sile examples/demo.sil

# environnement de développement (sile, lilypond, scoretk, poppler-utils)
nix develop
```

`nix flake check` compile `examples/demo.sil` dans le bac à sable et vérifie
que le PDF produit n'est pas vide.

## Commandes

```
\lilypond[options]{code}          % alias : \lily
\begin[options]{lilypond}
  code
\end{lilypond}
\lilypondfile[options]{chemin/vers/fichier.ly}   % alias : \includely
\musicfile[options]{chemin/vers/fichier.abc}
\abc{code ABC}
\lilypondsetup[options]           % alias : \lysetup
```

- `\lilypond{...}` insère un court fragment, en ligne par défaut (comme
  `\lilypond` de lyluatex). `inline=false` ou `insert=systems` force
  l'insertion en bloc.
- `\begin{lilypond}...\end{lilypond}` insère un bloc, découpé en systèmes
  (voir plus bas).
- `\lilypondfile{...}` lit le code dans un fichier LilyPond.
- `\lilypondsetup[...]` change les réglages globaux (voir la liste des
  options ci-dessous).

Les noms de commandes de lyluatex sont acceptés : `\lily` (comme
`\lilypond`), `\includely` (comme `\lilypondfile`) et `\lysetup` (comme
`\lilypondsetup`).

`fullpage=true` est le mode le plus direct : le code est passé à LilyPond
presque tel quel, avec un bloc `\paper` réglé sur la géométrie de la page SILE
(et les options `papersize`, `paperwidth`, `print-page-number`, etc.). Un
fichier complet (contenant un bloc `\score` ou `\book`) reçoit lui aussi le
préambule, la taille de portée et le bloc `\paper` (largeur de ligne = largeur
du cadre, indentation) : il est donc gravé à la largeur du cadre, pas à une
largeur A4 par défaut. Un bloc `\paper` présent dans le fichier utilisateur,
placé après, garde la priorité : s'il redéfinit `line-width` ou `paper-width`,
c'est lui qui l'emporte (comportement voulu de LilyPond). Pour un fichier
contenant un bloc `\book`, l'en-tête `tagline` n'est pas injecté.

## Insertion

Chaque partition est compilée en **un PDF par système** (comme
`lilypond-book`), puis chaque système est inséré comme une boîte verticale
séparée : SILE peut donc couper la page entre deux systèmes. L'espace
vertical entre systèmes est réglé par `systemspacing` (défaut `12pt`).

Modes (`insert`) :

- `systems` (défaut pour `\begin{lilypond}` et `\lilypondfile`) : un
  système par boîte, avec `systemspacing` entre les systèmes.
- `inline` (défaut pour `\lilypond`) : seul le premier système est inséré
  dans la ligne courante, sans saut de paragraphe (comme lyluatex, qui
  avertit si la partition en a plusieurs).
- `bare-inline` : comme `inline`, avec `nostaff` (pas de lignes de portée,
  de clé ni de métrique).
- `fullpage` : la partition est mise en page par LilyPond (pages entières)
  et chaque page est insérée sur une page du document, mise à l'échelle
  pour tenir dans le cadre.

## Options

Les options se donnent entre crochets, avec `=valeur` (SILE 0.15 ne
transmet pas le contenu après une option nue : écrire `inline=true`, pas
`inline`). Elles écrasent les réglages globaux du même nom. L'interface suit
celle de lyluatex : mêmes noms, même sémantique. Les anciens noms de
sile-lilypond (`linewidth`, `inlinestaffsize`, `nocache`) restent des alias
silencieux, ainsi que les formes négatives de lyluatex (`nofragment`,
`noindent`, `noragged-right`, `norelative`).

Les réglages globaux se changent avec `\lilypondsetup[...]` (alias
`\lysetup`) ou `\set[parameter=lilypond.<option>,value=...]`, sous les noms
`lilypond.staffsize`, `lilypond.line-width`, etc. La table complète des
options de lyluatex (y compris celles qui sont sans objet sous SILE) est
dans `docs/options.md`.

### Insertion et sélection

| Option | Défaut | Effet |
| --- | --- | --- |
| `insert` | `systems` (`inline` pour `\lilypond`) | `systems`, `inline`, `bare-inline` (= `inline` + `nostaff`) ou `fullpage` |
| `print-only` | | systèmes (ou pages en `fullpage`) à imprimer : `2`, `2-5`, `5-2`, `2-`, liste `"1,3-5"` |
| `do-not-print` | | systèmes/pages à retirer, même syntaxe |
| `fullpagealign` | `crop` | `crop` ; `staffline` n'est pas implémentée (avertissement) |

### Musique en ligne

| Option | Défaut | Effet |
| --- | --- | --- |
| `hpadding` | `0.75ex` | espace horizontal à gauche et à droite du fragment |
| `valign` | `center` | alignement vertical : `top`, `center` ou `bottom` |
| `voffset` | `0pt` | décalage vertical ajouté à l'alignement |

### Dimensions et mise en page

| Option | Défaut | Effet |
| --- | --- | --- |
| `staffsize` | `0` | taille de portée (`#(set-global-staff-size N)`) ; `0` = taille de police courante / 0.6 |
| `inline-staffsize` | `0` | taille de portée des fragments en ligne ; `0` = `staffsize` / 1.5 |
| `line-width` | largeur du cadre | largeur de ligne passée à LilyPond (ancien nom : `linewidth`) |
| `indent` | `0pt` | indentation du premier système (`noindent` = `0pt`) |
| `ragged-right` | `default` | `default` (comportement LilyPond), `true` ou `false` (`noragged-right` = `false`) |
| `system-count` | `0` | force LilyPond à produire N systèmes |
| `quote` | `false` | réduit la largeur de `gutter` de chaque côté et décale la partition |
| `gutter` | `0.4in` | marge des partitions « citées » (`exampleindent` est un alias) |
| `leftgutter`, `rightgutter` | `gutter` | marges gauche/droite des partitions « citées » |
| `papersize` | page SILE | `fullpage` : taille de papier LilyPond (nom LilyPond, p. ex. `a5`) |
| `paperwidth`, `paperheight` | cadre SILE | `fullpage` : dimensions de la page LilyPond |
| `extra-top-margin`, `extra-bottom-margin` | `0pt` | `fullpage` : marges supplémentaires |
| `print-page-number` | `false` | `fullpage` : numéros de page imprimés par LilyPond |
| `first-page-number` | page courante | `fullpage` : premier numéro de page |
| `print-first-page-number` | `true` | `fullpage` : numéro sur la première page |

`autoindent` (compensation de protrusion) est acceptée mais sans effet :
sous SILE, les systèmes sont des images mises à l'échelle, sans protrusion
mesurable séparément.

### Enroulement du code

| Option | Défaut | Effet |
| --- | --- | --- |
| `fragment` | `true` (commande/environnement), `false` (fichier) | entoure le code de `{ }` (`nofragment` = `false`) |
| `relative` | `false` | `\relative c[octaves] { … }` ; `true` = `1`, nombre positif = apostrophes, négatif = virgules (`norelative` = `false`) |

Un bloc `\book`, `\header`, `\layout`, `\paper` ou `\score` dans le code
désactive automatiquement `fragment` et `relative`.

### Polices

| Option | Défaut | Effet |
| --- | --- | --- |
| `pass-fonts` | `false` | transmet les polices du document à LilyPond (texte, paroles, titres) |
| `current-font` | police courante | famille utilisée comme police courante |
| `current-font-as-main` | `false` | utilise `current-font` comme police principale (serif) |
| `rmfamily`, `sffamily`, `ttfamily` | police du document | familles romain, sans empattement, monospace passées à LilyPond |

Sous SILE il n'y a qu'une famille courante : par défaut, les trois familles
LilyPond reçoivent la police du document. Donner l'une de ces options active
implicitement `pass-fonts`.

### Affichage de la portée

| Option | Défaut | Effet |
| --- | --- | --- |
| `noclef` | `false` | pas de clé |
| `notimesig` | `false` | pas de mesure (chiffre de métrique) |
| `nostaffsymbol` | `false` | pas de lignes de portée |
| `notiming` | `false` | pas de gestion du rythme (`timing = ##f`) |
| `notime` | `false` | préréglage : `notimesig` + `notiming` |
| `nostaff` | `false` | préréglage : `nostaffsymbol` + `notimesig` + `noclef` |

### Langue

| Option | Défaut | Effet |
| --- | --- | --- |
| `language` | | langue d'entrée LilyPond, p. ex. `français` (`\language "…"`) |

### Code LilyPond imprimé

| Option | Défaut | Effet |
| --- | --- | --- |
| `verbatim` | `false` | imprime le code LilyPond avant la partition |
| `addversion` | `false` | imprime la version de LilyPond avant le code |
| `intertext` | | texte entre le code imprimé et la partition |
| `printfilename` | `false` | imprime le nom du fichier avant la partition |

### Divers

| Option | Défaut | Effet |
| --- | --- | --- |
| `program` | `lilypond` | exécutable LilyPond |
| `tmpdir` | `tmp-ly` | répertoire du cache de compilation |
| `includepaths` | `./` | chemins de recherche des fichiers et des `\include` (transmis à LilyPond ; `"dir1,dir2"` entre guillemets) |
| `force-compilation` | `false` | force la recompilation (ancien nom : `nocache`) |
| `ly-version` | | ligne `\version "…"` écrite dans le code généré |
| `write-headers` | | écrit le préambule généré dans un `.ily` (partitions venant d'un fichier) |
| `debug` | `false` | écrit le log LilyPond et garde les fichiers intermédiaires |
| `showfailed` | `false` | avertit et continue si LilyPond échoue, au lieu d'arrêter |
| `include_before_body`, `include_after_body`, `include_header`, `include_footer` | | fichiers LilyPond inclus autour du code |
| `fix_badly_cropped_staffgroup_brackets` | `false` | contourne un bug LilyPond de crochet de portée |

### Options propres à sile-lilypond

| Option | Défaut | Effet |
| --- | --- | --- |
| `converter` | `scoretk` | convertisseur des autres formats : `scoretk`, son chemin, ou `lilypond` |
| `format` | `auto` | format d'entrée de `\musicfile` / des blocs `raw` texte (`abc`, `mei`, `musicxml`, `mxl`, `midi`, `mscz`, `mscx`, `ly`) |
| `systemspacing` | `12pt` | espace vertical entre systèmes |
| `inline` | `false` | raccourci : `insert=inline` |
| `fullpage` | `false` | raccourci : `insert=fullpage` |

## Cache

Les partitions compilées sont stockées dans `tmp-ly/` (option `tmpdir`),
sous un nom calculé par empreinte du code LilyPond complet et des options
qui l'influencent. Si les PDF correspondants existent déjà, LilyPond n'est
pas relancé. `nocache=true` force la recompilation ; `tmpdir=autre` change
de cache.

## Autres formats

`\musicfile` lit un fichier dans un autre format, le convertit en LilyPond,
puis le grave comme le reste du paquet :

```
\musicfile[format=abc]{partition.abc}
\musicfile{partition.musicxml}
```

Formats reconnus (et extensions, avec `format=auto` par défaut) : `abc`
(.abc), `mei` (.mei), `musicxml` (.musicxml, .xml), `mxl` (.mxl), `midi`
(.mid/.midi), `mscz` (.mscz), `mscx` (.mscx) et `ly` (.ly). Pour `ly`, le
fichier est lu directement, exactement comme `\lilypondfile`. Les options de
`\lilypondfile` (`staffsize`, `insert`, `systemspacing`, `tmpdir`, …)
s'appliquent ; `format=` force le format quand l'extension ne suffit pas.

Du code en ligne s'insère avec `\abc{...}` (un court fragment, en ligne par
défaut comme `\lilypond`) ou avec l'environnement brut `music`, dont le
contenu est transmis tel quel au convertisseur. `format` y est obligatoire :

```
\abc{C D E F G A B c}

\begin[type=music, format=abc]{raw}
X:1
K:C
C D E F | G A B c |
\end{raw}
```

Formats acceptés par l'environnement brut `music` : `abc`, `mei`,
`musicxml`, `mscx` et `ly` (formats texte). Les formats binaires (`mxl`,
`mscz`, `midi`) ne peuvent pas passer par un bloc brut : le paquet les refuse
avec une erreur explicite, il faut les lire depuis un fichier avec
`\musicfile`. Un `format` absent ou inconnu arrête la compilation avec une
erreur claire. Toutes les options de `\musicfile` et de `\lilypondfile`
(`staffsize`, `insert`, `systemspacing`, `tmpdir`, …) sont acceptées.

La conversion utilise `scoretk` par défaut (option `converter`, réglage
`lilypond.converter` ; la valeur peut aussi être le chemin de l'exécutable).
Avec `converter=lilypond`, le paquet utilise les convertisseurs fournis par
LilyPond : `abc2ly` (ABC), `musicxml2ly` (MusicXML/MXL) et `midi2ly` (MIDI),
les seuls formats qu'ils lisent. Une erreur de conversion arrête la
compilation avec la sortie du convertisseur.

Le cache de conversion garde le `.ly` obtenu dans `tmpdir` : l'empreinte
couvre le contenu source, le format, la version du convertisseur
(`scoretk --version`) et la somme de contrôle de son exécutable, donc une conversion déjà faite n'est pas refaite
(`nocache=true` force la reconversion).

Le `.ly` produit peut contenir son propre bloc `\paper` et sa propre taille de
portée : le paquet les neutralise dans le code converti pour que la largeur du
cadre, l'indentation et `staffsize` s'appliquent malgré tout (le convertisseur
lui-même n'est pas modifié). Les noms d'instrument inventés par le
convertisseur (« Voix 1 », « Staff 1 ») sont retirés ; un nom qui figure
réellement dans le fichier source (par exemple le `part-name` d'un MusicXML)
est conservé. En mode en ligne, le titre, la métrique et les noms d'instrument
sont aussi supprimés : le fragment ressemble à `\lilypond` en ligne.

## Écrire du code LilyPond

`\lilypond` et `\begin{lilypond}` sont du contenu SILE : il est analysé
comme du SIL avant d'être transmis à LilyPond. En pratique :

- les accolades de groupement doivent être échappées : `\{ ... \}` ;
- les commentaires `%` sont considérés comme des commentaires SILE et
  disparaissent ;
- une barre oblique inverse suivie d'une commande LilyPond (`\relative`,
  `\clef`, ...) est reconstruite telle quelle.

Pour du code totalement littéral, utiliser `\lilypondfile` ou
l'environnement brut :

```
\begin[type=lilypond]{raw}
\relative c' { c4 d e f % commentaire LilyPond
  g a b c }
\end{raw}
```

Dans ce cas `{ ... }` et `%` gardent leur sens LilyPond.

## Exemple

`examples/demo.sil` montre un fragment en ligne, un bloc multi-systèmes et
un `\lilypondfile` :

```
make demo
```

ou directement :

```
SILE_PATH=$PWD sile examples/demo.sil
```

Le PDF produit est `examples/demo.pdf`.

## Développement

Le code du paquet s'écrit en [MoonScript](https://moonscript.org/) :
`packages/lilypond/init.moon` est la source, et `packages/lilypond/init.lua`
est généré par `make build` (ne jamais l'éditer à la main). `make check`
vérifie que le Lua commité est à jour.

Les tests unitaires (`spec/*_spec.moon`) se lancent avec `make test` : rapides,
sans LilyPond ni SILE. `make test-integration` compile la démo complète.

## Licence

MIT, voir `LICENSE`.

LilyPond n'est pas distribué avec ce paquet : il est appelé comme programme
externe et reste sous sa propre licence (GPL, voir
[lilypond.org](https://lilypond.org/)).
