################################################################################
### Performance rating of a player over one game or a series (Yosha's desktop
### session, 2026-12-04, validated the same day): a port of
### outils/perf/performance_rating.py, the reference; the tables are in
### perftables.tcl. Read outils/perf/NOTE_SIBY_PERFORMANCE_RATING.md first.
###
### Two numbers on the Elo scale of the game's time control (classical,
### rapid, blitz): "Level of play", read around a starting point shared by
### the two players of a game (the mean of their two ratings), and "Moves
### only". Not confirmed on fresh games.
###
### A move: dict move_number N curve {37 values, Toby's level curve from 1200
### to 3000 by 50} best_cp CP played_cp CP (Stockfish at 1M nodes, mover's
### view, mates ±10000). The recipe is part of the method (see the note).
################################################################################

namespace eval ::moderne::perf {
  variable tables           ;# tables(cadence) = the tables as a dict (perftables.tcl)
  variable M                ;# M(cadence,key) = the same, read once
  array set M {}
}

### The time control of the tables: classical, rapid or blitz (Toby's
### Classical, Rapid, Blitz); {} when there are none
proc ::moderne::perf::cadence {c} {
  set c [string tolower $c]
  return [expr {$c in {classical rapid blitz} ? $c : {}}]
}

proc ::moderne::perf::charger {cad} {
  variable M
  variable tables
  if {[info exists M($cad,ratings)]} { return }
  dict for {k v} $tables($cad) { set M($cad,$k) $v }
}

### Expected score in % (0-100) of the side to move: mates are ±10000, other
### values capped at ±2000
proc ::moderne::perf::es {rating cp} {
  set cp [expr {double($cp)}]
  if {abs($cp) < 10000} { set cp [expr {max(-2000.0, min(2000.0, $cp))}] }
  return [expr {100 * (0.5 + 0.5 * (2 / (1 + exp(($rating * -0.00000274 + 0.00048) * $cp)) - 1))}]
}

### Number of elements of list l that are <= x, minus 1
proc ::moderne::perf::indice {l x} {
  set n 0
  foreach v $l { if {$v <= $x} { incr n } }
  return [expr {$n - 1}]
}

### {phase score} of one move (move_score in the reference)
proc ::moderne::perf::scoreCoup {cad coup} {
  variable M
  charger $cad
  set proj $M($cad,proj)
  set k [llength [lindex $proj 0]]
  set numero [expr {int([dict get $coup move_number])}]
  set c [indice $M($cad,coarse) $numero]
  set forme {}
  for {set j 0} {$j < $k} {incr j} {
    set s 0.0
    foreach v [dict get $coup curve] r $proj { set s [expr {$s + $v * [lindex $r $j]}] }
    lappend forme $s
  }
  set ref $M($cad,ref)
  set perte [expr {max(0.0, [es $ref [dict get $coup best_cp]] - [es $ref [dict get $coup played_cp]])}]
  lassign $M($cad,gate) g0 g1
  set g [expr {min(max(($perte - $g0) / double($g1 - $g0), 0.0), 1.0)}]
  set s 0.0
  set j 0
  foreach x $forme { set s [expr {$s + $x * [lindex $M($cad,w0) [expr {$k * $c + $j}]]}] ; incr j }
  set plancher [lindex $M($cad,floor) $c]
  set vrais [expr {$plancher + (1 - $g) * max($s - $plancher, 0.0) + $g * min($s - $plancher, 0.0)}]
  set x [expr {$perte < $g0 ? 0.0 : $perte}]
  set q 0.0
  set j 0
  foreach v [list $x [expr {sqrt($x)}] [expr {$x >= 5}] [expr {$x >= 10}] [expr {$x >= 20}]] {
    set q [expr {$q + $v * [lindex $M($cad,wq) [expr {$k * $c + $j}]]}]
    incr j
  }
  return [list [indice $M($cad,buckets) $numero] \
      [expr {$vrais / $M($cad,sdl) + $M($cad,lam) * $q / $M($cad,sdq)}]]
}

