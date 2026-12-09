\version "2.24.0"

\header {
  title = "Petit canon"
  composer = "sile-lilypond"
}

\score {
  \new Staff <<
    \new Voice = "haut" \relative c'' {
      \key g \major
      \time 4/4
      g4 a b c | d2 d | e4 d c b | a2 a |
      g4 a b c | d2 d | e4 d c b | a2 a |
      d4 e fis g | a2 a | b4 a g fis | e2 e |
      d4 e fis g | a2 a | b4 a g fis | e2 e |
      g4 a b c | d2 d | e4 d c b | a2 a |
      g4 a b c | d2 d | e4 d c b | a2 a |
    }
    \new Voice = "bas" \relative c' {
      \clef bass
      \key g \major
      \time 4/4
      g2 g | g g | g g | g g |
      g g | g g | g g | g g |
      d' d | d d | d d | d d |
      d d | d d | d d | d d |
      g, g | g g | g g | g g |
      g g | g g | g g | g g |
    }
  >>
  \layout { }
}
