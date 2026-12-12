# AGENTS.md

Paquet [SILE](https://sile-typesetter.org/) `sile-lilypond` : il insère de la
musique [LilyPond](https://lilypond.org/) dans un document SILE, dans l'esprit
de `lyluatex` mais **sans aucune dépendance TeX/LaTeX**. Dépôt public :
https://github.com/jperon/sile-lilypond

## Structure

- `packages/lilypond/init.moon` : source du paquet (MoonScript), tout le code
  (commandes `\lilypond`, `\lilypondfile`, `\musicfile`, `\abc`,
  `\lilypondsetup`).
- `packages/lilypond/init.lua` : généré par `make build`, commité, **ne jamais
  l'éditer à la main**.
- `examples/` : exemples exécutables (`demo.sil`, `air.ly`, `complete.ly`,
  `melodie.abc`, `melodie.mei`, `melodie.musicxml`).
- `docs/options.md` : correspondance complète des options avec lyluatex.
- `Makefile`, `flake.nix` : build et environnement.
- `tmp-ly/`, `examples/demo.pdf` : générés, jamais commités.

## Commandes

- Build : `make build` (= `moonc packages/lilypond/init.moon`).
- Contrôle : `make check` (régénère et vérifie que `init.lua` est à jour).
- Démo : `make demo` (= `make build` puis `SILE_PATH=$PWD sile examples/demo.sil`).
- Nettoyage : `make clean` (supprime `tmp-ly/` et `examples/demo.pdf`).
- Nix : `nix build`, `nix run . -- examples/demo.sil`, `nix develop`,
  `nix flake check` (compile `examples/demo.sil` et vérifie que le PDF existe).
- Tests unitaires : `make test` (busted, < 2 s, sans LilyPond ni SILE) ; à
  lancer systématiquement. Intégration : `make test-integration` (compile
  `examples/demo.sil`, lent), hors `make test`. Jamais d'arène ni de benchmark.
- Couverture : `make coverage` (busted -c + LuaCov, limité à packages/lilypond).

## Règles

- Aucune dépendance TeX, LaTeX ou TeX Live : ne jamais en introduire.
- LilyPond est un programme externe, appelé par le paquet : il n'est ni
  vendorisé ni modifié ici.
- Toute modification du code passe par `init.moon` puis `make build` :
  `init.lua` n'est qu'un artefact généré (mais commité).
- Ne pas commiter d'artefacts générés (`tmp-ly/`, `examples/demo.pdf`).
- Toute option ajoutée ou changée se répercute dans `docs/options.md` et dans
  le README.
