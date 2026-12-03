# USERS.DAT version 2

`USERS.DAT` is an ATASCII text database preallocated by INIT. The first line
is the signature:

```text
MUTINREX USERS 2
```

Each account is eleven lines, in this order:

| Line | Field | Format |
|---:|---|---|
| 1 | First and last name | 3–30 printable characters, as entered |
| 2 | Handle | 3–20 printable characters; unique, compared without regard to case |
| 3 | City/state or province | 3–20 printable characters |
| 4 | Password | 4–12 printable characters, case-sensitive and stored as entered |
| 5 | Access level | One digit, 0–9 |
| 6 | Last login date | `YYYY-MM-DD`; `0000-00-00` before first login |
| 7 | Last login time | `HH:MM:SS`; `00:00:00` before first login |
| 8 | Files uploaded | Ten decimal digits, zero-padded |
| 9 | Files downloaded | Ten decimal digits, zero-padded |
| 10 | Messages sent | Ten decimal digits, zero-padded |
| 11 | Messages received | Ten decimal digits, zero-padded |

A line containing only `*` follows the final account. The remaining bytes in
the preallocated file are unused.

The handle is the caller's public identity in messages, mail, caller logs,
doors, and login prompts. The full name is private account-administration data.
Successful registration/login updates the login stamp. Completed uploads and
downloads update the corresponding counters. New public messages and private
mail increment the sender; a message addressed to a registered handle also
increments that recipient. Edits do not increment message counts.

The fixed-width date, time, access, and counter lines allow normal activity
updates in place without moving later records. USERCONF uses `USERS.TMP` for
variable-length name, handle, city, or password edits and copies the result
back into the existing preallocated `USERS.DAT` allocation.

There is intentionally no pre-release legacy three-line format reader or
migration path.
