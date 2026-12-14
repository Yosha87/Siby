###
### Siby: Similar positions (mock-up for the dev version, Yosha 2026-11-24)
###
### For the position on the board: the games of the reference database
### (Gaby) that reach a position like it, the closest first (ChessDS's
### "Similar" panel, Lichess-free, offline, on 10 million games). "Like
### it", one definition and no option (Yosha 2026-11-24): the same pieces
### on both sides and the pawns on the same files (the same pawn structure:
### doubled, isolated, passed pawns, islands; "same material" alone let
### unrelated structures in); the closest moment of each game, its distance counting
### the squares that differ (a pawn twice a piece: the pawn structure
### first); games of at least 2300 average rating, all games when they are
### fewer than 12 (sc_search similaire, which leaves the game list's filter
### alone). The list in three tiers: the same structure (pawns on the same
### squares), a close one (1 or 2 pawns moved), the same pawn skeleton
### (the same files only); in a tier a note mixing closeness and strength
### (Yosha's coefficients: 2 per pawn moved, 1 per piece elsewhere, minus 1
### per 100 points of average rating above 2300, the rating lowered by 2
### points a year of age, at most 100; sc_search similaire). It always
### follows the board. Above the list: how those games ended. A row: its
### position on the small
### board, whose moves are played with the buttons under it or the left /
### right arrows; a double click opens the game at that move in a new tab.
###

namespace eval ::moderne::similaires {
  variable w .similairesWin
  variable base 0
  variable resultats {}
  variable eloFort 2300   ;# strong games first...
  variable minimum 12     ;# ...all games when fewer than this
  variable attente {}
  variable cle {}
  variable positions {}   ;# the selected game: {move board} per ply
  variable plyVu 0        ;# the ply shown on the small board
  variable plyTrouve 0    ;# the ply of the similar position
}

proc ::moderne::similaires::T {fr en} { return [::moderne::tr $fr $en] }

proc ::moderne::similaires::ouvrir {} {
  variable w
  if {[winfo exists $w]} { raise $w ; chercher ; return }
  toplevel $w
  wm title $w [T "Positions similaires" "Similar positions"]
  wm geometry $w 1100x560
  set h [ttk::frame $w.h -padding {8 6}]
  pack $h -side top -fill x
  ttk::label $h.titre -font font_Bold -text {}
  pack $h.titre -side left
  # (how those games ended)
  set s [ttk::frame $w.s -padding {8 0 8 6}]
  pack $s -side top -fill x
  ttk::label $s.res -text {}
  pack $s.res -side top -anchor w
  set c [ttk::frame $w.c]
  pack $c -side top -fill both -expand 1
  # (the small board packed first: the list takes the width left)
  set d [ttk::frame $c.d]
  pack $d -side right -fill y -padx {4 8} -pady {0 8}
  set g [ttk::frame $c.g]
  pack $g -side left -fill both -expand 1 -padx {8 4} -pady {0 8}
  set t [ttk::treeview $g.t -columns {blanc eloB noir eloN res annee coup ev} -show headings -selectmode browse]
  foreach {col fr en lg} {
    blanc "Blancs" "White" 200  eloB "Elo" "Elo" 50  noir "Noirs" "Black" 170  eloN "Elo" "Elo" 50
    res "Rés." "Res." 45  annee "Année" "Year" 50  coup "Coup n°" "Move no." 70  ev "Événement" "Event" 200
  } {
    $t heading $col -text [T $fr $en]
    $t column $col -width $lg -stretch [expr {$col in {blanc noir ev}}] \
        -anchor [expr {$col in {eloB eloN res annee coup} ? "center" : "w"}]
  }
  ttk::scrollbar $g.sb -command [list $t yview]
  $t configure -yscrollcommand [list $g.sb set]
  pack $g.sb -side right -fill y
  pack $t -side left -fill both -expand 1
  bind $t <<TreeviewSelect>> ::moderne::similaires::montrer
  bind $t <Double-1> ::moderne::similaires::ouvrirPartie
  bind $t <Return> ::moderne::similaires::ouvrirPartie
  ::board::new $d.b 30
  pack $d.b -side top
  # (the moves of the game, from the similar position)
  set n [ttk::frame $d.nav]
  foreach {nom txt pas} {debut "|<" debut  prec "<" -1  trouve "⌖" trouve  suiv ">" 1  fin ">|" fin} {
    ttk::button $n.$nom -text $txt -width 3 -command [list ::moderne::similaires::aller $pas]
    pack $n.$nom -side left -padx 1
  }
  pack $n -side top -pady 4
  ttk::label $d.coup -font font_Bold -text {}
  pack $d.coup -side top -anchor w
  ttk::label $d.info -text {} -wraplength 260 -justify left
  pack $d.info -side top -anchor w -pady 4
  # (left / right: the moves of the small board, the list keeps up / down)
  foreach {k pas} {Left -1 Right 1 Home debut End fin} {
    bind $w <Key-$k> [list ::moderne::similaires::aller $pas]
    bind $t <Key-$k> "[list ::moderne::similaires::aller $pas] ; break"
  }
  ttk::button $d.ouvrir -text [T "Ouvrir la partie" "Open the game"] -command ::moderne::similaires::ouvrirPartie
  pack $d.ouvrir -side top -anchor w
  bind $w <Destroy> {if {"%W" eq $::moderne::similaires::w} { set ::moderne::similaires::cle {} }}
  chercher
}

