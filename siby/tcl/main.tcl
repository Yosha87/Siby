###
### main.tcl: Routines for creating and updating the main window.
###

############################################################
# Keyboard move entry:
#   Handles letters and digits
#   Note that king- and queen-side castling moves are denoted
#   "OK" and "OQ" respectively.
#   The letters n, r, q, k, o and l are promoted to uppercase
#   automatically. A "b" can match to a b-pawn or Bishop move,
#   so in some rare cases, a capital B may be needed for the
#   Bishop move to distinguish it from the pawn move.

set moveEntry(Text) {}
set moveEntry(List) {}

# Bind Alt+letter key to nothing, to stop Alt+letter from
# matching the move entry bindings, so Alt+letter ONLY invokes
# the menus:
foreach key {a b c d e f g h i j k l m n o p q r s t u v w x y z} {
  bind . <Alt-$key> {}
}

set ::fics::premove {}

proc moveEntry_Clear {{escape 0}} {
  global moveEntry

  set moveEntry(Text) {}
  set moveEntry(List) {}
  set ::startArrowSquare {}
  if {$escape && $::fics::playing} {
    set ::fics::premove {}
    sc_pos setComment {}
    updateBoard
  }
  updateStatusBar
}

proc moveEntry_Complete {} {
  global moveEntry

  if { [winfo exists .fics] && $::fics::playing == -1} { ;# not player's turn
    moveEntry_Clear
    return
  }

  set len [llength $moveEntry(List)]
  if {$len > 0} {
    if {$moveEntry(AutoExpand)} {
      # Play a bell sound to let the user know the move was accepted already,
      # but only if move announcement is off?
      # bell
    }
    set move [lindex $moveEntry(List) 0]
    if {$move == "OK"} { set move "O-O" }
    if {$move == "OQ"} { set move "O-O-O" }

    if {[sc_pos isAt vend]} {
      set action replace
    } else {
      set action [confirmReplaceMove]
    }

    if {$action != "cancel"} {
      sc_game undoPoint
    }

    if {$action == "replace"} {
      sc_move addSan $move
    } elseif {$action == "var"} {
      sc_var create
      sc_move addSan $move
    } elseif {$action == "mainline"} {
      sc_var create
      sc_move addSan $move
      sc_var exit
      sc_var promote [expr {[sc_var count] - 1}]
      sc_move forward 1
    }

    # Send the move to FICS and NOVAG Citrine
    ::fics::checkAdd

    if {$::novag::connected} {
      set moveUCI [sc_game info previousMoveUCI]
      ::novag::addMove $moveUCI
    }

    moveEntry_Clear
    updateBoard -pgn -animate
    ::utils::sound::AnnounceNewMove $move
    if {$action == "replace"} { ::tree::doTraining }
  }
}

# unused
proc moveEntry_Backspace {} {
  global moveEntry
  set moveEntry(Text) [string range $moveEntry(Text) 0 \
      [expr {[string length $moveEntry(Text)] - 2}]]
  set moveEntry(List) [sc_pos matchMoves $moveEntry(Text) $moveEntry(Coord)]
  updateStatusBar
}

proc moveEntry_Char {ch} {
  global moveEntry
  set oldMoveText $moveEntry(Text)
  set oldMoveList $moveEntry(List)
  append moveEntry(Text) $ch
  set moveEntry(List) [sc_pos matchMoves $moveEntry(Text) $moveEntry(Coord)]
  set len [llength $moveEntry(List)]
  if {$len == 0} {
    # No matching moves, so do not accept this character as input:
    set moveEntry(Text) $oldMoveText
    set moveEntry(List) $oldMoveList
  } elseif {$len == 1} {
    # Exactly one matching move, so make it if AutoExpand is on,
    # or if it equals the move entered. Note the comparison is
    # case insensitive to allow for 'b' to match both pawn and
    # Bishop moves.
    set move [string tolower [lindex $moveEntry(List) 0]]

    if {$moveEntry(AutoExpand) > 0  ||
      ![string compare [string tolower $moveEntry(Text)] $move]} {
      moveEntry_Complete
    }
  } elseif {$len == 2} {
    # Check for the special case where the user has entered a b-pawn
    # capture that clashes with a Bishop move (e.g. bxc4 and Bxc4):
    set first [string tolower [lindex $moveEntry(List) 0]]
    set second [string tolower [lindex $moveEntry(List) 1]]
    if {[string equal $first $second]} {
      set moveEntry(List) [list $moveEntry(Text)]
      moveEntry_Complete
    }
  }
  updateStatusBar
}

###   Update the main Scid window title with player names or basename

proc updateTitle {} {

  regexp {^[^, ]*} [sc_game tag get White] white
  regexp {^[^, ]*} [sc_game tag get Black] black
  # set white [sc_game tag get White]
  # set black [sc_game tag get Black]

  set fname [file tail [sc_base filename]]
  if {![string match {\[*\]} $fname]} {
    set fname "\[$fname\]"
  }

  if {$fname == "\[$::tr(clipbase)\]"} {set fname {}}

  if {$white == {?} && $black == {?}} {
    wm title $::dot_w "$::scidName $fname"
  } else {
    wm title $::dot_w "$::scidName: $white - $black $fname"
  }
}


proc warnStatusBar {warning} {

   # Show statusbar if hidden
   if {!$::gameInfo(showStatus)} {
     set ::gameInfo(showStatus) 1
     toggleStatus
   }
   set ::statusBar $warning
   .main.statusbar configure -foreground red3
   # Will be restored by updateStatusBar in main.tcl
}

### Update the main status bar, which is alternatively used to
# 1. Display game info
# 2. Show move keyboard completion info
# 3. Show a warning for fics (not at correct position)
# 4. Show mini game engine

proc updateStatusBar {} {
  global statusBar moveEntry

  ::windows::gamelist::checkAltered

  set statusBar "  "

  if {$moveEntry(Text) != ""} {
    append statusBar "Enter move: \[" $moveEntry(Text) "\]  "
    foreach thisMove $moveEntry(List) {
      append statusBar $thisMove " "
    }
    return
  }

  # Check if translations have not been set up yet
  if {! [info exists ::tr(Database)]} { return }

  set fname [file tail [sc_base filename]]
  if {$fname == ""} { set fname "<none>" }

  if {[sc_base numGames] == 0} {
    append statusBar "$fname:  $::tr(noGames)"
    return
  }

  set gameNum [sc_game number]

  append statusBar "$fname: $::tr(game)  $gameNum   [sc_flags $gameNum verbose]"

  if {[sc_base isReadOnly]} {
    append statusBar " ($::tr(readonly))"
  } else {
    if {[sc_game altered] && $gameNum != 0} {
     append statusBar " ($::tr(altered))"
    }
  }
  # Siby: over the board only / with online games (Gaby)
  catch {append statusBar [::moderne::otb::texteEtat]}
  catch {append statusBar [::moderne::gaby::texteBarre]}
}


proc toggleRotateBoard {} {
  ::board::flip .main.board
  if {$::gameInfo(photos)} {
    mapPhotos
  }
}

proc toggleCoords {} {
  global boardCoords

  incr boardCoords
  if { $boardCoords > 2 } { set boardCoords 0 }
  set ::board::_coords(.main.board) $boardCoords

  ::board::coords .main.board
}

proc toggleMat {} {
  global gameInfo
  set gameInfo(showMaterial) [expr {1 + $gameInfo(showMaterial)} ]
  if { $gameInfo(showMaterial) > 2 } { set gameInfo(showMaterial) 0 }
  ::board::togglematerial
}

image create photo autoplay_off -data {
R0lGODlhHgAeAKU6AAAAAAUFBQcHBwkJCQ0NDRISEhgYGCIiIi4uLkBA/0FB
/0ND/llZWUZG/khI/UtL/EtL/U1N/E5O/E9P+2JiYlBQ+1FR+2ZmZlZW+Wlp
aVhY+V1d92Fh9nR0dHd3d3Fx8oqK7ZCQ65GR65OT6pWV6paW8ZmZ8Jqa6Jqa
6Zqa8KCg56ioqKCg7rm54r6+vsHBwb6+58PDw8TEwMTExMjIxszMxc7OxdDQ
xNHRxO7u7tnZ2dnZ2dnZ2dnZ2dnZ2dnZ2SH5BAEKAD8ALAAAAAAeAB4AAAbQ
wJ9wSCwaj8ikcsksuprQX+cQZeYyAMYq+apSAFmkR1Aom89owwAcQMyMF7B8
Tq8DCDHjGM0/q9luRzI2ODg3NTRKX2FJLCYpJTBLWFpKGAsNCiBLU0wbERYR
GBwaKklPS58WFRMSDh8oIS1VQ6oWtxMPDpq0Qra3wKKkplG/wKutr7GznqDH
z7m7m83P1bfCGCdKxta3FREQCSLbzt3Bo9nk5hbRvNTVrK6wsk3c16OlVcbt
07Sq8cro9VIlLF+vIZcy9Ts45MQIEgIZSjQSBAA7
}

image create photo autoplay_on -data {
R0lGODlhHgAeAKUhAAAAAAMDAwcHBxAQEBsbGx8fHyIiIiQkJC8vLzo6OkRv
EV5eXmxsbHJycl+KLHR0dHZ2doGBgYWFhYaGhnukS5iYmJmZmZubm6amppm6
cbW1tanGhr29vcPDw8TExMDVptrlzv//////////////////////////////
////////////////////////////////////////////////////////////
/////////////////////////////////yH5BAEKAD8ALAAAAAAeAB4AAAav
wJ9wSCwaj8ikcskcMg6appRRsEibDIEhgsQ8vuCw+JsAABKSI8PMbrvfAKhx
Da+75cXLYs/v+/cIZggNHldJDAEDEEogG44fSwwEExxKDgqYGR+QSBUMHUuX
mKMbhkaiowoUGZqmQqipmZumsLGkhrW2qqycobq/mr1Iub+ppUnExZjHw8qx
q63IzsZNyanBUtYUj7jFzN2xGSDjrj+oFOjCrqjf5UIfjhsg7vRJQQA7
}

