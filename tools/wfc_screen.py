"""Build and validate the fixed 40x24 WFC screen-code template."""

from dataclasses import dataclass

import atascii


WIDTH = 40
HEIGHT = 24
PAYLOAD_SIZE = WIDTH * HEIGHT
VIEW_MAGIC = b"MWFC"
VIEW_VERSION = 1
VIEW_HEADER = VIEW_MAGIC + bytes((VIEW_VERSION, PAYLOAD_SIZE & 255,
                                  PAYLOAD_SIZE >> 8, 0))


@dataclass(frozen=True)
class Field:
    row: int
    column: int
    width: int

    @property
    def offset(self):
        return self.row * WIDTH + self.column


FIELDS = {
    "date": Field(5, 7, 10),
    "time": Field(5, 24, 8),
    "calls": Field(6, 8, 7),
    "users": Field(6, 25, 6),
    "messages": Field(10, 7, 6),
    "bases": Field(10, 25, 2),
    "file_areas": Field(11, 13, 2),
    "next_job": Field(11, 28, 5),
    "last_caller": Field(12, 14, 25),
    "modem": Field(16, 8, 10),
    "carrier_watch": Field(16, 33, 3),
    "timeout": Field(17, 10, 6),
    "rings": Field(17, 25, 3),
    "status": Field(22, 9, 30),
}


def atascii_to_screen(value):
    """Convert one ATASCII cell to its ANTIC 2 screen code.

    $00-$1F are the ATASCII graphics (box drawing) characters, screen codes
    $40-$5F. $1B (ESC) is a terminal control and not allowed.
    """
    inverse = value & 0x80
    value &= 0x7f
    if value == 0x1b or value == 0x7f:
        raise ValueError("WFC template has control ATASCII $%02X" % value)
    if value < 0x20:
        value += 0x40
    elif value < 0x60:
        value -= 0x20
    return value | inverse


def build_template(source):
    """Convert the editable ATASCII source to exactly 960 screen cells."""
    data = atascii.to_atari(source)
    rows = data.split(bytes((0x9b,)))
    if rows and rows[-1] == b"":
        rows.pop()
    if len(rows) != HEIGHT:
        raise ValueError("WFC template has %d rows, expected %d" %
                         (len(rows), HEIGHT))
    failures = ["row %d has %d cells" % (number, len(row))
                for number, row in enumerate(rows) if len(row) != WIDTH]
    if failures:
        raise ValueError("WFC template must be 40 columns: " +
                         "; ".join(failures))
    payload = bytes(atascii_to_screen(value)
                    for row in rows for value in row)
    validate_payload(payload)
    return payload


def validate_payload(payload):
    if len(payload) != PAYLOAD_SIZE:
        raise ValueError("WFC screen payload is %d bytes, expected %d" %
                         (len(payload), PAYLOAD_SIZE))
    for name, field in FIELDS.items():
        if field.column + field.width > WIDTH or field.row >= HEIGHT:
            raise ValueError("WFC field outside screen: " + name)


def validate_view(data):
    if len(data) != len(VIEW_HEADER) + PAYLOAD_SIZE:
        return False
    return data[:len(VIEW_HEADER)] == VIEW_HEADER


def patch_text(payload, field_name, value):
    """Host-side field patcher used by tests and fixture generation."""
    field = FIELDS[field_name]
    value = value[:field.width].ljust(field.width)
    encoded = bytes(atascii_to_screen(ord(char)) for char in value)
    payload[field.offset:field.offset + field.width] = encoded


def counter(value, width):
    """Zero-pad a non-negative counter, saturating with a trailing plus."""
    if value is None or value < 0:
        return "-" * width
    maximum = 10 ** width - 1
    if value > maximum:
        return "9" * (width - 1) + "+"
    return ("%%0%dd" % width) % value

