# ReTerm (Swift)

ReTerm as a native Mac app (AppKit, SwiftTerm, no web view): the shell (zsh) as a conversation, each command a
message, its answer under it; vim, htop… with the whole column, and python, node, ssh… too, with the keys (a
program reading key by key, the terminal out of its line mode).

Tabs as ReSurf's: each tab a zsh of its own, started the first time it is looked at, in the folder it was left
in, what it said (its commands and their answers, as text) kept between launches. Favourites down the left
column, the other tabs down the right one, a dash each; FAVO (⇧⌘D) makes the tab a favourite, NOVA (⌘T) opens a
new one, INFO (⇧⌘I) says what is what, FULL (⇧⌘F) gives the terminal the whole window. ⌘H lists the tab's
commands down its left side, a click gliding the conversation back to one. `exit` closes the tab; ⇧⌘W closes it
too (a favourite stays, its shell starting again when it is next looked at); ⇧⌘⌫ deletes it.

The first window keeps its tabs (state/tabs.json, each tab's words in state/sessions.json); windows ⌘N opens
start with a tab of their own and keep nothing.

    ./build.sh            # build/ReTerm.app
    ./build.sh --install  # into /Applications/ReSpace
    build/ReTerm.app/Contents/MacOS/ReTerm --render <dir>   # as pictures, from made-up ones