image create photo tb_windows -data {
R0lGODlhHgAeAMZkAIKCgoeHh4iIiImJiYqKiouLi4yMjI6Ojo+Pj5CQkJKS
kpSUlJWVlZeXl5iYmJmZmZqampubm5ycnJ2dnZ6enp+fn6CgoKGhoaKioqOj
o6SkpKWlpaampqenp6qqqqurq6ysrK2tra6urq+vr7CwsLGxsbOzs7W1tbm5
ubq6uru7u7y8vL29vb6+vr+/v8DAwMHBwcLCwsPDw8TExMXFxcbGxsfHx8jI
yMnJycrKysvLy8zMzM3Nzc7Ozs/Pz9DQ0NHR0dLS0tPT09TU1NXV1dbW1tfX
19jY2NnZ2dra2tvb29zc3N3d3d7e3t/f3+Dg4OHh4eLi4uPj4+Tk5OXl5ebm
5ufn5+jo6Onp6erq6uvr6+zs7O3t7e7u7u/v7/Dw8PHx8fLy8vPz8/T09P//
////////////////////////////////////////////////////////////
/////////////////////////////////////////////////yH5BAEKAH8A
LAAAAAAeAB4AAAf+gH+Cg4SFhoeEAwECjAGOj5CLBYiDCxIeIyUkm5ydJCMf
FQ6UfxUpRk9Qqk+srKtPTkcrF6QdO1RbWltbWVRQTsDBTUkvFKQeQ1ZaWVlX
TzwyMdIx0TEwJhEAlB9FV7laVEEhFRocHRzo6BsYFhXuFBEMgyJHV1z3TjUr
PFe6u9+6/PFysuKBIBFIsnRZmM+GEWYQs2DBEhGilBmj/oRIosWLxyc1ciTJ
omUZxJLLUGq5KO+PiCRbvsgEqUNJll0q7wFcBuWFgoNKtoAB84XJjB1LburU
5aWLzl1YmKg4IGjEEi5hwnw5AkMHky1cFt7j4tHp2CpFUFD9Q4JJlzD+YLgM
aaGjCdmyCz02dYrFyQ8UCQSVaOIlTJcrQFjocNJFJt6FYrNEObIjxc8/JZx4
+ZJFyg8WO550Gfqli5aJE5tNUUKEx4oFghlzqSJFSAseULyA0ZqlCpUpwKVA
YWKEyI8WLTPzokKlyIseUL7A5eKrlRMmS5AYMTIERgPBTCZasXIkho8ouw9D
acJEyZIlSpQkSaLkCA0IgkgsuYKFf5IZP0gBhhdYSNHEe/MpwQR2TAxjA35/
jICEMiUxUQMQAm5RxS9NsLcEE6w4kcoSN0AIQhBVjNWEDRge9psUUcSoShRS
1CiFEzpIIIgEH8iwQw89yHCCDk/0d8UV441rxx8WVhyJxRQ+GCMIAwYIsEgA
CLjgBEUVMVPSSVX8YAElBKiwBBb/pLkLF2vOxgMtlJQQhBa7DWXnUFll9YUU
MYxJyQYsKCEFc4QWSugTQJAwASkUSDDBoxNQIOmkkz5KwaKkZKrpppz+EQgA
Ow==
}

# image create photo finish_off -data ....
# image create photo finish_on -data ....
### Replaced by autoplay_


###### Main Button Bar ########

set bb .main.button
frame $bb -relief flat
button $bb.start -image tb_start -command ::move::Start
button $bb.back -image tb_prev -command ::move::Back
button $bb.forward -image tb_next -command ::move::Forward
button $bb.end -image tb_end -command ::move::End
frame $bb.space -width 15

# The go-into-variation button is a menubutton.
# It has a bug - Press button so vars are displayed, then use wheelmouse to change board position.
# -> Button remains in pressed state (and draws all vars) until focus is lost from .main
menubutton $bb.intoVar -image tb_invar -menu $bb.intoVar.menu
menu $bb.intoVar.menu -tearoff 0 -font font_Regular

button $bb.exitVar -image tb_outvar -command {
   set ::pause 1
   ::move::ExitVar
}

bind $bb.exitVar <Button-3> {
   set ::pause 1
   while {[sc_var level] > 1} {
     sc_var exit
   }
   ::move::ExitVar
}

button $bb.addVar -image tb_addvar -command {
    if {[sc_pos isAt vstart]  &&  [sc_pos isAt vend]} {
      return
    }

    set endmove {}
    if {[sc_pos isAt vend]} {
      # Create new var with last move, and enter into it
      set endmove [sc_game info previousMoveUCI]
    }

    sc_game undoPoint
    sc_var create

    if {$endmove != {}} {
      sc_move addSan $endmove
    }

    updateBoard -pgn
}

button $bb.autoplay -image autoplay_off -command toggleAutoplay
button $bb.trial    -image tb_trial     -command {setTrialMode toggle}
button $bb.flip     -image tb_flip      -command toggleRotateBoard
button $bb.windows  -image tb_windows   -command {raiseAllWindows 1}

# Right-click raises .splash
bind $bb.windows <Button-3> {
  wm deiconify .splash
  raise .splash
  break
}

# Right-click Autoplays all games in filter
bind $bb.autoplay <Button-3> {toggleAutoplay 2 ; break}

# Right-click adds a null move and enters trial mode
bind $bb.trial    <Button-3>  {setTrialMode toggleNull ; break}

::utils::tooltip::Set $bb.autoplay [tr AutoPlay]
::utils::tooltip::Set $bb.trial [tr TrialMode]
::utils::tooltip::Set $bb.flip [tr FlipBoard]
::utils::tooltip::Set $bb.windows [tr RaiseWindows]

foreach i {start back forward end intoVar exitVar addVar autoplay flip windows trial} {
  $bb.$i configure -relief flat -border 1 -highlightthickness 0 -takefocus 0
  # bind $bb.$i <Any-Enter> "+$bb.$i configure -relief groove"
  # bind $bb.$i <Any-Leave> "+$bb.$i configure -relief flat; statusBarRestore %W; break"
}

pack $bb.start $bb.back $bb.forward $bb.end \
     $bb.space $bb.exitVar $bb.intoVar $bb.addVar \
     $bb.autoplay $bb.trial $bb.flip $bb.windows \
        -side left -pady 1 -padx 0 -ipadx 2 -ipady 2

### Change the size of the button bar, but looks kindof awful

proc resizeButtonBar {{s +}} {
  image create photo tempimage
  set height [image height tb_prev]
  if {$s != "+"} {
      set height [expr $height / 2]
  } else {
      set height [expr $height * 2]
  }
  foreach i {tb_flip tb_gameinfo autoplay_off autoplay_on tb_trial \
         tb_trial_on tb_start tb_prev tb_next tb_end tb_invar tb_outvar tb_addvar tb_windows} {
    tempimage blank
    if {$s != "+"} {
      ### half size
      tempimage copy $i -subsample 2
      # tempimage copy $i -from 10 10 26 26
    } else {
      ### twice size
      tempimage copy $i -zoom 2
    }
    $i configure -height $height -width $height
    $i blank
    $i copy tempimage
  }
}

if {$bigToolbar} {
  resizeButtonBar +
}

### Main Board Init

::board::new .main.board $boardSize $::gameInfo(showMaterial) 0 $::boardSTM $::gameInfo(showEval)
#.main.board.bd configure -relief solid -border 2
::board::showMarks .main.board $::gameInfo(showMarks)
if {$boardCoords} {
  set ::board::_coords(.main.board) $boardCoords
  ::board::coords .main.board
}

### Game Information Widget Init

autoscrollframe .main.gameInfoFrame text .main.gameInfo

.main.gameInfo configure -width 20 -wrap none -state disabled -cursor top_left_arrow -setgrid 1
# Siby: airy game info panel, without border
if {[::moderne::actif]} {
  .main.gameInfo configure -padx 14 -pady 8 -spacing1 2 -spacing3 2 \
      -background [::moderne::c surface] -borderwidth 0 -highlightthickness 0
  .main.gameInfoFrame configure -background [::moderne::c surface]
}

::htext::init .main.gameInfo

frame .main.gameInfoMini -height 2
pack [label .main.gameInfoMini.white -font font_Regular -cursor hand2] -side left
pack [label .main.gameInfoMini.black -font font_Regular -cursor hand2] -side right

### Context menu for main board
### allows customisation of board, gameinfo and a couple of windows

set m .main.gameInfo.menu
menu $m -tearoff 0 -background gray90

$m add checkbutton -label GInfoMenuBar -variable gameInfo(showMenu) -command showMenubar
$m add checkbutton -label GInfoToolBar -variable gameInfo(showTool) -command toggleToolbar
$m add checkbutton -label GInfoButtonBar -variable gameInfo(showButtons) -command toggleButtonBar
$m add checkbutton -label WindowsGameinfo -variable gameInfo(show) -command showGameInfo
$m add checkbutton -label GInfoEvalBar -variable gameInfo(showEval) -command ::board::toggleeval
$m add checkbutton -label GInfoStatusBar -variable gameInfo(showStatus) -command toggleStatus

$m add separator

$m add checkbutton -label GInfoShow -variable boardSTM -offvalue 0 -onvalue 1 -command {::board::togglestm .main.board}
$m add checkbutton -label OptionsMovesHighlightLastMove -variable ::highlightLastMove -offvalue 0 -onvalue 1 -command updateBoard

$m add checkbutton -label GInfoFEN -variable gameInfo(showFEN) -offvalue 0 -onvalue 1 -command {
  checkGameInfoHeight
  if {!$::gameInfo(show)} {
    toggleGameInfo
  }
}

$m add checkbutton -label GInfoHideNext \
    -variable gameInfo(hideNextMove) -offvalue 0 -onvalue 1 -command updateBoard

$m add command -label GInfoMaterial -command toggleMat
$m add command -label GInfoCoords -command toggleCoords

