# Mutineer-eX for Callers

What a caller sees when calling a Mutineer-eX board, and the commands.

## Logging on

1. **HIT <RETURN>** — this is where the board detects the terminal mode.
   It reads the RETURN byte without translating it: native ATASCII RETURN is
   155 (`$9B`), while ASCII RETURN is 13 (`$0D`). High-bit ASCII RETURN 141
   (`$8D`) is also accepted as ASCII. Ordinary unrelated input received before
   RETURN is ignored. ATASCII selects the native `.ATA` graphics screens.
   ASCII selects the `.TXT` screens and asks **Do you require Line Feeds**;
   answer Y if all the text appears on one line.
2. The **welcome screen**.
3. **Enter your Handle** — 3 to 20 characters.
   * A registered user then gives the **Password** (4–12 case-sensitive characters, shown
     as `*`). Three wrong passwords end the call.
   * A new handle can **register**: give your first/last name and city, check
       the data, choose a 4–12 character password and type it again. After the board's first,
      level-9 sysop account, new accounts begin at access level 1; the sysop
      can approve a higher level.
4. Your **caller number** and the **bulletin**. CTRL-X during the bulletin
   switches to the expert mode (short prompts).
5. The **command prompt**:

```
A,B,C,D,E,F,G,H,L,M,T,W,X,Y,Z,? >
```

Type **M** for the message-area submenu or **F** for the file-area
submenu. In either submenu, **X** returns to the main prompt and **?**
repeats that submenu. Some message commands take their argument on the
same line, after one character: `R 5-9`, `K 12`.

## Keys

| Key | Action |
|-----|--------|
| CTRL-S | Pauses the text; any key goes on |
| CTRL-X | Stops the text being sent |
| Backspace (or DELETE in ASCII mode) | Deletes the last character typed |
| CTRL-X (ASCII) / SHIFT-DELETE (ATASCII) | Deletes the line typed |
| RETURN on an empty line | Leaves the current command |

## Main commands

| Cmd | Name | What it does |
|-----|------|--------------|
| A | ASCII/ATASCII | Switches the mode with one raw key: 155 selects ATASCII; any other byte selects ASCII. Press only RETURN at the prompt |
| B | Bulletin | Shows the bulletin again |
| C | Callers | Lists the callers from a date (MM/DD/YYYY, years 2000–2099) |
| D | Doors | Lists doors available at your access level and launches one |
| E | E-mail | Opens your private inbox; list, read, send, or delete mail between active registered users |
| F | File areas | Opens the file-area submenu |
| G | Good-bye | Leave comments for the sysop if you want, and hang up |
| H | Help | Explains the commands |
| L | Line feeds | Turns the extra line feeds on or off |
| M | Message areas | Opens the message-area submenu |
| T | Time | The date and time of the board |
| W | Welcome | Shows the welcome screen again |
| X | Expert | Short prompt `OK >` instead of the command list |
| Y | Yell | Calls the sysop for a chat |
| Z | User level | Level 9: changes an account's access level; level 0 disables the account |
| ? | Commands | The list of commands |

## Private e-mail commands

The E command opens your inbox and immediately lists its messages. A `+`
marks unread mail. At the e-mail prompt, use **L** to list the inbox, **R** to
read a mail number, **S** to send mail to an active registered user, **D** to
delete one of your mail records, or **X** to return to the main menu. Mail is
private to the addressed account; the sender does not receive a sent-folder
copy. ATASCII and local users compose mail in the full-screen editor. ASCII
users enter up to 16 lines and use a blank line to finish, then confirm send.

## Message-area commands

| Cmd | Name | What it does |
|-----|------|--------------|
| E | Enter | Writes a new message. ATASCII/local callers get the full-screen editor; ASCII callers enter lines, use two RETURNs to finish, then choose **A**dd, **E**dit, **L**ist, **Q**uit or **S**ave |
| J | Jump base | Lists accessible message bases and selects one |
| K | Kill | Deletes one of **your** messages (levels 8 and 9 can moderate any) |
| M | Modify | Changes the subject and lines of one of **your** messages; it keeps its number |
| Q | Quick scan | Lists the numbers and subjects of the messages |
| R | Retrieve | Reads messages |
| S | Summary | Shows the headers of the messages (date, author, recipient, subject) |
| X | Main menu | Returns to the main command prompt |
| ? | Commands | Repeats the message-area menu |

The ATASCII full-screen editor uses the cursor keys to move through 16 logical
lines of up to 120 characters. The column window changes at columns 41 and 81.
RETURN moves to the start of the next line, DELETE erases the previous
character, SHIFT-DELETE clears the current line, ESC quotes the next ATASCII
control/graphics byte, CTRL-S saves, and CTRL-X aborts. An ATASCII end-of-line
cannot be quoted because message records use it as their line delimiter.

## File-area commands

| Cmd | Name | What it does |
|-----|------|--------------|
| D | Download | Sends an accessible controlled file: give its full `NAME.CTL`, then choose XMODEM-CRC, YMODEM, or text |
| F | Files | Lists accessible files in the current exclusive area with wrapped descriptions; Text Files is selected when the file area opens |
| I | Info | Compatibility alias for F |
| J | Area | Selects Text Files, Games, Applications, Tools, Archivers, or Unknown, then lists that exclusive storage area |
| U | Upload | Level 8/9: uploads a new controlled `NAME.CTL` file |
| V | Delete file | Level 8/9: deletes a controlled file |
| X | Main menu | Returns to the main command prompt |
| ? | Commands | Repeats the file-area menu |

## Door commands

The door list is generated from the doors available at your access level.
Press the letter shown beside a door to launch it, **?** to show the list
again, or **X** to return to the main command prompt.

## Message numbers

Message commands use the base selected with J. A base is visible only when
its minimum level is no higher than the caller's access level.

Q, R and S ask `Msg# From-To`. You can give:

| Input | Messages |
|-------|----------|
| `5` | number 5 |
| `1-10` | 1 to 10, up |
| `10-1` | 10 to 1, down |
| `1,7,20-25` | several, separated by any character |

CTRL-X stops the list and asks again; RETURN goes back to the prompt.

## Transfers

XMODEM-CRC uses 128-byte blocks and CRC-16/XMODEM checking. Because classic
XMODEM does not transmit a file length, its final block uses the conventional
CTRL-Z padding. YMODEM sends the filename and exact byte length and supports
1K data blocks, so it is preferred when the terminal supports it. Both are
native 6502 transfer workers; text mode remains available for readable files.
