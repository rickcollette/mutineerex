Dumjin: Deep Passages REMMS Door
===================================

STATUS
------
This is a REMMS door for the current Atari
Mutineer BBS. It discovers RAPI, RPUB, and RSESS
through the REMMS discovery record at $03E8.

It accepts remote callers and local sysop
sessions, preserves the current BBS session
fields, and returns to D1:>CORE>DOORS. A lost
remote connection saves the score, removes the
scratch session, and returns to D1:>CORE>WFC.

FILES
-----
DUMJIN.BAS
  Editable Atari BASIC source. Tokenize it and
  install the runtime program as DUMJIN with
  no filename extension.

DUNGLEAD.DAT
  Persistent top-ten leaderboard. It is
  initially empty.

DOOR.cfg
  CSV row used by D1:>DATA>DOORS.CFG.

INSTALL
-------
1. Tokenize DUMJIN.BAS with the repository's
   Atari BASIC parser.
2. Use D1:>DOORS>DUMJIN>.
3. Copy the tokenized program there as DUMJIN.
4. Copy DUNGLEAD.DAT to the same directory.
5. Verify D1:>DATA>DOORS.CFG contains the row
   from DOOR.cfg. The standard BBS image already
   contains this row; do not append a duplicate.

No APPREG registry entry is required. The DOORS
module launches catalog doors directly.

The 16MB full release includes this door and
its data files on D1:.

GAME
----
The player chooses Mage, Thief, Warrior, or
Pirate and receives 100 HP.

The expedition lasts for 100 valid actions.
Movement and attacks each consume one move.

Scoring:
10 points for first entering a room
100 points for defeating a monster

All 25 monsters use the same statistics:
20 HP
5-10 retaliation damage
8-12 player attack damage

The four classes have equal combat power. Their
attack names differ:

Mage     Magic
Thief    Backstab
Warrior  Sword
Pirate   Cutlass

CONTROLS
--------
N S E W  Move
A        Use class attack
Q        End expedition

ROOM STORAGE
------------
D1:>DOORS>DUMJIN>DUNSESS.DAT is created for the
active session.

The file begins with a 16-byte session header.
Each generated room is an 8-byte binary record:

north room ID
south room ID
east room ID
west room ID
monster ID
monster HP
room-description ID
flags

Only the current room and its four neighboring
room IDs are held in BASIC variables. Existing
rooms are retrieved with POINT when revisited.

The scratch session is deleted at normal
completion, death, manual quit, or carrier loss.

LEADERBOARD
-----------
D1:>DOORS>DUMJIN>DUNGLEAD.DAT stores the top ten
scores as three printable lines per entry:

player
points
DD/MM/YYYY

The date comes from the SpartaDOS X date table.
Use RTIME8.SYS, APETIME.SYS, or another working
SpartaDOS X clock driver.