if { $::docking::USE_DOCKING } {
  foreach i {0 1 2 3 4 5 7 11 12} {
    $m entryconfigure $i -command "[.main.gameInfo.menu entrycget $i -command] ; resizeMainBoard"
  }
}

if {$::macOS} {
  set gameInfo(showMenu) 1
  $m entryconfigure 0 -state disabled
}

proc contextmenu {x y} {
  # hmmm - _drag(.main.board) has been noted to be left set > 0, and this menu wont post
  if {$::board::_drag(.main.board) < 0} {
    tk_popup .main.gameInfo.menu $x $y
  }
}

# Pop-up this menu with a right click on a few empty real estates (if not dragging)

if { !$::docking::USE_DOCKING } {
  bind .main <ButtonPress-3> {contextmenu %X %Y}
}
# Siby: no more middle click toggling the game info (a three-finger tap on
# a touchpad did it unnoticed)
bind .main.gameInfo <ButtonPress-3> {
  tk_popup .menu.options.ginfo %X %Y
}

# bind . <F9> {contextmenu %X %Y}

if { $macOS } {
  ### Macs with one button need (shooting)
  # bind . <Control-Button-1> {event generate . <Button-3> -x %x -y %y -button 3}
}

#   Updates the menus for moving into or deleting an existing variation.
#   Calls sc_var list and sc_var count to get the list of variations.

proc updateVarMenus {} {
  set m .menu.edit
  set b .main.button.intoVar
  set numVars [sc_var count]
  if {$numVars == 0} {
    $b configure -state disabled
    $m entryconfig 16 -state disabled ;# EditDelete
    $m entryconfig 17 -state disabled ;# EditFirst
    $m entryconfig 18 -state disabled ;# EditMain
  } else {
    $b configure -state normal
    $m entryconfig 16 -state normal
    $m entryconfig 17 -state normal
    $m entryconfig 18 -state normal
    $b.menu  delete 0 end
    $m.del   delete 0 end
    $m.first delete 0 end
    $m.main  delete 0 end
    set varList [sc_var list]
    set move [sc_game info nextMove]
    set showLongVars [expr {[sc_pos location] + 1 ==  [sc_game info halfmoves]}]
    if {$move == ""} { set move "($::tr(empty))" }
    $b.menu add command -label "0: $move" -command "sc_move forward; updateBoard" -underline 0
    for {set i 0} {$i < $numVars} {incr i} {
      set move [lindex $varList $i]
      set state normal
      if {$move == ""} {
	set move "($::tr(empty))"
	set state disabled
      } elseif {$showLongVars} {
        # Show more moves if at game end
	sc_var moveInto $i
	append move [getNextMoves 2]
	sc_var exit
      }
      set str "[expr {$i + 1}]: $move"
      $b.menu  add command -label $str -command "sc_var moveInto $i; updateBoard" -underline 0
      $m.del   add command -label $str -command "sc_game undoPoint ; sc_var delete $i; updateBoard -pgn"
      $m.first add command -label $str -command "sc_game undoPoint ; sc_var first $i; updateBoard -pgn"
      $m.main  add command -label $str -command "sc_game undoPoint ; sc_var promote $i; updateBoard -pgn" -state $state
    }
  }
}
################################################################################
# added by Pascal Georges
# returns a list of num moves from main line following current position
################################################################################
proc getNextMoves { {num 4} } {
  set tmp ""
  set count 0
  while { [sc_game info nextMove] != "" && $count < $num} {
    append tmp " [sc_game info nextMove]"
    sc_move forward
    incr count
  }
  sc_move back $count
  return $tmp
}
################################################################################
#  Pascal Georges :
# displays a box with main line and variations for easy selection with keyboard
################################################################################
### Siby: the choice of the next move where there are variations, as in
### ChessBase: the main move first, then the variations; Up/Down to
### choose, Enter or Right to play it, Escape (or Left) to stay
proc showVars {} {
  # No need to display an empty menu
  if {[sc_var count] == 0} {
    return
  }
  if {[sc_var count] == 1 && [sc_game info nextMove] == ""} {
    # There is only one variation and no main line, so enter it
    sc_var moveInto 0
    updateBoard
    return
  }
  set w .variations
  if {[winfo exists $w]} {
    raiseWin $w
    return
  }
  set T [list ::moderne::tr]
  # the moves offered: {index SAN}, the main move (index 0) first
  set num [sc_pos moveNumber]
  # (not with expr: "33." is read as the number 33.0, "33.0Bg5" on screen)
  if {[sc_pos side] eq "white"} { set prefixe "$num." } else { set prefixe "$num..." }
  set coups {}
  set principal [sc_game info nextMoveNT]
  if {$principal ne ""} { lappend coups [list 0 $principal] }
  set i 0
  foreach san [sc_var list] {
    incr i
    lappend coups [list $i [expr {$san eq "" ? "([{*}$T vide empty])" : $san}]]
  }
  toplevel $w -background [::moderne::c surface]
  wm withdraw $w
  wm title $w [{*}$T Variantes Variations]
  wm transient $w .
  wm resizable $w 0 0
  set f [frame $w.f -background [::moderne::c surface] -padx 18 -pady 14]
  pack $f -fill both -expand 1
  set ::variationsChoix {}
  set k 0
  foreach c $coups {
    lassign $c n san
    set fig $san
    catch {set fig [::moderne::bilan::figurine $san]}
    set l [label $f.c$k -text "$prefixe$fig" -anchor w -font font_Regular -padx 12 -pady 6 \
        -background [::moderne::c surface] -foreground [::moderne::c texte]]
    pack $l -fill x -pady 1
    # (the main move apart, as in ChessBase)
    if {$k == 0 && $n == 0 && [llength $coups] > 1} {
      frame $f.sep -height 1 -background [::moderne::c bordure]
      pack $f.sep -fill x -pady 6
    }
    # (the box can open under a still pointer: only a real move of the
    # mouse chooses, never the hover the box opened under, 2026-11-03)
    bind $l <Motion> [list variationsSurvol $k %X %Y]
    bind $l <ButtonRelease-1> [list enterVar $n]
    lappend ::variationsChoix $n
    incr k
  }
  label $f.aide -anchor w -font font_Small -background [::moderne::c surface] -foreground [::moderne::c texteDoux] \
      -text [{*}$T "↑↓ choisir · Entrée ou → jouer · ← reculer · Échap annuler" "↑↓ choose · Enter or → play · ← back · Esc cancel"]
  pack $f.aide -fill x -pady {10 0}
  ttk::button $f.annuler -text [{*}$T Annuler Cancel] -command {variationsFermer 0}
  pack $f.annuler -anchor e -pady {10 0}
  variationsChoisir 0
  set ::variationsPointeur [winfo pointerxy .]
  bind $w <Return> {enterVar}
  bind $w <KP_Enter> {enterVar}
  bind $w <Right> {enterVar}
  bind $w <Up> {variationsPas -1}
  bind $w <Down> {variationsPas 1}
  for {set j 1} {$j <= 9 && $j < [llength $coups]} {incr j} {
    bind $w <KeyPress-$j> [list enterVar [lindex $::variationsChoix $j]]
  }
  # Left (or the wheel up): back one move, as without the box; Escape:
  # stay. The keyboard goes back to the main window either way (the arrows
  # did nothing after Left, 2026-10-31).
  bind $w <Left> {variationsFermer 1}
  bind $w <Escape> {variationsFermer 0}
  bind $w <Button-4> {variationsFermer 1}
  bind $w <Button-5> {enterVar}
  bind $w <MouseWheel> {if {%D > 0} {variationsFermer 1} else {enterVar}}
  # over the notation (where the moves are read), not over the board;
  # else beside the board
  update idletasks
  set n {}
  foreach x {.pgnWin.text .pgnWin} { if {$n eq {} && [winfo exists $x] && [winfo ismapped $x]} { set n $x } }
  if {$n ne {}} {
    set x [expr {[winfo rootx $n] + ([winfo width $n] - [winfo reqwidth $w]) / 2}]
    set y [expr {[winfo rooty $n] + 40}]
  } else {
    set b .main.board
    if {![winfo ismapped $b]} { set b . }
    set x [expr {[winfo rootx $b] + [winfo width $b] + 12}]
    set y [expr {[winfo rooty $b] + 40}]
  }
  # (moved by the user once: where it was left, Yosha 2026-11-09)
  if {[info exists ::variationsPos] && [llength $::variationsPos] == 2} {
    lassign $::variationsPos x y
    set y [expr {min($y, [winfo screenheight $w] - [winfo reqheight $w])}]
  }
  set x [expr {min($x, [winfo screenwidth $w] - [winfo reqwidth $w])}]
  wm geometry $w +[expr {max(0, $x)}]+[expr {max(0, $y)}]
  set ::variationsPlace [list [expr {max(0, $x)}] [expr {max(0, $y)}]]
  wm deiconify $w
  catch {
    focus $w
    grab $w
  }
  update
}

### The box's place kept when the user moved it (it opens there next time)
proc variationsRetenir {} {
  set w .variations
  if {![winfo exists $w] || ![winfo ismapped $w]} { return }
  set p [list [winfo rootx $w] [winfo rooty $w]]
  # (the frame's own offset left aside: moved by more than a few pixels)
  if {[info exists ::variationsPlace] && [llength $::variationsPlace] == 2} {
    lassign $::variationsPlace x0 y0
    lassign $p x y
    if {abs($x - $x0) < 40 && abs($y - $y0) < 60} { return }
  }
  set ::variationsPos [list [lindex [split [wm geometry $w] +] 1] [lindex [split [wm geometry $w] +] 2]]
}

### Closes the variations' choice; recul: back one move as well
proc variationsFermer {recul} {
  catch variationsRetenir
  catch {grab release .variations}
  catch {destroy .variations}
  if {$recul} { catch {::move::Back} }
  after idle {focus -force .main}
}

### The mouse over row k: chosen only once the pointer has moved since the
### box opened
proc variationsSurvol {k X Y} {
  if {[info exists ::variationsPointeur]} {
    lassign $::variationsPointeur x0 y0
    if {abs($X - $x0) < 3 && abs($Y - $y0) < 3} { return }
    unset ::variationsPointeur
  }
  variationsChoisir $k
}

