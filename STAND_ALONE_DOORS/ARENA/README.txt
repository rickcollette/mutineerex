TOURNAMENT ARENA DOOR
=====================

Tournament Arena is an asynchronous turn-based player combat door for the
REMMS-based Atari Mutineer BBS.

Package files:

ARENA           caller-facing door module after packaging
ARENA.BAS       editable source for the caller-facing door module
ARENA1.OVL      local sysop tool to open registration
ARENA2.OVL      local sysop tool to lock registration and build brackets
ARENA.CFG       tournament state/configuration
ARENAPLY.DAT    persistent player records
ARENAMAT.DAT    persistent match records
ARENALED.DAT    top champion records
TEXT/ARENA.*    editable display text source

Install target:

D1:>DOORS>ARENA>

Door catalog row:

3, Arena, ARENA, D1:>DOORS>ARENA>, 2

Local setup:

1. Run ARENA1.OVL to open a tournament.
2. Let callers check in through ARENA.BAS.
3. Run ARENA2.OVL to build the bracket.
4. Callers return to make moves.

The caller handle in the REMMS session is the tournament identity. The door
supports both remote callers and local sysop sessions, preserves the BBS
session fields, returns normally to D1:>CORE>DOORS, and returns a dropped
remote connection to D1:>CORE>WFC.