### {S n C} from a list of {phase score}
proc ::moderne::perf::totaux {cad scores} {
  variable M
  set bords $M($cad,class_edges)
  set nb [llength $M($cad,buckets)]
  set S [lrepeat $nb 0.0]
  set n [lrepeat $nb 0]
  set C [lrepeat $nb [lrepeat [expr {[llength $bords] + 1}] 0]]
  foreach bt $scores {
    lassign $bt b t
    lset S $b [expr {[lindex $S $b] + $t}]
    lset n $b [expr {[lindex $n $b] + 1}]
    set cl 0
    foreach e $bords { if {$e <= $t} { incr cl } }
    lset C $b $cl [expr {[lindex $C $b $cl] + 1}]
  }
  return [list $S $n $C]
}

### Rating points: the sd of the real performance over these games around
### the level (count moves; sumsq: the sum of the games' squared numbers of
### moves)
proc ::moderne::perf::ecart {cad count sumsq level} {
  variable M
  lassign $M($cad,ratings) first last step
  set size [expr {($last - $first) / $step + 1}]
  set jr [expr {min(max(-((-(int($level) - $first)) / $step), 5), $size - 6)}]
  set m1 0.0 ; set m0 0.0
  foreach a $M($cad,mix) mu $M($cad,mu) {
    set m1 [expr {$m1 + $a * [lindex $mu [expr {$jr + 5}]]}]
    set m0 [expr {$m0 + $a * [lindex $mu [expr {$jr - 5}]]}]
  }
  set pente [expr {max(($m1 - $m0) / (10.0 * $step), 1e-12)}]
  set k [expr {min(max(($level - $first) / double($step), 0), $size - 1)}]
  set k0 [expr {min(int($k), $size - 2)}]
  set g $M($cad,game)
  set jeu [expr {[lindex $g $k0] + ([lindex $g [expr {$k0 + 1}]] - [lindex $g $k0]) * ($k - $k0)}]
  set p $M($cad,player)
  return [expr {sqrt(min(($p + max($jeu - $p, 0.0) * $sumsq / double($count) ** 2) / $pente ** 2, $M($cad,prior_sd_max) ** 2))}]
}

### {mean sd lo hi} (estimate in the reference; level {}: no prior)
proc ::moderne::perf::estimer {cad S n C {level {}} {sd {}} {parties {}}} {
  variable M
  lassign $M($cad,ratings) first last step
  lassign $M($cad,human) low high
  if {$parties ne {} && $parties > 0} { set high [expr {$high + ([lindex $M($cad,single) 1] - $high) / double($parties)}] }
  set total 0.0
  foreach s $S { set total [expr {$total + $s}] }
  set dose $M($cad,dose)
  set R {} ; set L {}
  set j 0
  for {set r $first} {$r <= $last} {incr r $step} {
    if {$level eq {} && !($low <= $r && $r <= $high)} { incr j ; continue }
    set m 0.0 ; set v 0.0
    foreach a $n mu $M($cad,mu) var $M($cad,var) {
      set m [expr {$m + $a * [lindex $mu $j]}]
      set v [expr {$v + $a * [lindex $var $j]}]
    }
    set vr [expr {-0.5 * ($total - $m) ** 2 / $v - 0.5 * log($v)}]
    set parCoup 0.0
    foreach ligne $C table $M($cad,class_logp) {
      set lp [lindex $table $j]
      foreach c $ligne x $lp { if {$c} { set parCoup [expr {$parCoup + $c * $x}] } }
    }
    set x [expr {(1 - $dose) * $vr + $dose * $parCoup}]
    if {$level ne {}} { set x [expr {$x - 0.5 * ($r - $level) ** 2 / double($sd) ** 2}] }
    lappend R $r
    lappend L $x
    incr j
  }
  set best [tcl::mathfunc::max {*}$L]
  set w {}
  set z 0.0
  foreach x $L { set p [expr {exp($x - $best)}] ; lappend w $p ; set z [expr {$z + $p}] }
  set s1 0.0 ; set s2 0.0
  foreach a $w r $R { set s1 [expr {$s1 + $a * $r}] ; set s2 [expr {$s2 + $a * $r * $r}] }
  set moy [expr {$s1 / $z}]
  set out [dict create sd [expr {sqrt(max(0.0, $s2 / $z - $moy * $moy))}]]
  set acc 0.0
  foreach a $w r $R {
    set acc [expr {$acc + $a / $z}]
    foreach {cle q} {lo 0.16 hi 0.84} {
      if {![dict exists $out $cle] && $acc >= $q} { dict set out $cle [expr {min(max($r, $low), $high)}] }
    }
  }
  dict set out mean [expr {min(max($moy, $low), $high)}]
  return $out
}