### Row k of the variations' choice highlighted
### Up / Down in the variations box, round from one end to the other
### (Yosha 2026-11-18)
proc variationsPas {d} {
  set n [llength $::variationsChoix]
  if {$n} { variationsChoisir [expr {($::variationsSel + $d + $n) % $n}] }
}
proc variationsChoisir {k} {
  set f .variations.f
  if {![winfo exists $f]} { return }
  set ::variationsSel $k
  set i 0
  while {[winfo exists $f.c$i]} {
    if {$i == $k} {
      $f.c$i configure -background [::moderne::c selection] -foreground #ffffff
    } else {
      $f.c$i configure -background [::moderne::c surface] -foreground [::moderne::c texte]
    }
    incr i
  }
}

proc enterVar {{n {}}} {
  if {$n == {}} {
    if {![info exists ::variationsSel]} { set ::variationsSel 0 }
    set n [lindex $::variationsChoix $::variationsSel]
  }
  if {[winfo exists .variations]} { catch variationsRetenir ; destroy .variations }
  # (Siby: a choice made for another position, the board having moved
  # meanwhile, e.g. a variation arrow of the board clicked as the game
  # changed: nothing done, not "No such variation!", Yosha 2026-12-01
  # looking at several games in a row)
  if {![string is integer -strict $n] || $n < 0 || $n > [sc_var count] || ($n == 0 && [sc_pos isAt vend])} {
    catch {::moderne::journal "Siby: variation $n asked, [sc_var count] here: nothing done"}
    after idle {focus -force .main}
    return
  }
  if {$n == 0} {
    sc_move forward; updateBoard -animate
  } else  {
    sc_var moveInto [expr $n - 1]; updateBoard -animate
  }
  # (Siby: the chosen move's sound)
  catch ::moderne::sons::dejaJoue
  # need to use "-force" to keep keyboared bindings after wheelmouse
  after idle {focus -force .main}
}

### Dialog box for editing "My Player Names"
### to know when to flip the board

proc editMyPlayerNames {} {
  global myPlayerNames
  set w .editMyPlayerNames
  if {[winfo exists $w]} {
    raiseWin $w
    return
  }
  toplevel $w
  wm state $w withdrawn
  wm title $w "[tr OptionsNames]"
  pack [frame $w.b] -side bottom -fill x

  frame $w.desc -borderwidth 0
  set height [expr {$::language == "E" ? 3 : 8}]
  text $w.desc.text -width 50 -height $height -wrap word
  $w.desc.text insert end [string trim $::tr(MyPlayerNamesDescription)]
  $w.desc.text configure -state disabled
  pack $w.desc -side top -fill x
  pack $w.desc.text -fill both -expand yes

  frame $w.f -borderwidth 0
  text $w.f.text -width 50 -height 10 -wrap none -highlightthickness 0
  foreach name $myPlayerNames {
    $w.f.text insert end "$name\n"
  }
  pack $w.f -side top -fill both -expand yes
  pack $w.f.text -fill both -expand yes
  button $w.b.white -text $::tr(White) -command {
    .editMyPlayerNames.f.text insert end "[sc_game info white]\n"
  }
  button $w.b.black -text $::tr(Black) -command {
    .editMyPlayerNames.f.text insert end "[sc_game info black]\n"
  }
  button $w.b.help -text $::tr(Help) \
      -command {helpWindow Options MyPlayerNames}
  button $w.b.ok -text OK -command editMyPlayerNamesOK
  button $w.b.cancel -text $::tr(Cancel) -command "destroy $w"
  pack $w.b.cancel $w.b.ok -side right -padx 5 -pady 5
  pack $w.b.white $w.b.black $w.b.help -side left -padx 5 -pady 5

  bind $w <Escape> "destroy $w"
  update
  placeWinOverParent $w .
  wm state $w normal
  update
}

proc editMyPlayerNamesOK {} {
  global myPlayerNames
  set w .editMyPlayerNames
  set text [string trim [$w.f.text get 1.0 end]]
  set myPlayerNames {}
  foreach name [split $text "\n"] {
    set name [string trim $name]
    if {[string match "\"*\"" $name]} {
      set name [string trim $name "\""]
    }
    if {$name != ""} { lappend myPlayerNames $name }
  }
  destroy $w
}

proc getMyPlayerName {} {
  global myPlayerNames
  return [string trim [lindex $myPlayerNames 0] {*?}]
}

#   Check if either player in the current game has a name that matches
#   a pattern in the specified list and if so, flip the board if
#   necessary to show from that players perspective.

set ::flippedForPlayer 0

proc flipBoardForPlayerNames {} {
  global myPlayerNames

  set board .main.board
  set white [sc_game info white]
  set black [sc_game info black]
  foreach pattern $myPlayerNames {
    if {[string match $pattern $white]} {
      ::board::flip $board 0
      set ::flippedForPlayer 0
      return
    }
    if {[string match $pattern $black]} {
      ::board::flip $board 1
      set ::flippedForPlayer 1
      return
    }
  }
  # Siby: a game from a set-up position (an exercise, an endgame): the side
  # to move at the start at the bottom (option, on by default, Yosha
  # 2026-11-09); a normal game starts with White anyway
  if {![info exists ::moderne::traitEnBas]} { set ::moderne::traitEnBas 1 }
  if {$::moderne::traitEnBas && ![catch {sc_game startPos} fen] && $fen ne {}} {
    set noirs [expr {[lindex $fen 1] eq "b"}]
    ::board::flip $board $noirs
    set ::flippedForPlayer $noirs
    # (also the database's remembered orientation: ::board::flip notes it
    # only when it turns the board, and the game list puts it back)
    set ::glistFlipped([sc_base current]) $noirs
    return
  }
  # This is a little tricky... but not too important
  # If previously we flipped, revert back
  if {$::flippedForPlayer} {
    ::board::flip $board 0
  }
  set ::flippedForPlayer 0
}

# updateBoard:
#    Updates the main board. Also updates the navigation buttons, disabling
#    those that have no effect at this point in the game.
#    Also ensure all menu settings are up to date.
#    If a parameter "-pgn" is specified, the PGN text is also regenerated.
#    If a parameter "-animate" is specified, board changes are animated.
#
#    It is now broken into a few parts, with the later two delayed till we're idle

### A navigation button available or not. Siby: a dimmed icon instead of
### the disabled state (Windows draws disabled images hatched); a click on
### it does nothing anyway (start / end of the game)
proc boutonNav {b img actif} {
  if {[llength [info commands ::moderne::actif]] && [::moderne::actif] && "${img}_dim" in [image names]} {
    $b configure -state normal -image [expr {$actif ? $img : "${img}_dim"}]
  } else {
    $b configure -state [expr {$actif ? "normal" : "disabled"}]
  }
}

proc updateBoard {args} {
  global boardSize selectedSq

  set pgnNeedsUpdate 0
  set animate 0
  # Siby: game against an engine: a piece of the player's selected (or
  # held) while the engine thinks stays selected when its move arrives,
  # so that releasing it or clicking the target square plays the move
  set garde -1
  if {$selectedSq >= 0 && [winfo exists .serGameWin] && ![catch {::moderne::premove::moi} moi]} {
    set p [string index [sc_pos board] $selectedSq]
    if {$p ne "." && $p ne "" && ([string is upper $p] ? "w" : "b") eq $moi} { set garde $selectedSq }
  }
  set selectedSq -1 ; # necessary for bugfix ?
  foreach arg $args {
    if {! [string compare $arg "-pgn"]} { set pgnNeedsUpdate 1 }
    if {! [string compare $arg "-header"]} { set pgnNeedsUpdate 2 }
    if {! [string compare $arg "-animate"]} { set animate 1 }
    if {! [string compare $arg "-switch"]} { set ::pgn::prevOffset 0 }
  }

  # Seems needed. eg - annotating game, vars don't get added if the below is omitted
  if {$pgnNeedsUpdate} { ::pgn::Refresh $pgnNeedsUpdate }

  # Remove marked squares informations.
  # (This must be done _before_ updating the board!)
  ::board::mark::clear .main.board

  # wtf ! is this doing here ?
  # it does nothing generally as resize2 returns straight away
  # ::board::resize .main.board $boardSize

  ::board::update .main.board [sc_pos board] $animate
  ::board::material .main.board
  if {$garde >= 0} {
    set selectedSq $garde
    ::board::highlightSquare .main.board $garde $::highcolor
    catch {::moderne::prise::majPoints}
  }

  after cancel updateBoard2
  after cancel $::updateBoard3_id

  update idletasks

  after idle updateBoard2
  set ::updateBoard3_id [after idle updateBoard3 $pgnNeedsUpdate]
}

set updateBoard3_id {}

proc updateBoard2 {} {
  # Draw arrows and marks, color squares:
  # (program flow  between here and ::board::mark::drawAll is a little convolute)

if  {$::gameInfo(showMarks)} {
  foreach {cmd discard duplicate} [::board::mark::getEmbeddedCmds [sc_pos getComment]] {
    set type   [lindex $cmd 0]
    set square [::board::sq [lindex $cmd 1]]
    set color  [lindex $cmd end]
    if {[llength $cmd] < 4} { set cmd [linsert $cmd 2 ""] }
    set dest   [expr {[string match {[a-h][1-8]} [lindex $cmd 2]] \
          ? [::board::sq [lindex $cmd 2]] : [lindex $cmd 2]}]
    # add mark to board
    ::board::mark::add .main.board $type $square $dest $color
  }
}

  # Update the status of each navigation button:
  boutonNav .main.button.start   tb_start [expr {![sc_pos isAt start]}]
  boutonNav .main.button.end     tb_end   [expr {![sc_pos isAt end]}]
  boutonNav .main.button.back    tb_prev  [expr {![sc_pos isAt vstart]}]
  boutonNav .main.button.forward tb_next  [expr {![sc_pos isAt vend]}]
  # Cannot add a variation to an empty line:
  if {[sc_pos isAt vstart]  &&  [sc_pos isAt vend]} {
    .menu.edit entryconfig [tr EditAdd] -state disabled
    .menu.edit entryconfig [tr EditPasteVar]  -state disabled
    .main.button.addVar configure -state disabled
  } else {
    .menu.edit entryconfig [tr EditAdd] -state normal
    .menu.edit entryconfig [tr EditPasteVar] -state normal
    .main.button.addVar configure -state normal
  }

  # FICS examine mode
  if {$::fics::playing == 2} {
    .main.button.back    configure -state normal
    .main.button.forward configure -state normal
    .main.button.start   configure -state normal
    .main.button.end     configure -state normal
  }

  updateVarMenus
  if {[sc_var level] == 0} {
    .main.button.exitVar configure -state disabled
  } else {
    .main.button.exitVar configure -state normal
  }
  wm withdraw .tooltip

}