### The board changed: a new search a moment later, when following
proc ::moderne::similaires::bouge {} {
  variable w
  variable attente
  if {![winfo exists $w]} { return }
  after cancel $attente
  set attente [after 400 ::moderne::similaires::chercher]
}

proc ::moderne::similaires::chercher {} {
  variable w
  variable base
  variable resultats
  variable eloFort
  variable minimum
  variable cle
  if {![winfo exists $w]} { return }
  set b 0
  catch {set b [::moderne::mesbases::baseReference 0]}
  if {![string is integer -strict $b] || $b < 1 || ![sc_base inUse $b]} {
    $w.h.titre configure -text [T "Gaby n'est pas ouverte" "Gaby is not open"]
    return
  }
  set k "[sc_pos fen]|$b"
  if {$k eq $cle} { return }
  set cle $k
  set base $b
  $w.h.titre configure -text [T "Recherche…" "Searching…"]
  update idletasks
  if {[catch {sc_search similaire $b F 50 $eloFort} r]} {
    $w.h.titre configure -text $r
    return
  }
  lassign $r total nB nN nNo ms resultats
  if {$total < $minimum} {
    if {[catch {sc_search similaire $b F 50 0} r2]} {
      $w.h.titre configure -text $r2
      return
    }
    set ms0 $ms
    lassign $r2 total nB nN nNo ms resultats
    set ms [expr {$ms + $ms0}]
  }
  set t $w.c.g.t
  $t delete [$t children {}]
  # (in three tiers: the same pawns; 1 or 2 pawns moved; the same pawn
  # files only; each titled with its count; the order inside a tier is
  # sc_search similaire's note)
  set i 0
  set paliers [dict create]
  foreach m $resultats { dict incr paliers [palier [lindex $m 12]] }
  set vu {}
  foreach m $resultats {
    lassign $m gnum ply dist blanc eloB noir eloN res annee ev fen coup pions
    set k [palier $pions]
    if {$k ni $vu} {
      lappend vu $k
      set titre [lindex [list [T "Structure identique" "Same structure"] \
          [T "Structure proche" "Close structure"] [T "Même squelette de pions" "Same pawn skeleton"]] $k]
      $t insert {} end -id p$k -open 1 -tags palier -values [list "$titre ([dict get $paliers $k])"]
    }
    foreach x {eloB eloN} { if {[set $x] == 0} { set $x {} } }
    # (when the game reaches it: the move number, "22." White to move)
    set num [expr {$ply / 2 + 1}]
    # (no expr on "22.": it would become 22.0)
    if {$ply % 2} { set quand "$num…" } else { set quand "$num." }
    $t insert p$k end -id r$i -values [list $blanc $eloB $noir $eloN [string map {=-= ½-½} $res] $annee $quand $ev]
    incr i
  }
  $t tag configure palier -font font_Bold
  catch {::moderne::zebrer $t}
  set nom [::moderne::nomBase [sc_base filename $b]]
  $w.h.titre configure -text "[::utils::thousands $total] [expr {$total == 1 ? [T partie game] : [T parties games]}] ($nom) • [format %.1f [expr {$ms / 1000.0}]] s"
  if {$total > 0} {
    set p [lmap x [list $nB $nN $nNo] {expr {round(100.0 * $x / $total)}}]
    $w.s.res configure -text "1-0 [lindex $p 0] %   ½-½ [lindex $p 1] %   0-1 [lindex $p 2] %"
  } else {
    $w.s.res configure -text {}
  }
  if {[$t exists r0]} {
    $t selection set r0
    $t focus r0
  } else {
    ::board::update $w.c.d.b [sc_pos board]
    $w.c.d.info configure -text {}
    $w.c.d.coup configure -text {}
  }
}

