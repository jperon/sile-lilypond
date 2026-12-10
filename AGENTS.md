# AGENTS.md

Paquet [SILE](https://sile-typesetter.org/) `sile-lilypond` : il insère de la
musique [LilyPond](https://lilypond.org/) dans un document SILE, dans l'esprit
de `lyluatex` mais **sans aucune dépendance TeX/LaTeX**. Dépôt public :
https://github.com/jperon/sile-lilypond

## Structure

- `packages/lilypond/init.lua` : tout le code du paquet (commandes
  `\lilypond`, `\lilypondfile`, `\musicfile`, `\abc`, `\lilypondsetup`).
- `examples/` : exemples exécutables (`demo.sil`, `air.ly`, `complete.ly`,
  `melodie.abc`, `melodie.mei`, `melodie.musicxml`).
- `docs/options.md` : correspondance complète des options avec lyluatex.
- `Makefile`, `flake.nix` : build et environnement.
- `tmp-ly/`, `examples/demo.pdf` : générés, jamais commités.

## Commandes

- Démo : `make demo` (= `SILE_PATH=$PWD sile examples/demo.sil`).
- Nettoyage : `make clean` (supprime `tmp-ly/` et `examples/demo.pdf`).
- Nix : `nix build`, `nix run . -- examples/demo.sil`, `nix develop`,
  `nix flake check` (compile `examples/demo.sil` et vérifie que le PDF existe).
- Tests : uniquement des tests ciblés et courts (`make demo`,
  `nix flake check`). Jamais de suite complète, d'arène ni de benchmark.

## Règles

- Aucune dépendance TeX, LaTeX ou TeX Live : ne jamais en introduire.
- LilyPond est un programme externe, appelé par le paquet : il n'est ni
  vendorisé ni modifié ici.
- Ne pas commiter d'artefacts générés (`tmp-ly/`, `examples/demo.pdf`).
- Toute option ajoutée ou changée se répercute dans `docs/options.md` et dans
  le README.