proc updateBoard3 {pgnNeedsUpdate} {

  if {![sc_base inUse]  ||  $::trialMode  ||  [sc_base isReadOnly]} {
    .main.tb.save configure -state disabled
    if {[winfo exists .glistWin.b.save]} {
      .glistWin.b.save configure -state disabled
    }
  } else {
    .main.tb.save configure -state normal
    if {[winfo exists .glistWin.b.save]} {
      .glistWin.b.save configure -state normal
    }
  }

  updateGameinfo

  #TODO
  #Each function should be safe and check the appropriate "winfo exists" at the start
  #Change the order of refreshs: for example ::pgn::Refresh should be done before UpdatePlayerPhotos

  updatePlayerPhotos
  ::epd::updateEpdWins
  if {$pgnNeedsUpdate != "2"} {
    #  pgnNeedsUpdate == 2 is header only
    updateAnalysisWindows
  }
  ::utils::graph::updateMove

  ::commenteditor::Refresh
  if {[::tb::isopen]} {
    ::tb::results
    # how do we de-priortise this ? ::http::wait ??
    # after cancel ::tb::results
    # after idle   ::tb::results
  }
  # updateMenuStates

  # Show a warning message in the statusbar if Fics is playing
  # The statusbar is updated by moveEntry_Clear
  if {[winfo exists .fics] && ![sc_pos isAt end] && ($::fics::playing==1 || $::fics::playing==-1)} {
    moveEntry_Clear
    set ::statusBar "Fics: warning, board doesn't show current game position"
    .main.statusbar configure -foreground red3
  } else {
    .main.statusbar configure -foreground black
    moveEntry_Clear
  }

  if {[winfo exists .twinchecker]} { updateTwinChecker }
  ::pgn::Refresh $pgnNeedsUpdate
  if {[winfo exists .bookWin]} { ::book::refresh }
  if {[winfo exists .bookTuningWin]} { ::book::refreshTuning }

  # Refresh tree last because it is slowest. Side effects ?
  ::tree::refresh
  # Siby: opening libraries that follow the board
  catch {::moderne::biblio::suivre}
  catch {::moderne::prepa::suivreArbres}
  catch {::moderne::barres::redessiner}
}

proc updateGameinfo {} {
  global gameInfo

  ### Only one of .main.gameInfo and .main.gameInfoMini are ever gridded at the one time, but we update them both
  # The two gameInfoMini player labels are padded with "  --  " and "(result)" to save widget complexity

  .main.gameInfo configure -state normal
  .main.gameInfo delete 0.0 end
  ::htext::display .main.gameInfo [sc_game info -hide $gameInfo(hideNextMove) \
      -material 0 \
      -cfull $gameInfo(fullComment) \
      -fen $gameInfo(showFEN) -tb $gameInfo(showTB)]
  if {$gameInfo(wrap)} {
    .main.gameInfo configure -wrap word
    .main.gameInfo tag add wrap 1.0 end
  } else {
    .main.gameInfo configure -wrap none
  }
  .main.gameInfo configure -state disabled

  set white [sc_game tags get White]
  .main.gameInfoMini.white configure -text "$white  --  "

  if {$white == "?"} {
    bind .main.gameInfoMini.white <ButtonRelease-1> "if {\[::moderne::actif\]} {::moderne::infos::ouvrir white} else {gameSave -1 white}"
  } else {
    bind .main.gameInfoMini.white <ButtonRelease-1> [list playerInfo $white raise]
  }

  set black "[sc_game tags get Black]"

  if {$black == "?"} {
    bind .main.gameInfoMini.black <ButtonRelease-1> "if {\[::moderne::actif\]} {::moderne::infos::ouvrir black} else {gameSave -1 black}"
  } else {
    bind .main.gameInfoMini.black <ButtonRelease-1> [list playerInfo $black raise]
  }

  set result [sc_game tags get Result]
  if {$result == "1"} {
    set black "$black  (1-0)"
  } elseif {$result == "0"} {
    set black "$black  (0-1)"
  } elseif {$result == "="} {
    set black "$black  (1/2-1/2)"
  }
  .main.gameInfoMini.black configure -text $black

}

proc checkGameInfoHeight {{init 0}} {
  ### only called at init and when showFEN or showTB is changed
  # OSX seems to refresh button bars very slowly, so to limit occasions this
  # happens, leave a little extra room down below
  .main.gameInfo configure -height [expr {5 + $::gameInfo(showFEN) + $::macOS}]
  # + ($::gameInfo(showTB) ? 1 : 0)
  if {!$init} { updateBoard }
}

checkGameInfoHeight 1

# Set up player photos:

image create photo photoW
image create photo photoB
label .main.photoW  -image photoW -anchor ne
label .main.photoB  -image photoB -anchor ne
if {$enableBackground} {
  .main.photoW configure -background $defaultBackground
  .main.photoB configure -background $defaultBackground
}

proc readPhotoFile {fname} {
  set oldcount [array size ::photo]
  if {! [file readable $fname]} { return }
  catch {source $fname}
  set newcount [expr {[array size ::photo] - $oldcount}]
  if {$newcount > 0} {
    ::splash::add "    Found $newcount photos in [file tail $fname]"
  }
}

# called by FIDE.spf

proc photo {player data} {
  #convert names tolower case and strip the first two blanks.
  set player [string tolower $player]
  set strindex [string first "\ " $player]
  set player [string replace $player $strindex $strindex]
  set strindex [string first "\ " $player]
  set player [string replace $player $strindex $strindex]
  set ::photo($player) $data
}

array set photo {}

### Read all Scid photo files (*.spf) in the data/user/config directories

::splash::add "Searching for player photos."

foreach photofile [glob -nocomplain -directory $scidDataDir "*.spf"] {
  readPhotoFile $photofile
}
foreach photofile [glob -nocomplain -directory $scidUserDir "*.spf"] {
  readPhotoFile $photofile
}
foreach photofile [glob -nocomplain -directory $scidConfigDir "*.spf"] {
  readPhotoFile $photofile
}
foreach photofile [glob -nocomplain -directory [file join $scidShareDir "photos"] "*.spf"] {
  readPhotoFile $photofile
}

### This is a freaking mess and generally has nothing to do with engines
### It is called by every player photo query - S.A.

# Try to change the engine name: ignore version number, try to ignore blanks
proc trimEngineName {engine} {
  set engine [sc_name retrievename $engine]
  set engine [string tolower $engine]
  if { [string first "deep " $engine] == 0 } {
    # strip "deep "
    set engine [string range $engine 5 end]
  }
  ### Previously only removed first two " ", but now remove all as some players have multipart names
  ### Might break some engine names though ??? - S.A.
  # eg "Green Light Chess" as "Greenlightchess"
  set engine [string map {{ } {}} $engine]
  set strindex [string first "," $engine]
  set slen [string len $engine]
  if { $strindex == -1 && $slen > 2 } {
    # seems to be a engine name
    # search until longest name matches an engine name
    set slen [string len $engine]
    for { set strindex $slen} {![info exists ::photo([string range $engine 0 $strindex])]\
          && $strindex > 2 } {set strindex [expr {$strindex - 1}] } { }
    set engine [string range $engine 0 $strindex]
  }
  return $engine
}

#   Updates the player photos in the game information area
#   for the two players of the current game.

proc updatePlayerPhotos {{force ""}} {
  global photo
  if {$force == "-force"} {
    # Force update even if it seems unnecessary. This is done
    # when the user selects to show or hide the photos.
    place forget .main.photoW
    place forget .main.photoB
  }
  if {! $::gameInfo(photos)} { return }

  ### Get photo from players
  set white [sc_game info white]
  set black [sc_game info black]
  catch { set white [trimEngineName $white] }
  catch { set black [trimEngineName $black] }
  if {[info exists ::photo($black)]} {
    if {[string match *.gif $::photo($black)]} {
        image create photo photoB -file [file join $::scidPhotosDir $::photo($black)]
    } else {
        image create photo photoB -data $::photo($black)
    }
    image create photo photoB2
    photoB2 copy photoB -subsample 2 2
    # force to update white, black size could be changed
  } else {
    image create photo photoB -data {}
    image create photo photoB2 -data {}
  }
  if {[info exists ::photo($white)]} {
    if {[string match *.gif $::photo($white)]} {
	image create photo photoW -file [file join $::scidPhotosDir $::photo($white)]
    } else {
	image create photo photoW -data $::photo($white)
    }
    image create photo photoW2
    photoW2 copy photoW -subsample 2 2
  } else {
    image create photo photoW -data {}
    image create photo photoW2 -data {}
  }

  mapPhotos

  bind .main.photoW <ButtonPress-1> togglePhotosSize
  bind .main.photoB <ButtonPress-1> togglePhotosSize
}

proc togglePhotosSize {} {
  set ::photosMinimized [expr !$::photosMinimized]
  mapPhotos
}