### Tier of a game from its pawns not on their square: 0 the same, 1 close
### (1 or 2), 2 the same files only
proc ::moderne::similaires::palier {pions} {
  expr {$pions == 0 ? 0 : ($pions <= 2 ? 1 : 2)}
}

### The selected game: its similar position on the small board
proc ::moderne::similaires::montrer {} {
  variable w
  variable base
  variable resultats
  variable positions
  variable plyVu
  variable plyTrouve
  set t $w.c.g.t
  set id [$t focus]
  if {![string match r* $id]} { return }
  set m [lindex $resultats [string range $id 1 end]]
  lassign $m gnum ply dist blanc eloB noir eloN res annee ev fen coup
  set courante [sc_base current]
  if {$courante != $base} { sc_base switch $base }
  if {[catch {sc_game boards $gnum} positions]} { set positions {} }
  if {$courante != $base} { sc_base switch $courante }
  set plyTrouve $ply
  set plyVu $ply
  set lieu [expr {[string first $annee $ev] >= 0 ? $ev : "$ev $annee"}]
  $w.c.d.info configure -text "$blanc – $noir\n$lieu"
  afficher
}

### The small board at plyVu: the position, the move that led to it
proc ::moderne::similaires::afficher {} {
  variable w
  variable positions
  variable plyVu
  variable plyTrouve
  lassign [lindex $positions $plyVu] coup plateau
  if {$plateau eq {}} { return }
  ::board::update $w.c.d.b $plateau
  if {$plyVu == 0} {
    set txt [T "Position de départ" "Start position"]
  } else {
    set num [expr {($plyVu + 1) / 2}]
    if {$plyVu % 2} { set txt "$num." } else { set txt "$num…" }
    append txt [::trans $coup]
  }
  if {$plyVu == $plyTrouve} { append txt "  ⌖" }
  $w.c.d.coup configure -text $txt
}

### A step on the small board: -1, 1, debut, fin, trouve
proc ::moderne::similaires::aller {pas} {
  variable positions
  variable plyVu
  variable plyTrouve
  if {![llength $positions]} { return }
  set dernier [expr {[llength $positions] - 1}]
  switch -- $pas {
    debut { set plyVu 0 }
    fin { set plyVu $dernier }
    trouve { set plyVu $plyTrouve }
    default { set plyVu [expr {max(0, min($dernier, $plyVu + $pas))}] }
  }
  afficher
}

proc ::moderne::similaires::ouvrirPartie {} {
  variable w
  variable base
  variable resultats
  set id [$w.c.g.t focus]
  if {![string match r* $id]} { return }
  variable plyVu
  lassign [lindex $resultats [string range $id 1 end]] gnum ply
  # (at the move shown on the small board)
  ::moderne::onglets::ouvrir $base $gnum $plyVu
}

# (the board moved: follow it)
trace add execution updateBoard leave {apply {args { catch ::moderne::similaires::bouge }}}