### The starting point of the default mode: ratings, per game {the player's
### rating, the opponent's}, {} (or 0) for an unknown one. A game starts
### from the mean of its known ratings, a series from the mean of its
### games' points; {} without any rating
proc ::moderne::perf::depart {ratings} {
  set points {}
  foreach paire $ratings {
    set connus {}
    foreach r $paire { if {[string is double -strict $r] && $r > 0} { lappend connus $r } }
    if {[llength $connus]} { lappend points [expr {[tcl::mathop::+ 0.0 {*}$connus] / [llength $connus]}] }
  }
  if {![llength $points]} { return {} }
  return [expr {[tcl::mathop::+ 0.0 {*}$points] / [llength $points]}]
}

### Performance of one player over games (one list of moves per game):
### dict moves lo hi count, plus rated sd_rated around rating; {} under the
### minimum number of moves (performance in the reference)
proc ::moderne::perf::performance {cad parties {rating {}}} {
  variable M
  charger $cad
  set coups [concat {*}$parties]
  if {[llength $coups] < $M($cad,min_moves)} { return {} }
  set scores {}
  foreach c $coups { lappend scores [scoreCoup $cad $c] }
  lassign [totaux $cad $scores] S n C
  set np [llength $parties]
  set e [estimer $cad $S $n $C {} {} $np]
  set out [dict create moves [dict get $e mean] lo [dict get $e lo] hi [dict get $e hi] count [llength $coups]]
  if {$rating ne {}} {
    set sumsq 0
    foreach g $parties { incr sumsq [expr {[llength $g] ** 2}] }
    set e [estimer $cad $S $n $C $rating [ecart $cad [llength $coups] $sumsq $rating] $np]
    dict set out rated [dict get $e mean]
    dict set out sd_rated [dict get $e sd]
  }
  return $out
}

### What Siby shows (level_of_play in the reference): performance from the
### shared starting point, plus start ({} without any rating: the moves-only
### numbers alone)
proc ::moderne::perf::niveau {cad parties ratings} {
  set d [depart $ratings]
  set out [performance $cad $parties $d]
  if {$out ne {}} { dict set out start $d }
  return $out
}

### What each move of one game costs on that game's grade (moves only)
proc ::moderne::perf::couts {cad partie} {
  charger $cad
  set scores {}
  foreach c $partie { lappend scores [scoreCoup $cad $c] }
  set plein [dict get [estimer $cad {*}[totaux $cad $scores] {} {} 1] mean]
  set out {}
  for {set k 0} {$k < [llength $scores]} {incr k} {
    lappend out [expr {$plein - [dict get [estimer $cad {*}[totaux $cad [lreplace $scores $k $k]] {} {} 1] mean]}]
  }
  return $out
}

### The minimum number of moves of a player for a number
proc ::moderne::perf::minimum {cad} {
  variable M
  charger $cad
  return $M($cad,min_moves)
}