proc mapPhotos {} {
  if {!$::photosMinimized} {
    set distance [expr {[image width photoB]}]
    if { $distance < 10 } { set distance 80 }
    .main.photoB configure -image photoB -anchor ne
    place .main.photoB -in .main.gameInfo -x -0         -y 0 -relx 1.0 -relheight 1 -anchor ne
    .main.photoW configure -image photoW -anchor ne
    place .main.photoW -in .main.gameInfo -x -$distance -y 0 -rely 0.0 -relx 1.0 -relheight 1 -anchor ne
  } else  {
    if {[::board::isFlipped]} {
      .main.photoB configure -image photoW2 -anchor ne
      .main.photoW configure -image photoB2 -anchor ne
    } else {
      .main.photoB configure -image photoB2 -anchor ne
      .main.photoW configure -image photoW2 -anchor ne
    }
    place .main.photoB -in .main.gameInfo -x -0 -y 0 -relx 1.0 -relheight .5 -anchor ne
    place .main.photoW -in .main.gameInfo -x -0 -rely 0.51 -relx 1.0 -relheight .5 -anchor ne
  }

}
#########################################################
### Chess move input

# Globals for mouse-based move input:

# These three should be ::board::_selectedSq($w) etc instead of globals
set selectedSq -1
set currentSq -1
set bestSq -1

set EMPTY 0
set KING 1
set QUEEN 2
set ROOK 3
set BISHOP 4
set KNIGHT 5
set PAWN 6

################################################################################
#
################################################################################
proc getPromoPiece {} {
  global boardSize

  set w .promoWin
  set ::result 2 ; # queen
  if {$::fics::playing && $::fics::autopromote} {
     return $::result
  }
  set ::selectedSq -1
  toplevel $w
  ### wm transient doesnt work with non-docked mode and tkwait visibility
  ## But we need it for Cocoa macOS, which otherwise can place promo toplevel under .
  if {$::macOS} {
    wm transient $w .
  }
  wm title $w [::moderne::tr "Promotion" "Promotion"]
  wm resizable $w 0 0

  set col "w"
  if { [sc_pos side] == "black" } { set col "b" }
  set size [boardSize_plus_n -1]
  # OSX requires ttk::button because the png images get messed-up
  ttk::button $w.bq -image ${col}q$size -command "set ::result 2 ; destroy $w"
  ttk::button $w.br -image ${col}r$size -command "set ::result 3 ; destroy $w"
  ttk::button $w.bb -image ${col}b$size -command "set ::result 4 ; destroy $w"
  ttk::button $w.bn -image ${col}n$size -command "set ::result 5 ; destroy $w"
  pack $w.bq $w.br $w.bb $w.bn -side left
  bind $w <Escape> "set ::result 2 ; destroy $w"
  bind $w <Return> "set ::result 2 ; destroy $w"

  placeWinOverPointer $w
  ### hmmm... this update can cause the window to get dismissed before grab
  # update
  tkwait visibility $w
  grab $w
  tkwait window $w
  return $::result
}

# confirmReplaceMove:
#   Asks the user what to do when adding a move when a move already
#   exists.
#   Returns a string value:
#      "replace" to replace the move, truncating the game.
#      "var" to add the move as a new variation.
#      "cancel" to do nothing.

set addVariationWithoutAsking 0

proc confirmReplaceMove {} {
  global askToReplaceMoves trialMode selectedSq

  ### Now done later, as selectedSq is used by clearAllMoves to uncheck dragged (cancelled) moves
  # set ::selectedSq -1 ;# may fix a rare bug about move clicking S.A.

  if {$::addVariationWithoutAsking} { return var }

  if {$trialMode} { return replace }
  # Siby: clearer dialog, "don't ask again" remembers the choice
  if {[llength [info commands ::moderne::actif]] && [::moderne::actif]} {
    set ctrl [expr {[info exists ::moderne::coup::avecCtrl] && $::moderne::coup::avecCtrl}]
    set ::moderne::coup::avecCtrl 0
    if {! $askToReplaceMoves && !$ctrl} { return $::moderne::choixCoupExistant }
    set r [::moderne::coupExistant]
    if {$r eq "trial"} { set ::selectedSq -1 ; setTrialMode 1 ; return replace }
    if {$r eq "cancel"} { clearAllMoves ; return cancel }
    set ::selectedSq -1
    return $r
  }
  if {! $askToReplaceMoves} { return replace }

  # http://wiki.tcl.tk/1062
  option add *Dialog.msg.wrapLength 5i interactive
  # option add *Dialog.msg.font {Helvetica 10}

after 1 {
  # hack tk_dialog toplevel... Only way besides rewriting/customising the whole procedure
  if {$::macOS} {
    # For some reason mac button foreground systemPressedButtonTextColor is hard to read.
    # Default is button 2 (add variation)
    .dialog.button2 config -activeforeground [.dialog.button2 cget -foreground]
    # But dammit, this doesnt work on 8.6.9 Carbon... button color seems hardwired
  }
  # Escape button invokes Cancel
  wm protocol .dialog WM_DELETE_WINDOW {.dialog.button4 invoke}
  bind .dialog <Escape> {.dialog.button4 invoke}
}
  catch {tk_dialog .dialog "Siby: $::tr(ReplaceMove)?" \
        $::tr(ReplaceMoveMessage) {} 2 \
        $::tr(ReplaceMove) $::tr(NewMainLine) \
        $::tr(AddNewVar) [tr EditTrial] \
        $::tr(Cancel)} answer
  option add *Dialog.msg.wrapLength 3i interactive
  if {$answer == 0} { set ::selectedSq -1 ; return replace }
  if {$answer == 1} { set ::selectedSq -1 ; return mainline }
  if {$answer == 2} { set ::selectedSq -1 ; return var }
  if {$answer == 3} { set ::selectedSq -1 ; setTrialMode 1; return replace }

  # answer == 4
  clearAllMoves ; return cancel
}

### unused S.A.
# proc addNullMove {} { addMove null null }

#   Adds the move indicated by sq1 and sq2 if it is legal. If the move
#   is a promotion, getPromoPiece will be called to get the promotion
#   piece from the user.
#   If the optional parameter is "-animate", the move will be animated.

proc addMove { sq1 sq2 {animate ""}} {
  global EMPTY

  if {[winfo exists .fics] && $::fics::playing == -1 && ! $::fics::allow_premove} {
    # not player's turn
    return
  }

  # Siby: game against an engine over: no more moves
  if {![catch {::moderne::jeu::bloque} r] && $r} { return }
  # Siby: move played while the engine is thinking = premove
  if {![catch {::moderne::premove::intercepter $sq1 $sq2} r] && $r} { return }
  # Siby: replay training (the line's move, or taken back)
  if {![catch {::moderne::revision::intercepter $sq1 $sq2} r] && $r} { return }

  set nullmove [expr {$sq1 == "null"  &&  $sq2 == "null"}]

  # dont check for illegal move if playing fics && opponents move
  set allowPremove [expr {[winfo exists .fics] && $::fics::playing == -1}]
  if {!$allowPremove && !$nullmove  &&  [sc_pos isLegal $sq1 $sq2] == 0} {
    # Illegal move, but if it is King takes king then treat it as
    # entering a null move:
    set board [sc_pos board]
    set k1 [string tolower [string index $board $sq1]]
    set k2 [string tolower [string index $board $sq2]]
    if {$k1 == "k"  &&  $k2 == "k"} {
      set nullmove 1
    } else {
      return
    }
  }
  if {$nullmove && [sc_pos isCheck]} {
      # dont add null move in check or mate
      tk_messageBox -type ok -message [::moderne::tr "Un coup nul est interdit quand le roi est en échec." "Null Move while in Check is not allowed."] -parent .main.board -icon info
      return
  }

  if {[sc_pos isPromotion $sq1 $sq2] == 1} {
    # sometimes, addMove is triggered twice
    if { [winfo exists .promoWin] || [llength [.main.board.bd find withtag promoUI]] } { return }
    set ::moderne::prise::casePromo $sq1
    set avantPromo [sc_pos fen]
    set promo [getPromoPiece]
    # Siby: promotion canceled (click outside the offered pieces, or the
    # board moved to another position meanwhile)
    if {$promo eq "annule" || [sc_pos fen] ne $avantPromo} {
      catch {.main.board.bd delete promoUI}
      set ::selectedSq -1
      catch updateBoard
      return
    }
  } else {
    set promo $EMPTY
  }

  switch -- $promo {
    2 { set promoLetter "q"}
    3 { set promoLetter "r"}
    4 { set promoLetter "b"}
    5 { set promoLetter "n"}
    default {set promoLetter ""}
  }

  set san2 [::board::san $sq2] ; # from square
  set san1 [::board::san $sq1] ; # to square
  set moveUCI     $san2$san1$promoLetter
  set moveUCI_rev $san1$san2$promoLetter
  ### moveUCI seems to be used by serGame, novag *and* fics below, so standardise them a little S.A.

  if {[sc_pos isAt vend]} {
    if {$allowPremove} {
      ### Premove
      # we can't easily decide if isPromotion until the move is made,
      # so add the squares to ::premove and check then.
      set ::startArrowSquare $san2
      set ::gameInfo(showMarks) 1
      drawArrow $sq1 $::commenteditor::State(markColor)
      set ::fics::premove [list ${san2}${san1} $sq1 $sq2]
      return
    }
    set action replace
  } else {
    ### If this move already exists, don't duplicate it
    # (Siby: unless Ctrl is held down: the "a move already exists" window,
    # whose "New variation" puts the same move in a variation too, as
    # ChessBase allows; for exercises, Yosha 2026-11-20)
    set dupliquer [expr {[info exists ::moderne::coup::avecCtrl] && $::moderne::coup::avecCtrl}]
    set move [sc_game info nextMoveUCI]
    if { !$dupliquer && ([string compare -nocase $moveUCI $move] == 0 || \
	  [string compare -nocase $moveUCI_rev $move] == 0) && ! $nullmove } {
      sc_move forward
      updateBoard
      catch ::moderne::sons::dejaJoue
      ::tree::doTraining
      return
    }

    set varList [expr {$dupliquer ? {} : [sc_var list UCI]}]
    set i 0
    foreach { move } $varList {
	 if { [ string compare -nocase $moveUCI $move] == 0 } {
	   sc_var moveInto $i
	   updateBoard
	   catch ::moderne::sons::dejaJoue
	   ::tree::doTraining
	   return
	 }
	 incr i
    }
    set action [confirmReplaceMove]
  }

  if {$action == "cancel"} {
    return
  }

  sc_game undoPoint

  if {$action == "mainline" || $action == "var"} {
    sc_var create
  }

  if {$nullmove} {
    sc_move addSan null
  } else {
    # if {[winfo exists .commentWin]} { .commentWin.cf.text delete 0.0 end }
    sc_move add $sq1 $sq2 $promo
    set san [sc_game info previous]
    if {$action == "mainline"} {
      sc_var exit
      sc_var promote [expr {[sc_var count] - 1}]
      sc_move forward 1
    }

    ### We need to do this incase moveUCI move was back to front because of reverse order square presses (eg e4e2)
    set moveUCI [sc_game info previousMoveUCI]

    ::fics::checkAdd

    if {[winfo exists .serGameWin]} {
      set ::sergame::lastPlayerMoveUci $moveUCI
      # Siby: the engine replies right away (instead of waiting up to
      # one second, taken from the user's clock)
      after cancel ::sergame::engineGo
      after 20 ::sergame::engineGo
    } else {
      set ::sergame::lastPlayerMoveUci ""
    }

    if {$::novag::connected} {
      ::novag::addMove $moveUCI
    }

    after idle [list ::utils::sound::AnnounceNewMove $san]
  }

  moveEntry_Clear
  updateBoard -pgn $animate

  ::tree::doTraining
}

