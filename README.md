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
\lilypond[options]{code}
\begin[options]{lilypond}
  code
\end{lilypond}
\lilypondfile[options]{chemin/vers/fichier.ly}
\musicfile[options]{chemin/vers/fichier.abc}
\abc{code ABC}
\lilypondsetup[options]
```

- `\lilypond{...}` insère un court fragment, en ligne par défaut (comme
  `\lilypond` de lyluatex). `inline=false` ou `insert=systems` force
  l'insertion en bloc.
- `\begin{lilypond}...\end{lilypond}` insère un bloc, découpé en systèmes
  (voir plus bas).
- `\lilypondfile{...}` lit le code dans un fichier LilyPond.
- `\lilypondsetup[...]` change les réglages globaux (voir la liste des
  options ci-dessous).

Seul `fullpage=true` passe le code tel quel à LilyPond. Un fichier complet
(contenant un bloc `\score` ou `\book`) reçoit lui aussi le préambule, la
taille de portée et le bloc `\paper` (largeur de ligne = largeur du cadre,
indentation) : il est donc gravé à la largeur du cadre, pas à une largeur
A4 par défaut. Un bloc `\paper` présent dans le fichier utilisateur, placé
après, garde la priorité : s'il redéfinit `line-width` ou `paper-width`,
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
- `inline` (défaut pour `\lilypond`) : les systèmes sont insérés dans la
  ligne courante, sans saut de paragraphe.
- `fullpage` : la partition est mise en page par LilyPond (pages entières)
  et chaque page est insérée sur une page du document, mise à l'échelle
  pour tenir dans le cadre.

## Options

Les options se donnent entre crochets, avec `=valeur` (SILE 0.15 ne
transmet pas le contenu après une option nue : écrire `inline=true`, pas
`inline`). Elles écrasent les réglages globaux du même nom.

| Option | Défaut | Effet |
| --- | --- | --- |
| `staffsize` | `0` | taille de portée (`#(set-global-staff-size N)`) ; `0` = taille de police courante / 0.6 |
| `inlinestaffsize` | `0` | taille de portée des fragments en ligne ; `0` = `staffsize` / 1.5 |
| `linewidth` | largeur du cadre courant | largeur de ligne passée à LilyPond |
| `indent` | `0pt` | indentation des systèmes |
| `inline` | `false` | insère dans la ligne courante |
| `fullpage` | `false` | compile et insère des pages entières |
| `insert` | `systems` | `systems`, `inline` ou `fullpage` |
| `systemspacing` | `12pt` | espace vertical entre systèmes |
| `tmpdir` | `tmp-ly` | répertoire du cache de compilation |
| `program` | `lilypond` | exécutable LilyPond |
| `converter` | `scoretk` | convertisseur des autres formats (`scoretk` ou `lilypond`) |
| `nocache` | `false` | force la recompilation |

Les réglages globaux correspondants s'appellent `lilypond.staffsize`,
`lilypond.inlinestaffsize`, `lilypond.linewidth`, `lilypond.indent`,
`lilypond.inline`, `lilypond.fullpage`, `lilypond.insert`,
`lilypond.systemspacing`, `lilypond.tmpdir`, `lilypond.program` et
`lilypond.nocache`. On les change avec `\set[parameter=...,value=...]` ou
`\lilypondsetup[...]`.

Comme avec `lyluatex`, `staffsize=0` (le défaut) reprend la taille de police
du document au moment de l'appel, divisée par 0.6 : `lyluatex` calcule
`lib.current_font_size()/39321.6`, soit la taille de police en points
(65536 sp = 1 pt) divisée par 0.6. Dans un document en 12 pt, la portée est
donc gravée en 20, comme avec `lyluatex`. Les fragments insérés en ligne
(`inline=true`, défaut de
`\lilypond{...}`) utilisent en plus `inlinestaffsize`, qui vaut par défaut
`staffsize` / 1.5 : ils sont donc plus petits que les blocs, comme avec
`lyluatex`. Une valeur explicite de `staffsize` ou `inlinestaffsize` est
utilisée telle quelle.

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
couvre le contenu source, le format et la version du convertisseur
(`scoretk --version`), donc une conversion déjà faite n'est pas refaite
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

## Licence

MIT, voir `LICENSE`.