# addSanMove
#   Like addMove above, but takes the move in SAN notation instead of
#   a pair of squares.
#
proc addSanMove {san {animate ""} {noTraining ""}} {
  set move [sc_game info nextMoveNT]
  if { [ string compare -nocase $san $move] == 0 } {
       sc_move forward
       updateBoard
       catch ::moderne::sons::dejaJoue
       return
  }
  set varList [sc_var list]
  set i 0
  foreach { move } $varList {
       if { [ string compare -nocase $san $move] == 0 } {
               sc_var moveInto $i
               updateBoard
               catch ::moderne::sons::dejaJoue
               return
       }
       incr i
  }

  if {[sc_pos isAt vend]} {
    set action replace
  } else {
    set action [confirmReplaceMove]
  }

  if {$action == "cancel"} {
    return
  }

  sc_game undoPoint

  if {$action == "var" || $action == "mainline"} {
    sc_var create
  }

  # if {[winfo exists .commentWin]} { .commentWin.cf.text delete 0.0 end }
  sc_move addSan $san
  ::fics::checkAdd
  if {$action == "mainline"} {
    sc_var exit
    sc_var promote [expr {[sc_var count] - 1}]
  }
  moveEntry_Clear
  updateBoard -pgn $animate
  ::utils::sound::AnnounceNewMove $san
  if {$noTraining != "-notraining"} {
    ::tree::doTraining
  }
}

# enterSquare:
#   Called when the mouse pointer enters a board square.
#   Finds the best matching square for a move (if there is a
#   legal move to or from this square), and colors the squares
#   to indicate the suggested move.
#
proc enterSquare { square } {
  global currentSq bestSq bestcolor selectedSq suggestMoves
  set currentSq $square
  if {$selectedSq == -1} {
    set bestSq -1
    if {$suggestMoves} {
      set bestSq [sc_pos bestSquare $square]
    }
    if {[expr {$bestSq != -1}]} {
      ::board::highlightSquare .main.board $square $bestcolor
      ::board::highlightSquare .main.board $bestSq $bestcolor
    }
  }
}

#    Called when the mouse pointer leaves a board square.
#    Recolors squares to normal (lite/dark) color.

proc leaveSquare { square } {
  if {$::bestSq != -1} {
    ::board::update .main.board
  }
}

#    Called when the left mouse button is pressed on a square.
#    Sets that square to be the selected square.

proc pressSquare {square confirm} {

  global selectedSq highcolor

  set ::addVariationWithoutAsking $confirm

  if { [winfo exists .fics] && $::fics::playing == -1 && !$::fics::allow_premove} { return } ;# not player's turn

  # if training with calculations of var is on, just log the event
  if { [winfo exists .calvarWin] } {
    ::calvar::pressSquare $square
    return
  }

  # (Siby: a piece that can move: the side to move's, or the player's for
  # a premove)
  set c [string index [sc_pos side] 0]  ;# will be "w" or "b"
  set p [string index [::board::piece .main.board $square] 0] ;# "w", "b" or "e"
  set mien [expr {$c == $p || (![catch {::moderne::premove::piece $p} r] && $r)}]
  if {$selectedSq == -1} {
    # (Siby: a move by clicks starts on its piece; a click on the arrival
    # square first plays nothing, as on Lichess, Yosha 2026-11-16)
    if {!$mien && [::moderne::actif]} { return }
    set selectedSq $square
    ::board::highlightSquare .main.board $square $highcolor
    # Drag this piece if it is the same color as the side to move:
    if {$mien} {
      ::board::setDragSquare .main.board $square
    }
  } elseif {$mien && $square != $selectedSq && [::moderne::actif] &&
            [catch {sc_pos isLegal $square $selectedSq} legal] == 0 && !$legal} {
    # (Siby: another of one's pieces, no move to it (king then rook still
    # castles): chosen instead)
    ::board::highlightSquare .main.board $selectedSq
    set selectedSq $square
    ::board::highlightSquare .main.board $square $highcolor
    ::board::setDragSquare .main.board $square
  } else {
    ::board::setDragSquare .main.board -1
    ::board::highlightSquare .main.board $selectedSq
    # ::board::highlightSquare .main.board $square
    if {$square != $selectedSq} {
      addMove $square $selectedSq -animate
    }
    set selectedSq -1
    enterSquare $square
  }
}

#   Called when the left mouse button is released over a square.
#   If the square is different to that the button was pressed on, it
#   is a dragged move; otherwise it is just selecting this square as
#   part of a move.

proc releaseSquare {w x y} {

  if { [winfo exists .calvarWin] } { return }

  global selectedSq bestSq

  ::board::setDragSquare $w -1
  set square [::board::getSquare $w $x $y]
  if {$square < 0} {
    set selectedSq -1
    return
  }

  if {$square == $selectedSq} {
    if {$::suggestMoves} {
      # User pressed and released on same square, so make the
      # suggested move if there is one:
      set selectedSq -1
      ::board::highlightSquare $w $bestSq
      ::board::highlightSquare $w $square
      addMove $square $bestSq -animate
      enterSquare $square
    } else {
      # Current square is the square user pressed the button on,
      # so we do nothing.
    }
  } else {
    if {$selectedSq == -1} {
      return
    }
    # User has dragged to another square, so try to add this as a move:
    addMove $square $selectedSq
    ::board::highlightSquare $w $selectedSq
    set selectedSq -1
    # ::board::highlightSquare $w $square
  }
  set ::addVariationWithoutAsking 0
}

# backSquare: removed by S.A. Use ::move::Back instead


### Auto-playing of moves including lots of Annotation stuff

set autoplayMode 0
set tempdelay 0
trace variable tempdelay w {::utils::validate::Regexp {^[0-9]*\.?[0-9]*$}}


proc setAutoplayDelay {} {
  global autoplayDelay tempdelay

  set w .apdialog
  if {[winfo exists $w]} {
    focus $w
    return
  }
  set tempdelay [expr {$autoplayDelay / 1000.0}]

  toplevel $w
  wm state $w withdrawn
  wm title $w [::moderne::tr "Délai entre les coups" "Move Delay"]

  label $w.label -text $::tr(AnnotateTime)
  pack $w.label -side top -pady 5 -padx 5
  spinbox $w.spDelay  -width 4 -textvariable tempdelay -from 1 -to 300 -increment 1
  pack $w.spDelay -side top -pady 5

  set b [frame $w.buttons]
  pack $b -side top -fill x
  dialogbutton $b.cancel -text $::tr(Cancel) -command {
    destroy .apdialog
    focus .main
  }
  dialogbutton $b.ok -text "OK" -command {
    if {$tempdelay < 0.1} { set tempdelay 0.1 }
    set autoplayDelay [expr {int($tempdelay * 1000)}]
    destroy .apdialog
    focus .main
  }
  pack $b.cancel $b.ok -side right -padx 5 -pady 5
  bind $w <Escape> { .apdialog.buttons.cancel invoke }
  bind $w <Return> { .apdialog.buttons.ok invoke }

  placeWinOverParent $w .
  wm state $w normal
  focus $w.spDelay
}

proc toggleAutoplay {{mode 1}} {
  global autoplayMode
  if {$autoplayMode == 0} {
    set autoplayMode $mode
    .main.button.autoplay configure -image autoplay_on ; # -relief sunken S.A.
    autoplay
  } else {
    cancelAutoplay
  }
}

### Automatically move through a games moves at a certain speed.

proc autoplay {} {
  global autoplayDelay autoplayMode analysis annotate

  ### autoplay had issues when not using book and moving from one game to the next
  # Hard to fix because of the (variation) stack

  if {$autoplayMode == 0} {
    return
  }

  set n $annotate(Engine)

  if {$n == -1} {
    ::move::Forward
    if {[sc_pos isAt vend]} {
      if {$autoplayMode < 2} {
        cancelAutoplay
      } else {
        # If autoplayMode is 2 load next game (if any) and continue
        if {[sc_filter next] == 0} {
          cancelAutoplay
        } else {
          after [expr {$autoplayDelay * 2}] {
	    ::game::LoadNextPrev next 0
	    after $autoplayDelay autoplay
          }
        }
      }
    } else {
      after $autoplayDelay autoplay
    }
    update
    return
  }

  ### Engine Annotation feature

  if { ![sc_pos isAt start] } {
    addAnnotation [sc_pos side]
  }

  if { $::isOpeningOnly && [sc_pos moveNumber] > $::isOpeningOnlyMoves} {
      if {$annotate(isBatch)} {
	nextgameAutoplay $n
      } else {
	toggleEngineAnalysis $n
	cancelAutoplay
      }
      return
  }

  if { [sc_pos isAt end] } {
    if { [sc_pos isAt start] } {
      # zero move game - still needs work
      set text [format "%d:%+.2f" $analysis(depth$n) $analysis(score$n)]
      sc_pos setComment "[sc_pos getComment] $text"
      updateBoard -pgn
      nextgameAutoplay $n
      return
    }
    set move_done [sc_game info previousMoveNT]
    if {$annotate(VarAtEnd) && [string index $move_done end] != "#" && $annotate(WithVars) != "no" && $annotate(WithVars) != "allmoves"} {
      # Add a variation for the last move of the game
      set text [format "%d:%+.2f" $analysis(depth$n) $analysis(score$n)]
      set moves $analysis(moves$n)
      sc_move back
      sc_var create
      sc_move addSan $move_done
      sc_pos setComment "[sc_pos getComment] $text"
      moveAdd $moves $n
      # exit var and move to end
      sc_move end
      updateBoard -pgn
    }
    if {$annotate(isBatch) && [sc_game number] != 0} {
      nextgameAutoplay $n
    } else {
      toggleEngineAnalysis $n
      cancelAutoplay
    }
    return
  }

  ### Annotate variations

  if {$annotate(isVar)} {
    if { [sc_pos isAt vend] } {
      sc_var exit
      set lastVar [::popAnalysisData $n]
      if { $lastVar > 0 } {
        incr lastVar -1
        sc_var enter $lastVar
        updateBoard -pgn
        ::pushAnalysisData $lastVar $n
      } else {
        ::move::Forward
      }
    } else {
      if {[sc_var count] > 0} {
        set lastVar [expr [sc_var count] -1]
        sc_var enter $lastVar
        updateBoard -pgn
        ::pushAnalysisData $lastVar $n
      } else  {
        ::move::Forward
      }
    }
  } else {
    ::move::Forward
  }

  if {[sc_pos moves] == ""} {
    addScore $n single 1
    if {[sc_var level] == 0 || !$annotate(isVar)} {
      if {$annotate(isBatch) && [sc_game number] != 0} {
        nextgameAutoplay $n
      } else {
        toggleEngineAnalysis $n
        updateBoard -pgn
        ::tools::graphs::score::Refresh
        cancelAutoplay
      }
      return
    } else {
      # recursive annotation
      sc_var exit
      set lastVar [::popAnalysisData $n]
      if { $lastVar > 0 } {
        incr lastVar -1
        sc_var enter $lastVar
        updateBoard -pgn
        ::pushAnalysisData $lastVar $n
      } else {
        ::move::Forward
      }
    }
  }

  if {!$annotate(Depth)} {
    after $autoplayDelay autoplay
  }
}


proc nextgameAutoplay {n} {
  global autoplayDelay analysis annotate stack

  toggleEngineAnalysis $n
  sc_game save [sc_game number]
  set analysis(prevscore$n) 0

  if {[sc_filter next] > 0} {
    ### Skip games not in filter (dont autoraise main window)
    ::game::Load [sc_filter next] 1 0

    # One undo point at the start of every game
    sc_game undoPoint

    # avoid loading at ply
    sc_move start
    updateBoard
    set ::pause 1

    if {$annotate(addTag)} {
      appendTag Annotator " $analysis(name$n)"
      if  {$annotate(Depth)} {
	appendTag Depth "$annotate(WantedDepth)"
      }
    }
    set ::wentOutOfBook [sc_pos isAt end]
    updateMenuStates
    updateStatusBar
    updateTitle
    updateBoard -pgn
    update
    ### this seems wrong.. it adds a score/var before the book
    # addAnnotation

    set stack {}
    set analysis(prevscore$n) 0
    set analysis(score$n)     0
    set analysis(prevmoves$n) {}
    set analysis(moves$n)     {}
    set analysis(prevdepth$n) 0

    toggleEngineAnalysis $n
    after $autoplayDelay autoplay
  } else {
    updateBoard -pgn
    ::tools::graphs::score::Refresh
    cancelAutoplay
  }
}

proc cancelAutoplay {} {
  global autoplayMode annotate

  set autoplayMode 0
  set n $annotate(Engine)
  if {$n > -1} {
    if {[winfo exists .analysisWin$n.b.startStop]} {
      set disableButtons {startStop move line alllines exclude lockengine alllines training finishGame}
      foreach b $disableButtons {
        .analysisWin$n.b.$b configure -state normal
      }
      set annotate(Button$n) 0
     # Little hack to stop <Configure> from making the analysis widget big (and making the main board tiny) while the App is iconifed
     update idletasks
    }
  }
  set annotate(Engine) -1
  after cancel autoplay
  .main.button.autoplay configure -image autoplay_off
}

set trialMode 0

proc setTrialMode {mode {updateBoard 1}} {
  global trialMode

  # Control-Trial-Button start trial mode and adds a null move
  set nullMode [expr {$mode == "toggleNull"}]

  if {[string match toggle* $mode]} {
    set mode [expr {1 - $trialMode}]
  }
  if {$mode == $trialMode} { return }
  if {$mode == "menu"} {
    # called by edit->try variation menu, so dont toggle trialMode
    set mode $trialMode
  }

  if {$mode == 1} {
    set trialMode 1
    sc_game push copy
    .main.button.trial configure -image tb_trial_on
    if {$nullMode && ! [sc_pos isCheck]} {
      sc_move addSan null
    }
  } else {
    set trialMode 0
    sc_game pop
    .main.button.trial configure -image tb_trial
  }
  if {$updateBoard} {
    updateBoard -pgn
  }
}

### These few procs are used by tacgame/etc/analysis

### Pause UCI and Phalanx games when an out of order move is made

proc pauseGame {args} {
  set ::pause 1
  if {[winfo exists .coachWin]} {
    .coachWin.fbuttons.resume configure -state normal
    after cancel ::tacgame::phalanxGo
  }
  if {[winfo exists .serGameWin]} {
    .serGameWin.fbuttons.resume configure -state normal
    after cancel ::sergame::engineGo
  }
  catch {
    ::gameclock::stop 1
    ::gameclock::stop 2
  }
}

### Add current position, and check for 3 fold repetition or 50 move rule
### Siby, as on Lichess: also a dead position (no mate possible for either
### side); the repetitions counted on the game itself (a takeback no longer
### leaves positions behind), a position being the board, the side to move,
### the castling rights and an en passant capture only when one can really
### be played (Yosha 2026-11-11: king and bishop against king went on).

### Key of the current position for the repetitions
proc ::sibyClePosition {} {
  set f [split [sc_pos fen]]
  set ep [lindex $f 3]
  if {$ep ne "-"} {
    set possible 0
    foreach m [sc_pos moves] {
      if {[regexp "^\[a-h\]x$ep" $m]} { set possible 1 ; break }
    }
    if {!$possible} { set ep - }
  }
  return [list {*}[lrange $f 0 2] $ep]
}

### Number of times the current position occurred in the game (main line)
proc ::sibyRepetitions {} {
  set cle [::sibyClePosition]
  set n 0
  sc_game push copy
  catch {
    while {[sc_var level] > 0} { sc_var exit }
    sc_move start
    while {1} {
      if {[::sibyClePosition] eq $cle} { incr n }
      if {[sc_pos isAt end]} { break }
      sc_move forward
    }
  }
  sc_game pop
  return $n
}

### Can one side still mate? (Lichess "insufficient material", per side):
### not with the king alone, a king and one minor piece, or bishops all on
### squares of one colour
proc ::sibyPeutMater {cote} {
  set b [string range [sc_pos board] 0 63]
  set mineures 0 ; set fous {} ; set cavaliers 0
  for {set i 0} {$i < 64} {incr i} {
    set p [string index $b $i]
    if {$p eq "."} { continue }
    set blanc [string is upper $p]
    if {($cote eq "white") != $blanc} { continue }
    switch -- [string tolower $p] {
      p - r - q { return 1 }
      b { incr mineures ; lappend fous [expr {($i % 8 + $i / 8) % 2}] }
      n { incr mineures ; incr cavaliers }
    }
  }
  if {$mineures <= 1} { return 0 }
  if {!$cavaliers && [llength [lsort -unique $fous]] == 1} { return 0 }
  return 1
}

### A dead position, as on Lichess: no pawn, rook or queen, and at most
### one minor piece in all, or only bishops, all on squares of one colour
### (KB against KB with opposite bishops, or KN against KN: a mate can
### still happen)
proc ::sibyPositionMorte {} {
  set b [string range [sc_pos board] 0 63]
  if {[regexp {[PpRrQq]} $b]} { return 0 }
  set mineures 0 ; set cavaliers 0 ; set couleurs {}
  for {set i 0} {$i < 64} {incr i} {
    switch -- [string index $b $i] {
      N - n { incr mineures ; incr cavaliers }
      B - b { incr mineures ; lappend couleurs [expr {($i % 8 + $i / 8) % 2}] }
    }
  }
  if {$mineures <= 1} { return 1 }
  expr {!$cavaliers && [llength [lsort -unique $couleurs]] == 1}
}

proc checkRepetition {} {

  # Only show draw dialog once
  if {$::drawShown} {
    return 0
  }

  set fen [sc_pos fen]
  foreach {regle raison commentaire} {
    morte materiel "Insufficient material"
    50 50coups "50 move rule"
    rep repetition "3 fold repetition"} {
    switch -- $regle {
      morte { if {![::sibyPositionMorte]} { continue } }
      50    { if {[lindex $fen 4] <= 99} { continue } }
      rep   { if {[::sibyRepetitions] < 3} { continue } }
    }
    set ::drawShown 1
    pauseGame
    sc_game tags set -result =
    sc_pos setComment $commentaire
    if {[catch {::moderne::jeu::fin = $raison} fini] || !$fini} {
      tk_messageBox -type ok -message $::tr(Draw) -parent .main.board -icon info
      catch {::game::Save}
    }
    return 1
  }
  return 0
}

### If path starts with '.' ,  replace it with Scid directory

proc toAbsPath { path } {
  if {[string index $path 0] != "." } {
    return $path
  } else {
    set scidInstallDir [file dirname [info nameofexecutable]]
    return [string replace $path 0 0  $scidInstallDir]
  }
}

